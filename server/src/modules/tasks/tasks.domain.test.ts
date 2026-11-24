import { describe, expect, it } from 'vitest';
import { completionKey, occursOn, summarize, type SummaryTask, type TaskTiming } from './tasks.domain';

const once = (dueDate: string | null): TaskTiming => ({ recurrence: { type: 'none' }, dueDate, endDate: null });

describe('occursOn', () => {
  it('one-off tasks occur only on their due date; inbox tasks never', () => {
    expect(occursOn(once('2026-11-24'), '2026-11-24')).toBe(true);
    expect(occursOn(once('2026-11-24'), '2026-11-25')).toBe(false);
    expect(occursOn(once(null), '2026-11-24')).toBe(false);
  });

  it('daily tasks respect start and end', () => {
    const t: TaskTiming = { recurrence: { type: 'daily' }, dueDate: '2026-11-20', endDate: '2026-11-30' };
    expect(occursOn(t, '2026-11-19')).toBe(false);
    expect(occursOn(t, '2026-11-25')).toBe(true);
    expect(occursOn(t, '2026-11-30')).toBe(true);
    expect(occursOn(t, '2026-12-01')).toBe(false);
  });

  it('weekday tasks occur on chosen ISO weekdays', () => {
    const t: TaskTiming = { recurrence: { type: 'weekdays', days: [6, 7] }, dueDate: '2026-11-01', endDate: null };
    expect(occursOn(t, '2026-11-28')).toBe(true); // Saturday
    expect(occursOn(t, '2026-11-27')).toBe(false); // Friday
  });

  it('monthly tasks clamp to the last day of short months', () => {
    const t: TaskTiming = { recurrence: { type: 'monthly' }, dueDate: '2026-01-31', endDate: null };
    expect(occursOn(t, '2026-02-28')).toBe(true);
    expect(occursOn(t, '2026-02-27')).toBe(false);
    expect(occursOn(t, '2026-04-30')).toBe(true);
    expect(occursOn(t, '2026-05-31')).toBe(true);
    expect(occursOn(t, '2026-05-30')).toBe(false);
  });
});

describe('summarize', () => {
  const tasks: SummaryTask[] = [
    { id: 'gym', category: 'health', recurrence: { type: 'daily' }, dueDate: '2026-11-23', endDate: null },
    { id: 'report', category: 'work', ...once('2026-11-24') },
    { id: 'someday', category: 'home', ...once(null) },
  ];
  const done = new Set([completionKey('gym', '2026-11-23'), completionKey('gym', '2026-11-24'), completionKey('report', '2026-11-24')]);

  it('counts due and done per day, perfect days and categories', () => {
    const s = summarize(tasks, done, '2026-11-23', '2026-11-25');
    expect(s.days).toEqual([
      { date: '2026-11-23', due: 1, done: 1 },
      { date: '2026-11-24', due: 2, done: 2 },
      { date: '2026-11-25', due: 1, done: 0 },
    ]);
    expect(s.totalDue).toBe(4);
    expect(s.completionRate).toBe(0.75);
    expect(s.perfectDays).toBe(2);
    expect(s.byCategory).toEqual([
      { category: 'health', due: 3, done: 2 },
      { category: 'work', due: 1, done: 1 },
    ]);
  });

  it('returns a null rate when nothing is due', () => {
    expect(summarize([], new Set(), '2026-11-23', '2026-11-23').completionRate).toBeNull();
  });
});
