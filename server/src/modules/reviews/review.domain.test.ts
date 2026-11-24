import { describe, expect, it } from 'vitest';
import { buildInsights, pctChange, previousRange, toCsv, type ReviewMetrics } from './review.domain';

const base = (): ReviewMetrics => ({
  habits: { averageRate: null, items: [] },
  tasks: { due: 0, done: 0, completionRate: null, perfectDays: 0 },
  money: { currency: 'USD', incomeMinor: 0n, expenseMinor: 0n, topCategory: null },
  gym: { sessions: 0, workingSets: 0, volumeKg: 0 },
  nutrition: { loggedDays: 0, avgKcal: null, avgWaterMl: null, weightChangeKg: null },
  journal: { entries: 0, avgMood: null },
});

describe('ranges & changes', () => {
  it('finds the previous period of the same length for custom ranges', () => {
    expect(previousRange('2026-11-23', '2026-11-29')).toEqual({ from: '2026-11-16', to: '2026-11-22' });
    expect(previousRange('2026-11-01', '2026-11-30')).toEqual({ from: '2026-10-02', to: '2026-10-31' });
  });

  it('compares a week or month "so far" with the same days of the previous one', () => {
    // Mon–Wed vs last Mon–Wed (not Fri–Sun)
    expect(previousRange('2026-11-23', '2026-11-25', 'week')).toEqual({ from: '2026-11-16', to: '2026-11-18' });
    // Nov 1–24 vs Oct 1–24; Mar 1–31 vs Feb 1–28
    expect(previousRange('2026-11-01', '2026-11-24', 'month')).toEqual({ from: '2026-10-01', to: '2026-10-24' });
    expect(previousRange('2026-03-01', '2026-03-31', 'month')).toEqual({ from: '2026-02-01', to: '2026-02-28' });
  });

  it('computes whole-percent change without a zero baseline', () => {
    expect(pctChange(123, 100)).toBe(23);
    expect(pctChange(80, 100)).toBe(-20);
    expect(pctChange(5, 0)).toBeNull();
  });
});

describe('buildInsights', () => {
  it('returns nothing when there is nothing to say', () => {
    expect(buildInsights(base(), base())).toEqual([]);
  });

  it('names the best and the struggling habit', () => {
    const cur = base();
    cur.habits.items = [
      { id: 'a', name: 'Read', rate: 1 },
      { id: 'b', name: 'No sugar', rate: 0.3 },
      { id: 'c', name: 'New', rate: null },
    ];
    expect(buildInsights(cur, base())).toEqual([
      { code: 'habit_best', tone: 'good', params: { name: 'Read', pct: 100 } },
      { code: 'habit_struggling', tone: 'warn', params: { name: 'No sugar', pct: 30 } },
    ]);
  });

  it('flags spending swings and puts wins before warnings', () => {
    const cur = base();
    const prev = base();
    cur.money.expenseMinor = 12300n;
    prev.money.expenseMinor = 10000n;
    cur.gym.sessions = 4;
    prev.gym.sessions = 2;
    cur.money.topCategory = 'Food';
    const codes = buildInsights(cur, prev).map((i) => i.code);
    expect(codes).toEqual(['gym_more', 'spending_up', 'top_category']);
  });

  it('compares task completion and mood between periods', () => {
    const cur = base();
    const prev = base();
    cur.tasks.completionRate = 0.9;
    prev.tasks.completionRate = 0.6;
    cur.tasks.perfectDays = 4;
    cur.journal.avgMood = 4.2;
    prev.journal.avgMood = 3;
    expect(buildInsights(cur, prev)).toEqual([
      { code: 'tasks_up', tone: 'good', params: { pct: 90, points: 30 } },
      { code: 'perfect_days', tone: 'good', params: { count: 4 } },
      { code: 'mood_up', tone: 'good', params: { mood: 4.2 } },
    ]);
  });

  it('notices a missed training period and ignores tiny weight noise', () => {
    const cur = base();
    const prev = base();
    prev.gym.sessions = 3;
    cur.nutrition.weightChangeKg = 0.1;
    expect(buildInsights(cur, prev).map((i) => i.code)).toEqual(['gym_missed']);
  });
});

describe('toCsv', () => {
  it('escapes quotes, commas and newlines and adds a BOM for Excel', () => {
    const csv = toCsv(['name', 'note'], [['Kebab, plate', 'said "hi"\nthen left'], ['سەمون', null]]);
    expect(csv.startsWith('﻿')).toBe(true);
    expect(csv).toBe('﻿name,note\r\n"Kebab, plate","said ""hi""\nthen left"\r\nسەمون,\r\n');
  });

  it('neutralizes spreadsheet formulas in text cells', () => {
    expect(toCsv(['x'], [['=HYPERLINK("evil")'], [-5]])).toBe('﻿x\r\n"\'=HYPERLINK(""evil"")"\r\n-5\r\n');
  });
});
