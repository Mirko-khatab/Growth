import { z } from 'zod';

/**
 * A calendar date in the user's timezone, "YYYY-MM-DD".
 * Habits, logs and reports work on local dates — "did I do it on Tuesday" depends
 * on where the user is, not on UTC.
 */
export type LocalDate = string;

export const DAY_MS = 24 * 60 * 60 * 1000;

export const LocalDateSchema = z
  .string()
  .regex(/^\d{4}-\d{2}-\d{2}$/, 'Expected YYYY-MM-DD')
  .refine((s) => fromEpochDay(toEpochDay(s)) === s, 'Invalid calendar date');

/** Local wall-clock time "HH:mm". */
export const TimeOfDaySchema = z.string().regex(/^([01]\d|2[0-3]):[0-5]\d$/, 'Expected HH:mm');

/** Inclusive local-date range, capped so a single request can't scan years of data. */
export function rangeQuery(maxDays: number) {
  return z
    .object({ from: LocalDateSchema, to: LocalDateSchema })
    .refine((q) => q.from <= q.to, { message: '`from` must be on or before `to`' })
    .refine((q) => daysBetween(q.from, q.to) < maxDays, { message: `Range is limited to ${maxDays} days` });
}

export function daysInMonth(year: number, month: number): number {
  return new Date(Date.UTC(year, month, 0)).getUTCDate();
}

/** Same day-of-month `months` away, clamped to the target month's length (Mar 31 − 1 → Feb 28). */
export function addMonths(date: LocalDate, months: number): LocalDate {
  const [y, m, d] = date.split('-').map(Number) as [number, number, number];
  const total = y * 12 + (m - 1) + months;
  const ty = Math.floor(total / 12);
  const tm = (total % 12) + 1;
  const day = Math.min(d, daysInMonth(ty, tm));
  return `${String(ty).padStart(4, '0')}-${String(tm).padStart(2, '0')}-${String(day).padStart(2, '0')}`;
}

export function toEpochDay(date: LocalDate): number {
  const [y, m, d] = date.split('-').map(Number);
  return Math.floor(Date.UTC(y!, m! - 1, d!) / DAY_MS);
}

export function fromEpochDay(day: number): LocalDate {
  return new Date(day * DAY_MS).toISOString().slice(0, 10);
}

export function addDays(date: LocalDate, days: number): LocalDate {
  return fromEpochDay(toEpochDay(date) + days);
}

export function daysBetween(from: LocalDate, to: LocalDate): number {
  return toEpochDay(to) - toEpochDay(from);
}

/** ISO weekday: Monday = 1 … Sunday = 7 (1970-01-01 was a Thursday). */
export function isoWeekday(date: LocalDate): number {
  return ((((toEpochDay(date) + 3) % 7) + 7) % 7) + 1;
}

/** Monday of the ISO week containing `date`. */
export function weekStart(date: LocalDate): LocalDate {
  return addDays(date, -(isoWeekday(date) - 1));
}

const dateFormatters = new Map<string, Intl.DateTimeFormat>();

/** The local calendar date of an instant in an IANA timezone. */
export function localDateOf(instant: Date, timeZone: string): LocalDate {
  let fmt = dateFormatters.get(timeZone);
  if (!fmt) {
    // en-CA formats as YYYY-MM-DD
    fmt = new Intl.DateTimeFormat('en-CA', { timeZone, year: 'numeric', month: '2-digit', day: '2-digit' });
    dateFormatters.set(timeZone, fmt);
  }
  return fmt.format(instant);
}

const partFormatters = new Map<string, Intl.DateTimeFormat>();

/** Local ISO weekday (1–7) and hour (0–23) of an instant — used by time-of-day reports. */
export function localWeekdayHour(instant: Date, timeZone: string): { weekday: number; hour: number } {
  let fmt = partFormatters.get(timeZone);
  if (!fmt) {
    fmt = new Intl.DateTimeFormat('en-US', { timeZone, hour: 'numeric', hourCycle: 'h23' });
    partFormatters.set(timeZone, fmt);
  }
  const hour = Number(fmt.formatToParts(instant).find((p) => p.type === 'hour')?.value ?? 0);
  return { weekday: isoWeekday(localDateOf(instant, timeZone)), hour };
}

/** Prisma returns @db.Date columns as UTC-midnight Dates. */
export const dbDateToLocal = (d: Date): LocalDate => d.toISOString().slice(0, 10);
export const localToDbDate = (d: LocalDate): Date => new Date(`${d}T00:00:00.000Z`);

export function isValidTimeZone(tz: string): boolean {
  try {
    new Intl.DateTimeFormat('en-US', { timeZone: tz });
    return true;
  } catch {
    return false;
  }
}
