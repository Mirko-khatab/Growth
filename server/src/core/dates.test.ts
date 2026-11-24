import { describe, expect, it } from 'vitest';
import { LocalDateSchema, addDays, isoWeekday, localDateOf, localWeekdayHour, weekStart } from './dates';

describe('dates', () => {
  it('computes ISO weekdays and week starts', () => {
    expect(isoWeekday('2026-11-23')).toBe(1); // Monday
    expect(isoWeekday('2026-11-29')).toBe(7); // Sunday
    expect(weekStart('2026-11-27')).toBe('2026-11-23');
    expect(weekStart('2026-11-23')).toBe('2026-11-23');
  });

  it('adds days across month and year boundaries', () => {
    expect(addDays('2026-12-31', 1)).toBe('2027-01-01');
    expect(addDays('2024-03-01', -1)).toBe('2024-02-29');
  });

  it('resolves local dates in a timezone', () => {
    // 22:30 UTC on the 23rd is already 01:30 on the 24th in Baghdad (UTC+3)
    const instant = new Date('2026-11-23T22:30:00Z');
    expect(localDateOf(instant, 'UTC')).toBe('2026-11-23');
    expect(localDateOf(instant, 'Asia/Baghdad')).toBe('2026-11-24');
    expect(localWeekdayHour(instant, 'Asia/Baghdad')).toEqual({ weekday: 2, hour: 1 });
  });

  it('validates real calendar dates only', () => {
    expect(LocalDateSchema.safeParse('2026-02-28').success).toBe(true);
    expect(LocalDateSchema.safeParse('2026-02-30').success).toBe(false);
    expect(LocalDateSchema.safeParse('26-2-1').success).toBe(false);
  });
});
