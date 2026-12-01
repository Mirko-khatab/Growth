import { LIMITED_GRANTS } from './fakes';
import { Prisma, type ExchangeRate, type FinanceCategory, type Transaction, type Wallet } from '@prisma/client';
import { describe, expect, it } from 'vitest';
import type { EntitlementsService } from '../src/entitlements/entitlements.service';
import { PLAN_MATRIX } from '../src/entitlements/features';
import type { FinanceRepository } from '../src/modules/finance/finance.repository';
import { createFinanceService } from '../src/modules/finance/finance.service';
import type { UsersRepository } from '../src/modules/users/users.repository';

const USER = '0193c3a0-0000-7000-8000-000000000001';
const NOW = new Date('2026-11-26T09:00:00Z');
const FOOD = '0193c3a0-0000-7000-8000-0000000000f1';
const SALARY = '0193c3a0-0000-7000-8000-0000000000f2';

function fakeRepo() {
  const wallets: Wallet[] = [];
  const txs: Transaction[] = [];
  const rates: ExchangeRate[] = [];
  const categories: FinanceCategory[] = [
    { id: FOOD, userId: null, kind: 'expense', key: 'food', labels: { en: 'Food' }, name: null, icon: 'food', sortOrder: 0, createdAt: NOW, deletedAt: null },
    { id: SALARY, userId: null, kind: 'income', key: 'salary', labels: { en: 'Salary' }, name: null, icon: 'salary', sortOrder: 1, createdAt: NOW, deletedAt: null },
  ];
  const withCat = (t: Transaction) => ({ ...t, category: categories.find((c) => c.id === t.categoryId) ?? null });
  const addTx = (data: Partial<Transaction>) => {
    const t = { categoryId: null, note: null, transferId: null, fxBase: null, fxQuote: null, fxRate: null, ...data, createdAt: NOW, updatedAt: NOW, deletedAt: null } as Transaction;
    if (t.fxRate !== null) t.fxRate = new Prisma.Decimal(t.fxRate);
    txs.push(t);
    return withCat(t);
  };

  const repo = {
    findWallet: async (_u: string, id: string) => wallets.find((w) => w.id === id && !w.deletedAt) ?? null,
    countActiveWallets: async () => wallets.filter((w) => !w.deletedAt && !w.archivedAt).length,
    walletCurrencies: async () => [...new Set(wallets.map((w) => w.currency))],
    createWallet: async (data: Omit<Wallet, 'archivedAt' | 'createdAt' | 'updatedAt' | 'deletedAt'>) => {
      const w: Wallet = { ...data, archivedAt: null, createdAt: NOW, updatedAt: NOW, deletedAt: null };
      wallets.push(w);
      return w;
    },
    sumsByWallet: async (ids: string[]) =>
      new Map(ids.map((id) => [id, txs.filter((t) => t.walletId === id && !t.deletedAt).reduce((s, t) => s + t.amountMinor, 0n)])),
    findTransaction: async (_u: string, id: string) => {
      const t = txs.find((x) => x.id === id && !x.deletedAt);
      return t ? withCat(t) : null;
    },
    createTransaction: async (data: Partial<Transaction>) => addTx(data),
    createTransfer: async (legs: Partial<Transaction>[], rate: ExchangeRate | null) => {
      if (rate) rates.push({ ...rate, rate: new Prisma.Decimal(rate.rate), createdAt: NOW });
      return [addTx(legs[0]!), addTx(legs[1]!)] as const;
    },
    softDeleteTransfer: async (_u: string, transferId: string) => {
      const legs = txs.filter((t) => t.transferId === transferId && !t.deletedAt);
      for (const t of legs) t.deletedAt = NOW;
      return legs.length;
    },
    rateAt: async () => rates.at(-1) ?? null,
    createRate: async (data: ExchangeRate) => {
      const r = { ...data, rate: new Prisma.Decimal(data.rate), createdAt: NOW };
      rates.push(r);
      return r;
    },
    findCategory: async (_u: string, id: string) => categories.find((c) => c.id === id) ?? null,
  };
  return { repo: repo as unknown as FinanceRepository, wallets, txs, rates };
}

function setup(plan = LIMITED_GRANTS) {
  const fake = fakeRepo();
  const service = createFinanceService({
    repo: fake.repo,
    users: { settings: async () => ({ timezone: 'Asia/Baghdad', reportingCurrency: 'USD' }) } as UsersRepository,
    entitlements: { forUser: async () => ({ planId: 'x', entitlements: plan }) } as unknown as EntitlementsService,
    now: () => NOW,
  });
  return { service, ...fake };
}

const wallet = (currency: 'USD' | 'IQD', initialBalance = '0') => ({
  name: `${currency} cash`,
  currency,
  initialBalance,
  type: 'cash' as const,
  icon: 'wallet',
  color: '#45C1BE',
});

describe('finance service', () => {
  it('enforces the free wallet limit', async () => {
    const { service } = setup();
    await service.createWallet(USER, wallet('USD'));
    await service.createWallet(USER, wallet('IQD'));
    await expect(service.createWallet(USER, wallet('USD'))).rejects.toMatchObject({ code: 'LIMIT_REACHED' });
  });

  it('records income and expenses with signs, and checks category kinds', async () => {
    const { service } = setup();
    const usd = await service.createWallet(USER, wallet('USD', '100'));
    await service.createTransaction(USER, { walletId: usd.id, type: 'income', amount: '1000', categoryId: SALARY }, 'en');
    const lunch = await service.createTransaction(USER, { walletId: usd.id, type: 'expense', amount: '12.50', categoryId: FOOD }, 'en');
    expect(lunch.amount).toEqual({ amountMinor: -1250n, currency: 'USD' });
    expect(lunch.date).toBe('2026-11-26');

    await expect(
      service.createTransaction(USER, { walletId: usd.id, type: 'income', amount: '5', categoryId: FOOD }, 'en'),
    ).rejects.toMatchObject({ code: 'VALIDATION_FAILED' });
    await expect(
      service.createTransaction(USER, { walletId: usd.id, type: 'expense', amount: '1.234' }, 'en'),
    ).rejects.toMatchObject({ code: 'VALIDATION_FAILED' });
  });

  it('adjusts a balance by recording only the difference', async () => {
    const { service, txs } = setup();
    const iqd = await service.createWallet(USER, wallet('IQD', '250000'));
    await service.createTransaction(USER, { walletId: iqd.id, type: 'expense', amount: '10000' }, 'en');
    const result = await service.adjustBalance(USER, iqd.id, '235000', 'counted my cash');
    expect(result.adjustedBy.amountMinor).toBe(-5000n);
    expect(result.wallet.balance.amountMinor).toBe(235000n);
    expect(txs.at(-1)).toMatchObject({ type: 'adjustment', amountMinor: -5000n });
  });

  it('exchanges currency: derives the real rate and saves it', async () => {
    const { service, rates } = setup();
    const usd = await service.createWallet(USER, wallet('USD', '500'));
    const iqd = await service.createWallet(USER, wallet('IQD'));

    const t = await service.createTransfer(USER, { fromWalletId: usd.id, toWalletId: iqd.id, amount: '100', receivedAmount: '148500' }, 'en');
    expect(t.rate).toBe('1485.00000000');
    expect(t.legs.map((l) => l.amount)).toEqual([
      { amountMinor: -10000n, currency: 'USD' },
      { amountMinor: 148500n, currency: 'IQD' },
    ]);
    expect(t.legs[0]!.transferId).toBe(t.legs[1]!.transferId);
    expect(rates).toHaveLength(1);
    expect(rates[0]).toMatchObject({ base: 'USD', quote: 'IQD', source: 'exchange' });

    // the other direction also normalizes to "1 USD = x IQD"
    const back = await service.createTransfer(USER, { fromWalletId: iqd.id, toWalletId: usd.id, amount: '150000', receivedAmount: '100' }, 'en');
    expect(back.rate).toBe('1500.00000000');
  });

  it('fills in the received amount from the rate on file, or asks for it', async () => {
    const { service } = setup();
    const usd = await service.createWallet(USER, wallet('USD', '500'));
    const iqd = await service.createWallet(USER, wallet('IQD'));
    await expect(service.createTransfer(USER, { fromWalletId: usd.id, toWalletId: iqd.id, amount: '10' }, 'en')).rejects.toMatchObject({
      code: 'VALIDATION_FAILED',
    });

    await service.addRate(USER, '1480', undefined);
    // balances may go negative on purpose: real cash counts lag behind, and adjustments fix them
    const t = await service.createTransfer(USER, { fromWalletId: iqd.id, toWalletId: usd.id, amount: '14800' }, 'en');
    expect(t.legs[1]!.amount).toEqual({ amountMinor: 1000n, currency: 'USD' });
    expect(t.rate).toBeNull();
  });

  it('keeps transfers consistent: only notes are editable, deleting removes both legs', async () => {
    const { service, txs } = setup();
    const a = await service.createWallet(USER, wallet('USD', '100'));
    const b = await service.createWallet(USER, wallet('USD'));
    const t = await service.createTransfer(USER, { fromWalletId: a.id, toWalletId: b.id, amount: '40' }, 'en');

    await expect(service.updateTransaction(USER, t.legs[0]!.id, { amount: '50' }, 'en')).rejects.toMatchObject({ code: 'VALIDATION_FAILED' });
    await service.deleteTransaction(USER, t.legs[1]!.id);
    expect(txs.filter((x) => x.transferId === t.transferId).every((x) => x.deletedAt)).toBe(true);
  });
});
