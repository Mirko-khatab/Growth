import { describe, expect, it } from 'vitest';
import { goalProgress } from './goals.domain';

const none = { total: 0, done: 0 };

describe('goalProgress', () => {
  it('increment goals add entries to the start value', () => {
    const p = goalProgress({ type: 'increment', startValue: 0, targetValue: 24 }, { aggregate: 6, linked: none });
    expect(p).toEqual({ current: 6, ratio: 0.25, reached: false });
  });

  it('absolute goals work in the shrinking direction (weight loss)', () => {
    const goal = { type: 'absolute' as const, startValue: 90, targetValue: 80 };
    expect(goalProgress(goal, { aggregate: 85, linked: none })).toEqual({ current: 85, ratio: 0.5, reached: false });
    expect(goalProgress(goal, { aggregate: 79.5, linked: none }).reached).toBe(true);
    // gaining weight never shows negative progress
    expect(goalProgress(goal, { aggregate: 92, linked: none }).ratio).toBe(0);
  });

  it('absolute goals without entries sit at the start', () => {
    expect(goalProgress({ type: 'absolute', startValue: 90, targetValue: 80 }, { aggregate: null, linked: none }).current).toBe(90);
  });

  it('milestone goals follow linked tasks', () => {
    const goal = { type: 'milestones' as const, startValue: null, targetValue: null };
    expect(goalProgress(goal, { aggregate: null, linked: { total: 4, done: 1 } })).toEqual({ current: null, ratio: 0.25, reached: false });
    expect(goalProgress(goal, { aggregate: null, linked: { total: 4, done: 4 } }).reached).toBe(true);
    expect(goalProgress(goal, { aggregate: null, linked: none }).reached).toBe(false);
  });

  it('avoids float drift when summing decimals', () => {
    const p = goalProgress({ type: 'increment', startValue: 0, targetValue: 1 }, { aggregate: 0.1 + 0.2, linked: none });
    expect(p.current).toBe(0.3);
  });
});
