import { describe, expect, it } from 'vitest';
import { extendEnd, mapRevenueCatEvent, productForStoreId } from './billing.domain';

const NOW = new Date('2026-11-24T12:00:00Z');
const USER = '0193c3a0-0000-7000-8000-000000000001';

describe('extendEnd', () => {
  it('starts from now when there is no active access', () => {
    expect(extendEnd(null, NOW, 31)).toEqual(new Date('2026-12-25T12:00:00Z'));
    expect(extendEnd(new Date('2026-11-01T00:00:00Z'), NOW, 31)).toEqual(new Date('2026-12-25T12:00:00Z'));
  });

  it('stacks on remaining access so paying early never loses days', () => {
    expect(extendEnd(new Date('2026-12-01T12:00:00Z'), NOW, 31)).toEqual(new Date('2027-01-01T12:00:00Z'));
  });
});

describe('productForStoreId', () => {
  it('maps store product ids (with or without a Play base-plan suffix)', () => {
    expect(productForStoreId('growth_pro_monthly')).toBe('pro_monthly');
    expect(productForStoreId('growth_pro_yearly:yearly-base')).toBe('pro_yearly');
    expect(productForStoreId('something_else')).toBeNull();
  });
});

describe('mapRevenueCatEvent', () => {
  const purchase = {
    type: 'INITIAL_PURCHASE',
    app_user_id: USER,
    product_id: 'growth_pro_monthly',
    original_transaction_id: 'GPA.1234',
    purchased_at_ms: Date.parse('2026-11-24T12:00:00Z'),
    expiration_at_ms: Date.parse('2026-12-24T12:00:00Z'),
  };

  it('grants on purchases and renewals with the store expiry', () => {
    expect(mapRevenueCatEvent(purchase)).toEqual({
      action: 'grant',
      userId: USER,
      productId: 'pro_monthly',
      ref: 'GPA.1234',
      startsAt: new Date('2026-11-24T12:00:00Z'),
      endsAt: new Date('2026-12-24T12:00:00Z'),
    });
    expect(mapRevenueCatEvent({ ...purchase, type: 'RENEWAL' }).action).toBe('grant');
  });

  it('cancels (access continues until expiry) and expires', () => {
    expect(mapRevenueCatEvent({ ...purchase, type: 'CANCELLATION' })).toEqual({ action: 'cancel', userId: USER, ref: 'GPA.1234' });
    expect(mapRevenueCatEvent({ ...purchase, type: 'EXPIRATION' })).toEqual({ action: 'expire', userId: USER, ref: 'GPA.1234' });
  });

  it('ignores test events, anonymous users and unknown products', () => {
    expect(mapRevenueCatEvent({ ...purchase, type: 'TEST' }).action).toBe('ignore');
    expect(mapRevenueCatEvent({ ...purchase, app_user_id: '$RCAnonymousID:abc' }).action).toBe('ignore');
    expect(mapRevenueCatEvent({ ...purchase, product_id: 'mystery' }).action).toBe('ignore');
    expect(mapRevenueCatEvent({ ...purchase, type: 'BILLING_ISSUE' }).action).toBe('ignore');
  });
});
