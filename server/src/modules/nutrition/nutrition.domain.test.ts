import { describe, expect, it } from 'vitest';
import { macroSplit, movingAverage, remainingKcal, scale, sum, trendChange } from './nutrition.domain';

const samoon = { kcal: 250, proteinG: 8, carbsG: 50, fatG: 1.5 };

describe('nutrition domain', () => {
  it('scales a serving and rounds to 0.1', () => {
    expect(scale(samoon, 1.5)).toEqual({ kcal: 375, proteinG: 12, carbsG: 75, fatG: 2.3 });
    expect(scale(samoon, 0.33).kcal).toBe(82.5);
  });

  it('sums entries without float drift', () => {
    const t = sum([
      { kcal: 0.1, proteinG: 0.2, carbsG: 0, fatG: 0 },
      { kcal: 0.2, proteinG: 0.1, carbsG: 0, fatG: 0 },
    ]);
    expect(t.kcal).toBe(0.3);
    expect(t.proteinG).toBe(0.3);
    expect(sum([])).toEqual({ kcal: 0, proteinG: 0, carbsG: 0, fatG: 0 });
  });

  it('adds activity back to the calorie budget', () => {
    expect(remainingKcal(2200, 1500, 300)).toBe(1000);
    expect(remainingKcal(2200, 2600, 0)).toBe(-400);
  });

  it('splits calories by macro', () => {
    expect(macroSplit({ kcal: 0, proteinG: 25, carbsG: 25, fatG: 0 })).toEqual({ protein: 50, carbs: 50, fat: 0 });
    expect(macroSplit({ kcal: 0, proteinG: 0, carbsG: 0, fatG: 0 })).toBeNull();
  });

  it('smooths weight with a trailing average and reports the trend', () => {
    const points = [
      { date: '2026-11-20', weightKg: 90 },
      { date: '2026-11-21', weightKg: 91 }, // water weight spike
      { date: '2026-11-22', weightKg: 89.5 },
      { date: '2026-11-23', weightKg: 89.5 },
    ];
    expect(movingAverage(points, 3).map((p) => p.weightKg)).toEqual([90, 90.5, 90.17, 90]);
    expect(trendChange(points, 3)).toBe(0);
    expect(trendChange(points.slice(0, 1))).toBeNull();
  });
});
