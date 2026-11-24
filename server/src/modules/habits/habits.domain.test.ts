import { describe, expect, it } from 'vitest';
import type { LocalDate } from '../../core/dates';
import {
  buildStreak,
  calendar,
  nextMilestone,
  periodRate,
  quitStats,
  successRate,
  valueSaved,
  type LogStatus,
  type Schedule,
} from './habits.domain';

const logs = (entries: Record<LocalDate, LogStatus>) => new Map(Object.entries(entries));
const daily: Schedule = { type: 'daily' };
// 2026-11-23 is a Monday
const TODAY = '2026-11-26'; // Thursday

describe('buildStreak — daily', () => {
  it('counts consecutive done days and keeps the streak while today is pending', () => {
    const r = buildStreak({
      schedule: daily,
      startDate: '2026-11-20',
      today: TODAY,
      logs: logs({ '2026-11-23': 'done', '2026-11-24': 'done', '2026-11-25': 'done' }),
    });
    expect(r).toEqual({ current: 3, best: 3, unit: 'days', todayStatus: 'pending' });
  });

  it('includes today once checked in', () => {
    const r = buildStreak({
      schedule: daily,
      startDate: '2026-11-25',
      today: TODAY,
      logs: logs({ '2026-11-25': 'done', [TODAY]: 'done' }),
    });
    expect(r.current).toBe(2);
    expect(r.todayStatus).toBe('done');
  });

  it('resets on a missed day but remembers the best run', () => {
    const r = buildStreak({
      schedule: daily,
      startDate: '2026-11-18',
      today: TODAY,
      logs: logs({
        '2026-11-18': 'done',
        '2026-11-19': 'done',
        '2026-11-20': 'done',
        // 21st missed
        '2026-11-22': 'done',
        '2026-11-25': 'done',
      }),
    });
    expect(r.best).toBe(3);
    expect(r.current).toBe(1); // 23rd & 24th missed, 25th done
  });

  it('treats skipped days as neutral', () => {
    const r = buildStreak({
      schedule: daily,
      startDate: '2026-11-23',
      today: TODAY,
      logs: logs({ '2026-11-23': 'done', '2026-11-24': 'skipped', '2026-11-25': 'done' }),
    });
    expect(r.current).toBe(2);
  });

  it('returns zeros before the start date', () => {
    const r = buildStreak({ schedule: daily, startDate: '2026-12-01', today: TODAY, logs: logs({}) });
    expect(r.current).toBe(0);
  });
});

describe('buildStreak — weekdays', () => {
  const gymDays: Schedule = { type: 'weekdays', days: [1, 3, 5] }; // Mon, Wed, Fri

  it('ignores unscheduled days', () => {
    const r = buildStreak({
      schedule: gymDays,
      startDate: '2026-11-16',
      today: TODAY,
      // Mon 16, Wed 18, Fri 20, Mon 23, Wed 25 — Tue/Thu/Sat/Sun not required
      logs: logs({
        '2026-11-16': 'done',
        '2026-11-18': 'done',
        '2026-11-20': 'done',
        '2026-11-23': 'done',
        '2026-11-25': 'done',
      }),
    });
    expect(r.current).toBe(5);
    expect(r.todayStatus).toBe('not_scheduled'); // Thursday
  });

  it('counts a bonus day on an unscheduled day', () => {
    const r = buildStreak({
      schedule: gymDays,
      startDate: '2026-11-23',
      today: TODAY,
      logs: logs({ '2026-11-23': 'done', '2026-11-24': 'done', '2026-11-25': 'done' }),
    });
    expect(r.current).toBe(3);
  });
});

describe('buildStreak — weekly', () => {
  const threePerWeek: Schedule = { type: 'weekly', timesPerWeek: 3 };

  it('counts consecutive weeks that hit the target; current week is pending', () => {
    const r = buildStreak({
      schedule: threePerWeek,
      startDate: '2026-11-02',
      today: TODAY,
      logs: logs({
        // week of Nov 2: 3 ✓
        '2026-11-02': 'done',
        '2026-11-04': 'done',
        '2026-11-06': 'done',
        // week of Nov 9: 3 ✓
        '2026-11-09': 'done',
        '2026-11-10': 'done',
        '2026-11-11': 'done',
        // week of Nov 16: 3 ✓
        '2026-11-17': 'done',
        '2026-11-19': 'done',
        '2026-11-21': 'done',
        // current week: 1 so far
        '2026-11-24': 'done',
      }),
    });
    expect(r).toMatchObject({ current: 3, best: 3, unit: 'weeks' });
  });

  it('breaks on a past week below target', () => {
    const r = buildStreak({
      schedule: threePerWeek,
      startDate: '2026-11-02',
      today: TODAY,
      logs: logs({ '2026-11-02': 'done', '2026-11-03': 'done', '2026-11-04': 'done', '2026-11-10': 'done' }),
    });
    expect(r.current).toBe(0);
    expect(r.best).toBe(1);
  });
});

describe('quitStats', () => {
  const tz = 'Asia/Baghdad';

  it('counts clean time from the start when there are no relapses', () => {
    const r = quitStats({
      startedAt: new Date('2026-11-01T18:00:00Z'),
      relapses: [],
      now: new Date('2026-11-26T19:00:00Z'),
      timeZone: tz,
    });
    expect(r.currentDays).toBe(25);
    expect(r.bestDays).toBe(25);
    expect(r.totalCleanDays).toBe(25);
    expect(r.todayStatus).toBe('clean');
  });

  it('restarts the counter after a relapse and keeps the best run', () => {
    const relapse = new Date('2026-11-21T20:00:00Z');
    const r = quitStats({
      startedAt: new Date('2026-11-01T18:00:00Z'),
      relapses: [relapse],
      now: new Date('2026-11-26T20:00:00Z'), // 23:00 in Baghdad, still the 26th
      timeZone: tz,
    });
    expect(r.cleanSince).toEqual(relapse);
    expect(r.currentDays).toBe(5);
    expect(r.bestDays).toBe(20);
    expect(r.relapseCount).toBe(1);
    expect(r.totalCleanDays).toBe(24); // 25 completed days − 1 relapse day
  });

  it('marks today as a relapse day', () => {
    const r = quitStats({
      startedAt: new Date('2026-11-01T00:00:00Z'),
      relapses: [new Date('2026-11-26T10:00:00Z')],
      now: new Date('2026-11-26T12:00:00Z'),
      timeZone: tz,
    });
    expect(r.todayStatus).toBe('relapse');
    expect(r.currentDays).toBe(0);
  });
});

describe('calendar & success rate', () => {
  it('labels each day of a build habit', () => {
    const days = calendar(
      {
        kind: 'build',
        schedule: { type: 'weekdays', days: [1, 3] },
        startDate: '2026-11-23',
        today: '2026-11-25',
        logs: logs({ '2026-11-23': 'done' }),
      },
      '2026-11-22',
      '2026-11-26',
    );
    expect(days.map((d) => d.status)).toEqual(['before_start', 'done', 'not_scheduled', 'pending', 'future']);
  });

  it('labels quit-habit days with relapse counts', () => {
    const days = calendar(
      { kind: 'quit', startDate: '2026-11-23', today: '2026-11-25', relapseCounts: new Map([['2026-11-24', 2]]) },
      '2026-11-23',
      '2026-11-25',
    );
    expect(days).toEqual([
      { date: '2026-11-23', status: 'clean' },
      { date: '2026-11-24', status: 'relapse', count: 2 },
      { date: '2026-11-25', status: 'pending' },
    ]);
  });

  it('computes success over completed days only', () => {
    const rate = successRate({
      kind: 'build',
      schedule: daily,
      startDate: '2026-11-22',
      today: TODAY,
      logs: logs({ '2026-11-22': 'done', '2026-11-23': 'done', '2026-11-24': 'done' }),
    });
    expect(rate).toBe(0.75); // 3 done, 25th missed, today excluded
  });

  it('rates any period, ignoring days that have not happened yet', () => {
    const input = {
      kind: 'build' as const,
      schedule: daily,
      startDate: '2026-11-20',
      today: TODAY,
      logs: logs({ '2026-11-23': 'done', '2026-11-24': 'done', '2026-11-25': 'done' }),
    };
    // Mon 23 → Sun 29: three done, today pending, rest of the week in the future
    expect(periodRate(input, '2026-11-23', '2026-11-29')).toBe(1);
    // the previous week: nothing logged on 20–22 → 0 of 3
    expect(periodRate(input, '2026-11-16', '2026-11-22')).toBe(0);
  });

  it('returns null with nothing to measure', () => {
    expect(successRate({ kind: 'build', schedule: daily, startDate: TODAY, today: TODAY, logs: logs({}) })).toBeNull();
  });
});

describe('milestones & value', () => {
  it('finds the next milestone', () => {
    expect(nextMilestone(0)).toBe(1);
    expect(nextMilestone(7)).toBe(14);
    expect(nextMilestone(5000)).toBeNull();
  });

  it('multiplies clean days by daily cost and time', () => {
    expect(valueSaved(10, 2500n, 90)).toEqual({ moneyMinor: 25000n, minutes: 900 });
    expect(valueSaved(10, null, null)).toEqual({ moneyMinor: null, minutes: null });
  });
});
