/**
 * Single source of truth for monetizable features.
 * The seed script syncs this catalog + the plan matrix into MySQL;
 * the app receives the resolved result from GET /v1/me/entitlements.
 *
 * - "flag"  features are on/off.
 * - "limit" features carry a numeric quota (null = unlimited).
 */
export const FEATURES = {
  'habits.max': { kind: 'limit', description: 'Maximum number of active habits' },
  'tasks.recurring': { kind: 'flag', description: 'Recurring tasks' },
  'goals.max': { kind: 'limit', description: 'Maximum number of active goals' },
  'finance.wallets.max': { kind: 'limit', description: 'Maximum number of wallets' },
  'finance.multi_currency': { kind: 'flag', description: 'Hold and convert USD and IQD' },
  'finance.budgets': { kind: 'flag', description: 'Monthly category budgets' },
  'gym.progression': { kind: 'flag', description: 'Progressive-overload suggestions and 1RM charts' },
  'nutrition.macros': { kind: 'flag', description: 'Macro tracking (protein, carbs, fat)' },
  'reports.advanced': { kind: 'flag', description: 'Relapse-reason, trend and cross-module reports' },
  'export.data': { kind: 'flag', description: 'Export data to CSV / PDF' },
} as const satisfies Record<string, { kind: 'flag' | 'limit'; description: string }>;

export type FeatureKey = keyof typeof FEATURES;
export const FEATURE_KEYS = Object.keys(FEATURES) as FeatureKey[];

export interface FeatureGrant {
  enabled: boolean;
  /** only meaningful for "limit" features; null = unlimited */
  limit: number | null;
}

export type Entitlements = Record<FeatureKey, FeatureGrant>;

export const PLAN_IDS = ['free', 'pro'] as const;
export type PlanId = (typeof PLAN_IDS)[number];
export const DEFAULT_PLAN: PlanId = 'free';

const unlimited: FeatureGrant = { enabled: true, limit: null };
const on: FeatureGrant = { enabled: true, limit: null };
const off: FeatureGrant = { enabled: false, limit: null };
const upTo = (limit: number): FeatureGrant => ({ enabled: true, limit });

export const PLAN_MATRIX: Record<PlanId, { name: string; grants: Entitlements }> = {
  // Free has every feature: free users unlock reports / exports by watching a rewarded ad (in the app),
  // and Pro removes the ads. The matrix stays so a plan can still be limited later.
  free: {
    name: 'Free',
    grants: {
      'habits.max': unlimited,
      'tasks.recurring': on,
      'goals.max': unlimited,
      'finance.wallets.max': unlimited,
      'finance.multi_currency': on,
      'finance.budgets': on,
      'gym.progression': on,
      'nutrition.macros': on,
      'reports.advanced': on,
      'export.data': on,
    },
  },
  pro: {
    name: 'Pro',
    grants: {
      'habits.max': unlimited,
      'tasks.recurring': on,
      'goals.max': unlimited,
      'finance.wallets.max': unlimited,
      'finance.multi_currency': on,
      'finance.budgets': on,
      'gym.progression': on,
      'nutrition.macros': on,
      'reports.advanced': on,
      'export.data': on,
    },
  },
};
