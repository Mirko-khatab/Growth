import { describe, expect, it } from 'vitest';
import { epley, roundToStep, sessionStats, suggestNext, type LoggedSet, type PastSession, type Target } from './gym.domain';

const set = (weightKg: number | null, reps: number | null, isWarmup = false): LoggedSet => ({ weightKg, reps, durationSec: null, isWarmup });
const session = (date: string, ...sets: LoggedSet[]): PastSession => ({ date, sets });
const bench: Target = { sets: 3, repMin: 8, repMax: 12, incrementKg: 2.5 };

describe('suggestNext — weight × reps', () => {
  it('starts at the bottom of the range the first time', () => {
    expect(suggestNext('weight_reps', bench, [])).toEqual({ kind: 'first_time', reps: 8 });
  });

  it('adds weight once every target set hits the top of the range', () => {
    const history = [session('2026-11-24', set(40, 10, true), set(60, 12), set(60, 12), set(60, 12))];
    expect(suggestNext('weight_reps', bench, history)).toEqual({ kind: 'increase', weightKg: 62.5, reps: 8, previousKg: 60 });
  });

  it('uses a bigger step for legs when the program says so', () => {
    const squat = { ...bench, incrementKg: 5 };
    const history = [session('2026-11-24', set(100, 12), set(100, 12), set(100, 12))];
    expect(suggestNext('weight_reps', squat, history)).toMatchObject({ kind: 'increase', weightKg: 105 });
  });

  it('keeps the weight and aims for one more rep while inside the range', () => {
    const history = [session('2026-11-24', set(60, 12), set(60, 10), set(60, 9))];
    expect(suggestNext('weight_reps', bench, history)).toEqual({ kind: 'repeat', weightKg: 60, reps: 10 });
  });

  it('does not increase when fewer sets than planned were done', () => {
    const history = [session('2026-11-24', set(60, 12), set(60, 12))];
    expect(suggestNext('weight_reps', bench, history).kind).toBe('repeat');
  });

  it('only judges sets at the top weight (back-off sets do not count against you)', () => {
    const history = [session('2026-11-24', set(60, 12), set(60, 12), set(60, 12), set(50, 6))];
    expect(suggestNext('weight_reps', bench, history).kind).toBe('increase');
  });

  it('deloads 10% after missing the minimum twice at the same weight', () => {
    const history = [
      session('2026-11-24', set(80, 7), set(80, 6), set(80, 6)),
      session('2026-11-20', set(80, 8), set(80, 7), set(80, 6)),
    ];
    expect(suggestNext('weight_reps', bench, history)).toEqual({ kind: 'deload', weightKg: 72.5, reps: 8, previousKg: 80 });
  });

  it('does not deload after a single bad day', () => {
    const history = [session('2026-11-24', set(80, 6), set(80, 6), set(80, 5)), session('2026-11-20', set(77.5, 9), set(77.5, 8), set(77.5, 8))];
    expect(suggestNext('weight_reps', bench, history)).toEqual({ kind: 'repeat', weightKg: 80, reps: 8 });
  });

  it('ignores warm-up only sessions', () => {
    expect(suggestNext('weight_reps', bench, [session('2026-11-24', set(20, 10, true))]).kind).toBe('first_time');
  });
});

describe('suggestNext — bodyweight & timed', () => {
  it('asks for one more rep than the best set', () => {
    expect(suggestNext('reps', bench, [session('d', set(null, 9), set(null, 11), set(null, 8))])).toEqual({ kind: 'more_reps', reps: 12 });
  });

  it('adds 10% (at least 5 s) to timed holds', () => {
    const plank = (sec: number): LoggedSet => ({ weightKg: null, reps: null, durationSec: sec, isWarmup: false });
    expect(suggestNext('duration', bench, [session('d', plank(60))])).toEqual({ kind: 'more_time', durationSec: 66 });
    expect(suggestNext('duration', bench, [session('d', plank(20))])).toEqual({ kind: 'more_time', durationSec: 25 });
  });
});

describe('helpers', () => {
  it('estimates 1RM with Epley', () => {
    expect(epley(100, 1)).toBe(100);
    expect(epley(100, 10)).toBe(133.33);
    expect(epley(null, 10)).toBeNull();
    expect(epley(100, 0)).toBeNull();
  });

  it('rounds to loadable plates', () => {
    expect(roundToStep(72)).toBe(72.5);
    expect(roundToStep(71.4)).toBe(71.25);
  });

  it('summarizes a session over working sets only', () => {
    expect(sessionStats([set(40, 10, true), set(60, 10), set(60, 8)])).toEqual({
      volumeKg: 1080,
      workingSets: 2,
      topWeightKg: 60,
      bestE1rmKg: 80,
    });
  });
});
