import type { PaymentRequest, Subscription } from '@prisma/client';
import { describe, expect, it, vi } from 'vitest';
import type { BillingRepository } from '../src/modules/billing/billing.repository';
import { createBillingService } from '../src/modules/billing/billing.service';

// vi.mock is hoisted above the imports: the service sees two configured local methods
vi.mock('../src/config/env', async (orig) => {
  const real = (await orig()) as { env: Record<string, unknown> };
  return { ...real, env: { ...real.env, PAY_FIB_ACCOUNT: 'FIB 0770 000 0000', PAY_ZAINCASH_NUMBER: '0780 000 0000' } };
});

const USER = '0193c3a0-0000-7000-8000-000000000001';
const ADMIN = '0193c3a0-0000-7000-8000-0000000000ad';
const NOW = new Date('2026-11-24T12:00:00Z');

function fakeRepo() {
  const subs: Subscription[] = [];
  const requests: PaymentRequest[] = [];
  const live = (s: Subscription) =>
    s.startsAt <= NOW && ((['active', 'trialing'].includes(s.status) && (!s.endsAt || s.endsAt > NOW)) || (s.status === 'canceled' && s.endsAt! > NOW));

  const repo = {
    userExists: async (id: string) => id === USER,
    isAdmin: async (id: string) => id === ADMIN,
    latestPaidEnd: async (userId: string) =>
      subs.filter((s) => s.userId === userId && live(s) && s.endsAt).sort((a, b) => +b.endsAt! - +a.endsAt!)[0]?.endsAt ?? null,
    currentSubscription: async (userId: string) => subs.find((s) => s.userId === userId && live(s)) ?? null,
    upsertSubscription: async (d: Omit<Subscription, 'createdAt' | 'updatedAt'>) => {
      const existing = subs.find((s) => s.provider === d.provider && s.providerRef === d.providerRef);
      if (existing) return Object.assign(existing, { status: d.status, startsAt: d.startsAt, endsAt: d.endsAt });
      const row = { ...d, createdAt: NOW, updatedAt: NOW } as Subscription;
      subs.push(row);
      return row;
    },
    setSubscriptionStatus: async (provider: string, ref: string, status: Subscription['status']) => {
      const s = subs.filter((x) => x.provider === provider && x.providerRef === ref);
      for (const x of s) x.status = status;
      return s.length;
    },
    createRequest: async (d: PaymentRequest) => {
      const r = { ...d, status: 'pending', reviewNote: null, reviewedBy: null, reviewedAt: null, createdAt: NOW } as PaymentRequest;
      requests.push(r);
      return r;
    },
    pendingRequestOf: async (userId: string) => requests.find((r) => r.userId === userId && r.status === 'pending') ?? null,
    findRequest: async (id: string) => requests.find((r) => r.id === id) ?? null,
    reviewRequest: async (id: string, d: { status: PaymentRequest['status']; reviewedBy: string; reviewNote: string | null }) => {
      const r = requests.find((x) => x.id === id && x.status === 'pending');
      if (!r) return 0;
      Object.assign(r, d, { reviewedAt: NOW });
      return 1;
    },
  };
  return { repo: repo as unknown as BillingRepository, subs, requests };
}

function setup() {
  const fake = fakeRepo();
  return { service: createBillingService({ repo: fake.repo, now: () => NOW }), ...fake };
}

describe('billing service — local payments', () => {
  it('only offers configured methods and prices from the catalog', async () => {
    const { service } = setup();
    const c = await service.catalog(USER);
    expect(c.localMethods.map((m) => m.method)).toEqual(['fib', 'zaincash']);
    expect(c.products.find((p) => p.id === 'pro_monthly')!.prices).toContainEqual({ amountMinor: 4000n, currency: 'IQD' });
    expect(c.subscription).toBeNull();
  });

  it('records a request at the catalog price and allows one pending request at a time', async () => {
    const { service } = setup();
    const r = await service.requestLocal(USER, { productId: 'pro_yearly', method: 'fib', currency: 'IQD', reference: 'TX-998877' });
    expect(r).toMatchObject({ status: 'pending', amount: { amountMinor: 32000n, currency: 'IQD' } });
    await expect(
      service.requestLocal(USER, { productId: 'pro_monthly', method: 'fib', currency: 'IQD', reference: 'TX-2' }),
    ).rejects.toMatchObject({ code: 'CONFLICT' });
    await expect(
      service.requestLocal(USER, { productId: 'pro_monthly', method: 'fastpay', currency: 'IQD', reference: 'TX-3' }),
    ).rejects.toMatchObject({ code: 'VALIDATION_FAILED' });
  });

  it('approval grants Pro once; a second approval is refused', async () => {
    const { service, subs } = setup();
    const r = await service.requestLocal(USER, { productId: 'pro_monthly', method: 'zaincash', currency: 'IQD', reference: 'ZC-1' });
    const approved = await service.approve(ADMIN, r.id);
    expect(approved.endsAt).toBe('2026-12-25T12:00:00.000Z');
    await expect(service.approve(ADMIN, r.id)).rejects.toMatchObject({ code: 'CONFLICT' });
    expect(subs).toHaveLength(1);
    expect((await service.catalog(USER)).subscription).toMatchObject({ planId: 'pro', provider: 'zaincash' });
  });

  it('a renewal while still subscribed stacks on the remaining days', async () => {
    const { service } = setup();
    const first = await service.requestLocal(USER, { productId: 'pro_monthly', method: 'fib', currency: 'USD', reference: 'A' });
    await service.approve(ADMIN, first.id);
    const second = await service.requestLocal(USER, { productId: 'pro_monthly', method: 'fib', currency: 'USD', reference: 'B' });
    expect((await service.approve(ADMIN, second.id)).endsAt).toBe('2027-01-25T12:00:00.000Z');
  });

  it('only admins pass the admin check', async () => {
    const { service } = setup();
    await expect(service.assertAdmin(USER)).rejects.toMatchObject({ code: 'FORBIDDEN' });
    await expect(service.assertAdmin(ADMIN)).resolves.toBeUndefined();
  });
});

describe('billing service — RevenueCat', () => {
  const purchase = {
    type: 'INITIAL_PURCHASE',
    app_user_id: USER,
    product_id: 'growth_pro_yearly',
    original_transaction_id: 'GPA.1',
    purchased_at_ms: Date.parse('2026-11-20T00:00:00Z'),
    expiration_at_ms: Date.parse('2027-11-20T00:00:00Z'),
  };

  it('grants, is idempotent on replays, and keeps access after cancel until expiry', async () => {
    const { service, subs } = setup();
    expect(await service.revenueCat(purchase)).toBe('granted');
    expect(await service.revenueCat(purchase)).toBe('granted');
    expect(subs).toHaveLength(1);

    expect(await service.revenueCat({ ...purchase, type: 'CANCELLATION' })).toBe('cancel');
    expect((await service.catalog(USER)).subscription).toMatchObject({ status: 'canceled', endsAt: '2027-11-20T00:00:00.000Z' });

    expect(await service.revenueCat({ ...purchase, type: 'EXPIRATION' })).toBe('expire');
    expect((await service.catalog(USER)).subscription).toBeNull();
  });

  it('ignores events for unknown users', async () => {
    const { service } = setup();
    expect(await service.revenueCat({ ...purchase, app_user_id: '0193c3a0-0000-7000-8000-0000000000ff' })).toBe('ignored: unknown user');
  });
});
