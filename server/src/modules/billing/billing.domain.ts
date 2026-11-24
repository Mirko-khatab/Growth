/**
 * Pure billing logic: the product catalog, how a purchase extends access, and how
 * RevenueCat (App Store / Google Play) webhook events map to subscription changes.
 */
import { DAY_MS } from '../../core/dates';
import type { Currency } from '../../core/money';

/**
 * What can be bought. Prices are decimal strings per currency (IQD has no decimals).
 * `storeIds` are the product ids configured in App Store Connect / Play Console / RevenueCat.
 * Change prices here — the app reads them from the API, so no app update is needed.
 */
export const PRODUCTS = {
  pro_monthly: { plan: 'pro', days: 31, prices: { USD: '2.99', IQD: '4000' }, storeIds: ['growth_pro_monthly'] },
  pro_yearly: { plan: 'pro', days: 366, prices: { USD: '24.99', IQD: '32000' }, storeIds: ['growth_pro_yearly'] },
} as const satisfies Record<string, { plan: string; days: number; prices: Record<Currency, string>; storeIds: readonly string[] }>;

export type ProductId = keyof typeof PRODUCTS;
export const PRODUCT_IDS = Object.keys(PRODUCTS) as ProductId[];

/** Local Iraqi payment methods, approved by an admin. */
export const LOCAL_METHODS = ['fib', 'zaincash', 'fastpay', 'cash'] as const;
export type LocalMethod = (typeof LOCAL_METHODS)[number];

export function productForStoreId(storeId: string): ProductId | null {
  // store ids may carry a base-plan suffix, e.g. "growth_pro_monthly:monthly-base" on Google Play
  const base = storeId.split(':')[0];
  return PRODUCT_IDS.find((id) => (PRODUCTS[id].storeIds as readonly string[]).includes(base!)) ?? null;
}

/**
 * New end date for a purchase of `days`: stack on top of remaining access,
 * so paying early never loses days.
 */
export function extendEnd(currentEnd: Date | null, now: Date, days: number): Date {
  const from = currentEnd && currentEnd > now ? currentEnd : now;
  return new Date(from.getTime() + days * DAY_MS);
}

/** The parts of a RevenueCat webhook event we use. */
export interface RevenueCatEvent {
  type: string;
  app_user_id: string;
  product_id?: string;
  original_transaction_id?: string;
  transaction_id?: string;
  purchased_at_ms?: number;
  expiration_at_ms?: number | null;
}

export type SubscriptionChange =
  | { action: 'grant'; userId: string; productId: ProductId; ref: string; startsAt: Date; endsAt: Date | null }
  | { action: 'cancel' | 'expire'; userId: string; ref: string }
  | { action: 'ignore'; reason: string };

const GRANT = new Set(['INITIAL_PURCHASE', 'RENEWAL', 'PRODUCT_CHANGE', 'UNCANCELLATION', 'NON_RENEWING_PURCHASE']);

/**
 * RevenueCat → our subscription row. Cancelling keeps access until the paid period ends
 * (store rules); expiration ends it. Anonymous RevenueCat users are ignored because the app
 * logs in with our user id before purchasing.
 */
export function mapRevenueCatEvent(e: RevenueCatEvent): SubscriptionChange {
  if (e.type === 'TEST') return { action: 'ignore', reason: 'test event' };
  if (!e.app_user_id || e.app_user_id.startsWith('$RCAnonymousID')) return { action: 'ignore', reason: 'anonymous user' };
  const ref = e.original_transaction_id ?? e.transaction_id;
  if (!ref) return { action: 'ignore', reason: 'no transaction id' };

  if (GRANT.has(e.type)) {
    const productId = e.product_id ? productForStoreId(e.product_id) : null;
    if (!productId) return { action: 'ignore', reason: `unknown product ${e.product_id}` };
    return {
      action: 'grant',
      userId: e.app_user_id,
      productId,
      ref,
      startsAt: new Date(e.purchased_at_ms ?? Date.now()),
      endsAt: e.expiration_at_ms ? new Date(e.expiration_at_ms) : null,
    };
  }
  if (e.type === 'CANCELLATION') return { action: 'cancel', userId: e.app_user_id, ref };
  if (e.type === 'EXPIRATION') return { action: 'expire', userId: e.app_user_id, ref };
  return { action: 'ignore', reason: `unhandled ${e.type}` };
}
