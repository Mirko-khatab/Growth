import { AppError } from '../core/errors';
import { FEATURE_KEYS, PLAN_MATRIX, type Entitlements, type FeatureKey } from './features';

export interface PlanFeatureRow {
  featureKey: string;
  enabled: boolean;
  limit: number | null;
}

/**
 * Builds the full entitlement map for a user.
 * Unknown keys from the DB are ignored; keys missing from the DB default to "off".
 * Lifetime accounts get the Pro grants regardless of what the DB says.
 */
export function resolveEntitlements(rows: PlanFeatureRow[], opts: { isLifetime: boolean }): Entitlements {
  if (opts.isLifetime) return structuredClone(PLAN_MATRIX.pro.grants);

  const byKey = new Map(rows.map((r) => [r.featureKey, r]));
  const result = {} as Entitlements;
  for (const key of FEATURE_KEYS) {
    const row = byKey.get(key);
    result[key] = row ? { enabled: row.enabled, limit: row.limit } : { enabled: false, limit: null };
  }
  return result;
}

export function isEnabled(ent: Entitlements, key: FeatureKey): boolean {
  return ent[key].enabled;
}

/** Throws FEATURE_LOCKED when the flag is off. */
export function assertFeature(ent: Entitlements, key: FeatureKey): void {
  if (!ent[key].enabled) throw AppError.featureLocked(key);
}

/**
 * Throws LIMIT_REACHED when creating one more item would exceed the quota.
 * Usage: `assertWithinLimit(ent, 'habits.max', await repo.countActive(userId))`
 */
export function assertWithinLimit(ent: Entitlements, key: FeatureKey, currentCount: number): void {
  const grant = ent[key];
  if (!grant.enabled) throw AppError.featureLocked(key);
  if (grant.limit !== null && currentCount >= grant.limit) throw AppError.limitReached(key, grant.limit);
}
