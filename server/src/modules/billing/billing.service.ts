import type { PaymentRequest, PaymentRequestStatus } from '@prisma/client';
import { env } from '../../config/env';
import { AppError, ErrorCode } from '../../core/errors';
import { newId } from '../../core/ids';
import { fromMinor, toMinor, type Currency } from '../../core/money';
import {
  LOCAL_METHODS,
  PRODUCT_IDS,
  PRODUCTS,
  extendEnd,
  mapRevenueCatEvent,
  type LocalMethod,
  type ProductId,
  type RevenueCatEvent,
} from './billing.domain';
import type { BillingRepository } from './billing.repository';

/** Where to send money for each local method; a method is offered only when configured. */
function localDestinations(): { method: LocalMethod; destination: string }[] {
  const configured: Record<LocalMethod, string | undefined> = {
    fib: env.PAY_FIB_ACCOUNT,
    zaincash: env.PAY_ZAINCASH_NUMBER,
    fastpay: env.PAY_FASTPAY_NUMBER,
    cash: env.PAY_CASH_NOTE,
  };
  return LOCAL_METHODS.filter((m) => configured[m]).map((m) => ({ method: m, destination: configured[m]! }));
}

const toRequestDto = (r: PaymentRequest) => ({
  id: r.id,
  productId: r.productId,
  method: r.method,
  amount: { amountMinor: r.amountMinor, currency: r.currency },
  reference: r.reference,
  status: r.status,
  reviewNote: r.reviewNote,
  createdAt: r.createdAt.toISOString(),
  reviewedAt: r.reviewedAt?.toISOString() ?? null,
});

export function createBillingService(deps: { repo: BillingRepository; now?: () => Date }) {
  const { repo, now = () => new Date() } = deps;

  /** Gives `productId`'s duration of Pro, stacked on any remaining access. */
  async function grant(userId: string, productId: ProductId, provider: string, ref: string) {
    const at = now();
    const end = extendEnd(await repo.latestPaidEnd(userId, at), at, PRODUCTS[productId].days);
    return repo.upsertSubscription({
      id: newId(),
      userId,
      planId: PRODUCTS[productId].plan,
      provider,
      providerRef: ref,
      status: 'active',
      startsAt: at,
      endsAt: end,
    });
  }

  return {
    /** Everything the paywall shows: products & prices, payment methods, current status. */
    async catalog(userId: string) {
      const at = now();
      const [sub, pending] = await Promise.all([repo.currentSubscription(userId, at), repo.pendingRequestOf(userId)]);
      return {
        products: PRODUCT_IDS.map((id) => ({
          id,
          plan: PRODUCTS[id].plan,
          days: PRODUCTS[id].days,
          storeIds: PRODUCTS[id].storeIds,
          prices: Object.entries(PRODUCTS[id].prices).map(([currency, amount]) => ({
            amountMinor: toMinor(amount, currency as Currency),
            currency,
          })),
        })),
        localMethods: localDestinations(),
        subscription: sub
          ? { planId: sub.planId, provider: sub.provider, status: sub.status, endsAt: sub.endsAt?.toISOString() ?? null }
          : null,
        pendingRequest: pending ? toRequestDto(pending) : null,
      };
    },

    /** A user reports a local payment; the price comes from the catalog, never from the client. */
    async requestLocal(userId: string, input: { productId: ProductId; method: LocalMethod; currency: Currency; reference: string }) {
      if (!localDestinations().some((d) => d.method === input.method)) {
        throw AppError.badRequest([{ path: 'method', message: 'This payment method is not available' }]);
      }
      if (await repo.pendingRequestOf(userId)) throw AppError.conflict(ErrorCode.CONFLICT, { reason: 'pending_request' });
      const request = await repo.createRequest({
        id: newId(),
        userId,
        productId: input.productId,
        method: input.method,
        amountMinor: toMinor(PRODUCTS[input.productId].prices[input.currency], input.currency),
        currency: input.currency,
        reference: input.reference,
      });
      return toRequestDto(request);
    },

    async myRequests(userId: string) {
      return (await repo.requestsOf(userId)).map(toRequestDto);
    },

    // ─────────── admin ───────────

    async assertAdmin(userId: string) {
      if (!(await repo.isAdmin(userId))) throw AppError.forbidden();
    },

    async listRequests(status: PaymentRequestStatus) {
      return (await repo.requestsByStatus(status, 100)).map((r) => ({
        ...toRequestDto(r),
        user: r.user,
        amountText: `${fromMinor(r.amountMinor, r.currency as Currency)} ${r.currency}`,
      }));
    },

    /** Approving grants Pro; it can only happen once per request. */
    async approve(adminId: string, id: string) {
      const request = await repo.findRequest(id);
      if (!request) throw AppError.notFound('payment request');
      if ((await repo.reviewRequest(id, { status: 'approved', reviewedBy: adminId, reviewNote: null })) === 0) {
        throw AppError.conflict(ErrorCode.CONFLICT, { reason: 'already_reviewed' });
      }
      const sub = await grant(request.userId, request.productId as ProductId, request.method, request.id);
      return { requestId: id, endsAt: sub.endsAt?.toISOString() ?? null };
    },

    async reject(adminId: string, id: string, note: string | undefined) {
      if (!(await repo.findRequest(id))) throw AppError.notFound('payment request');
      if ((await repo.reviewRequest(id, { status: 'rejected', reviewedBy: adminId, reviewNote: note ?? null })) === 0) {
        throw AppError.conflict(ErrorCode.CONFLICT, { reason: 'already_reviewed' });
      }
    },

    // ─────────── app stores (via RevenueCat) ───────────

    /** Applies one webhook event; safe to receive more than once. Returns what happened, for logs. */
    async revenueCat(event: RevenueCatEvent): Promise<string> {
      const change = mapRevenueCatEvent(event);
      if (change.action === 'ignore') return `ignored: ${change.reason}`;
      if (!(await repo.userExists(change.userId))) return 'ignored: unknown user';

      if (change.action === 'grant') {
        await repo.upsertSubscription({
          id: newId(),
          userId: change.userId,
          planId: PRODUCTS[change.productId].plan,
          provider: 'revenuecat',
          providerRef: change.ref,
          status: 'active',
          startsAt: change.startsAt,
          endsAt: change.endsAt,
        });
        return 'granted';
      }
      const updated = await repo.setSubscriptionStatus('revenuecat', change.ref, change.action === 'cancel' ? 'canceled' : 'expired');
      return updated ? change.action : 'ignored: unknown subscription';
    },
  };
}

export type BillingService = ReturnType<typeof createBillingService>;
