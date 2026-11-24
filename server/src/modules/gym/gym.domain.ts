/**
 * Pure gym logic: progressive-overload suggestions, estimated 1RM, session stats.
 * No DB, no HTTP — every rule is unit-tested.
 */

export type Metric = 'weight_reps' | 'reps' | 'duration';

export interface LoggedSet {
  weightKg: number | null;
  reps: number | null;
  durationSec: number | null;
  isWarmup: boolean;
}

/** One past session's sets for a single exercise. */
export interface PastSession {
  date: string;
  sets: LoggedSet[];
}

export interface Target {
  sets: number;
  repMin: number;
  repMax: number;
  incrementKg: number;
}

export type Suggestion =
  | { kind: 'first_time'; reps: number }
  | { kind: 'increase'; weightKg: number; reps: number; previousKg: number }
  | { kind: 'repeat'; weightKg: number; reps: number }
  | { kind: 'deload'; weightKg: number; reps: number; previousKg: number }
  | { kind: 'more_reps'; reps: number }
  | { kind: 'more_time'; durationSec: number };

/** Used when an exercise isn't in the active program. */
export const DEFAULT_TARGET: Omit<Target, 'incrementKg'> = { sets: 3, repMin: 8, repMax: 12 };

/** Legs move more weight, so they progress in bigger jumps. */
export function defaultIncrementKg(muscle: string): number {
  return muscle === 'legs' ? 5 : 2.5;
}

const round2 = (n: number) => Math.round(n * 100) / 100;

/** Nearest loadable weight (smallest common plate pair is 2 × 0.625 = 1.25 kg). */
export function roundToStep(kg: number, step = 1.25): number {
  return round2(Math.round(kg / step) * step);
}

/** Epley estimate: w × (1 + reps / 30). A single rep is the weight itself. */
export function epley(weightKg: number | null, reps: number | null): number | null {
  if (!weightKg || !reps || reps <= 0) return null;
  return reps === 1 ? weightKg : round2(weightKg * (1 + reps / 30));
}

const working = (sets: LoggedSet[]) => sets.filter((s) => !s.isWarmup);

function topWeight(sets: LoggedSet[]): number | null {
  const weights = working(sets)
    .filter((s) => s.weightKg !== null && s.reps)
    .map((s) => s.weightKg!);
  return weights.length ? Math.max(...weights) : null;
}

/** Working sets done at the session's heaviest weight. */
function atTop(sets: LoggedSet[]): LoggedSet[] {
  const top = topWeight(sets);
  return top === null ? [] : working(sets).filter((s) => s.weightKg === top && s.reps);
}

const missedMin = (sets: LoggedSet[], repMin: number) => atTop(sets).some((s) => s.reps! < repMin);

/**
 * What to aim for next time.
 *
 * weight × reps (double progression):
 *  - every target set at the top weight hit the TOP of the rep range → add the increment
 *  - missed the BOTTOM of the range at the same weight two sessions running → deload 10%
 *  - otherwise → same weight, one more rep than your weakest set (capped at the range top)
 * bodyweight: one more rep than your best set.  timed: +10% (at least 5 s).
 *
 * `history` is newest first.
 */
export function suggestNext(metric: Metric, target: Target, history: PastSession[]): Suggestion {
  const last = history[0];

  if (metric === 'reps') {
    const best = Math.max(0, ...(last ? working(last.sets).map((s) => s.reps ?? 0) : []));
    return best > 0 ? { kind: 'more_reps', reps: best + 1 } : { kind: 'first_time', reps: target.repMin };
  }
  if (metric === 'duration') {
    const best = Math.max(0, ...(last ? working(last.sets).map((s) => s.durationSec ?? 0) : []));
    return best > 0 ? { kind: 'more_time', durationSec: best + Math.max(5, Math.round(best * 0.1)) } : { kind: 'first_time', reps: 0 };
  }

  const top = last ? topWeight(last.sets) : null;
  if (!last || top === null) return { kind: 'first_time', reps: target.repMin };

  const topSets = atTop(last.sets);
  if (topSets.length >= target.sets && topSets.every((s) => s.reps! >= target.repMax)) {
    return { kind: 'increase', weightKg: round2(top + target.incrementKg), reps: target.repMin, previousKg: top };
  }

  const previous = history[1];
  if (
    missedMin(last.sets, target.repMin) &&
    previous &&
    topWeight(previous.sets) === top &&
    missedMin(previous.sets, target.repMin)
  ) {
    return { kind: 'deload', weightKg: roundToStep(top * 0.9), reps: target.repMin, previousKg: top };
  }

  const weakest = Math.min(...topSets.map((s) => s.reps!));
  return { kind: 'repeat', weightKg: top, reps: Math.min(target.repMax, Math.max(target.repMin, weakest + 1)) };
}

export interface SessionStats {
  /** Σ weight × reps over working sets */
  volumeKg: number;
  workingSets: number;
  topWeightKg: number | null;
  bestE1rmKg: number | null;
}

export function sessionStats(sets: LoggedSet[]): SessionStats {
  const w = working(sets);
  let volume = 0;
  let best: number | null = null;
  for (const s of w) {
    if (s.weightKg && s.reps) volume += s.weightKg * s.reps;
    const e = epley(s.weightKg, s.reps);
    if (e !== null && (best === null || e > best)) best = e;
  }
  return { volumeKg: round2(volume), workingSets: w.length, topWeightKg: topWeight(sets), bestE1rmKg: best };
}
