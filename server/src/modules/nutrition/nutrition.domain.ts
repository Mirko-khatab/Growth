/**
 * Pure nutrition logic: scaling servings, daily totals, energy balance, weight trend.
 */

export interface Macros {
  kcal: number;
  proteinG: number;
  carbsG: number;
  fatG: number;
}

export const ZERO: Macros = { kcal: 0, proteinG: 0, carbsG: 0, fatG: 0 };

const round1 = (n: number) => Math.round(n * 10) / 10;

/** A food's per-serving values × servings, rounded to 0.1. */
export function scale(perServing: Macros, servings: number): Macros {
  return {
    kcal: round1(perServing.kcal * servings),
    proteinG: round1(perServing.proteinG * servings),
    carbsG: round1(perServing.carbsG * servings),
    fatG: round1(perServing.fatG * servings),
  };
}

export function sum(items: readonly Macros[]): Macros {
  const total = items.reduce(
    (acc, m) => ({
      kcal: acc.kcal + m.kcal,
      proteinG: acc.proteinG + m.proteinG,
      carbsG: acc.carbsG + m.carbsG,
      fatG: acc.fatG + m.fatG,
    }),
    ZERO,
  );
  return { kcal: round1(total.kcal), proteinG: round1(total.proteinG), carbsG: round1(total.carbsG), fatG: round1(total.fatG) };
}

/**
 * Calories left today: target − eaten + burned through activity.
 * Negative means over the target.
 */
export function remainingKcal(targetKcal: number, eatenKcal: number, activeKcal: number): number {
  return Math.round(targetKcal - eatenKcal + activeKcal);
}

/** Share of calories from each macro (4 / 4 / 9 kcal per gram); null when nothing was eaten. */
export function macroSplit(m: Macros): { protein: number; carbs: number; fat: number } | null {
  const p = m.proteinG * 4;
  const c = m.carbsG * 4;
  const f = m.fatG * 9;
  const total = p + c + f;
  if (total === 0) return null;
  return { protein: round1((p / total) * 100), carbs: round1((c / total) * 100), fat: round1((f / total) * 100) };
}

export interface WeighIn {
  date: string;
  weightKg: number;
}

/**
 * Trailing moving average over the last `window` weigh-ins (not calendar days, so gaps
 * don't distort it). Day-to-day water swings hide the real trend; this shows it.
 * Input in chronological order.
 */
export function movingAverage(points: readonly WeighIn[], window = 7): WeighIn[] {
  return points.map((p, i) => {
    const slice = points.slice(Math.max(0, i - window + 1), i + 1);
    return { date: p.date, weightKg: Math.round((slice.reduce((s, x) => s + x.weightKg, 0) / slice.length) * 100) / 100 };
  });
}

/** Change of the smoothed trend between the first and last point; null with < 2 weigh-ins. */
export function trendChange(points: readonly WeighIn[], window = 7): number | null {
  if (points.length < 2) return null;
  const avg = movingAverage(points, window);
  return Math.round((avg.at(-1)!.weightKg - avg[0]!.weightKg) * 100) / 100;
}
