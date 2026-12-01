import { LIMITED_GRANTS } from '../../test/fakes';
import { describe, expect, it } from 'vitest';
import { PLAN_MATRIX } from './features';
import { assertFeature, assertWithinLimit, resolveEntitlements } from './resolve';

const freeRows = Object.entries(LIMITED_GRANTS).map(([featureKey, g]) => ({ featureKey, ...g }));

describe('entitlements', () => {
  it('resolves DB rows and defaults missing keys to off', () => {
    const ent = resolveEntitlements([{ featureKey: 'habits.max', enabled: true, limit: 3 }], { isLifetime: false });
    expect(ent['habits.max']).toEqual({ enabled: true, limit: 3 });
    expect(ent['reports.advanced']).toEqual({ enabled: false, limit: null });
  });

  it('gives lifetime users every pro grant', () => {
    const ent = resolveEntitlements(freeRows, { isLifetime: true });
    expect(ent).toEqual(PLAN_MATRIX.pro.grants);
  });

  it('enforces flags', () => {
    const ent = resolveEntitlements(freeRows, { isLifetime: false });
    expect(() => assertFeature(ent, 'reports.advanced')).toThrowError(/requires an upgrade/);
    expect(() => assertFeature(ent, 'finance.multi_currency')).not.toThrow();
  });

  it('enforces limits', () => {
    const ent = resolveEntitlements(freeRows, { isLifetime: false });
    expect(() => assertWithinLimit(ent, 'habits.max', 2)).not.toThrow();
    expect(() => assertWithinLimit(ent, 'habits.max', 3)).toThrowError(/Limit of 3/);
    const pro = resolveEntitlements([], { isLifetime: true });
    expect(() => assertWithinLimit(pro, 'habits.max', 10_000)).not.toThrow();
  });
});
