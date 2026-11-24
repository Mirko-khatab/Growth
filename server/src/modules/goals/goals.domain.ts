/**
 * Pure goal progress. Works for growing targets (24 books) and shrinking ones (90 → 80 kg).
 */
export type GoalType = 'increment' | 'absolute' | 'milestones';

export interface GoalShape {
  type: GoalType;
  startValue: number | null;
  targetValue: number | null;
}

export interface ProgressInput {
  /** increment: sum of all entries. absolute: the most recent entry (null if none). */
  aggregate: number | null;
  /** milestones: linked task counts */
  linked: { total: number; done: number };
}

export interface GoalProgress {
  /** the value to display; null for milestone goals */
  current: number | null;
  /** 0..1 */
  ratio: number;
  reached: boolean;
}

export function goalProgress(goal: GoalShape, input: ProgressInput): GoalProgress {
  if (goal.type === 'milestones') {
    const { total, done } = input.linked;
    const ratio = total === 0 ? 0 : done / total;
    return { current: null, ratio, reached: total > 0 && done >= total };
  }

  const start = goal.startValue ?? 0;
  const target = goal.targetValue ?? start;
  const current =
    goal.type === 'increment' ? round2(start + (input.aggregate ?? 0)) : (input.aggregate ?? start);

  if (target === start) return { current, ratio: current === target ? 1 : 0, reached: current === target };
  // (current − start) / (target − start) handles both directions: the signs cancel for shrinking goals
  const ratio = clamp01((current - start) / (target - start));
  return { current, ratio, reached: ratio >= 1 };
}

const clamp01 = (n: number) => Math.min(1, Math.max(0, n));
const round2 = (n: number) => Math.round(n * 100) / 100;
