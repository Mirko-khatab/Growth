/**
 * Pure habit logic — no DB, no HTTP. Everything here is deterministic given its inputs,
 * which makes streak rules easy to test and reuse in reports.
 */
import {
  DAY_MS,
  addDays,
  daysBetween,
  isoWeekday,
  localDateOf,
  weekStart,
  type LocalDate,
} from '../../core/dates';

export type Schedule =
  | { type: 'daily' }
  | { type: 'weekdays'; days: number[] }
  | { type: 'weekly'; timesPerWeek: number };

export type LogStatus = 'done' | 'skipped';
export type TodayStatus = LogStatus | 'pending' | 'not_scheduled';

export type DayStatus =
  | 'before_start'
  | 'future'
  | 'done'
  | 'skipped'
  | 'missed'
  | 'pending'
  | 'not_scheduled'
  /** weekly habits: an un-logged day is neither missed nor required */
  | 'open'
  | 'clean'
  | 'relapse';

/** Streak lengths worth celebrating (days, or weeks for weekly habits). */
export const MILESTONES = [1, 3, 7, 14, 21, 30, 60, 90, 120, 180, 270, 365, 500, 730, 1000] as const;

export function nextMilestone(current: number): number | null {
  return MILESTONES.find((m) => m > current) ?? null;
}

export function isMilestone(value: number): boolean {
  return (MILESTONES as readonly number[]).includes(value);
}

export function isScheduled(schedule: Schedule, date: LocalDate): boolean {
  return schedule.type === 'weekdays' ? schedule.days.includes(isoWeekday(date)) : true;
}

// ─────────────────────────────── build habits ───────────────────────────────

export interface BuildInput {
  schedule: Schedule;
  startDate: LocalDate;
  today: LocalDate;
  logs: ReadonlyMap<LocalDate, LogStatus>;
}

export interface StreakResult {
  current: number;
  best: number;
  unit: 'days' | 'weeks';
  todayStatus: TodayStatus;
}

/**
 * Daily / weekday habits — a streak counts completed scheduled days:
 *  - done            → +1
 *  - skipped         → neutral (keeps the streak, adds nothing)
 *  - not scheduled   → neutral (a bonus "done" still counts +1)
 *  - today, not done → pending (doesn't break the streak yet)
 *  - otherwise       → missed, streak resets
 *
 * Weekly (N× per week) habits — a streak counts consecutive weeks with ≥ N done days.
 * The current week is pending until it is met; the first (partial) week never breaks it.
 */
export function buildStreak(input: BuildInput): StreakResult {
  const { schedule, startDate, today, logs } = input;
  const todayStatus: TodayStatus =
    logs.get(today) ?? (isScheduled(schedule, today) ? 'pending' : 'not_scheduled');

  if (daysBetween(startDate, today) < 0) {
    return { current: 0, best: 0, unit: schedule.type === 'weekly' ? 'weeks' : 'days', todayStatus };
  }
  if (schedule.type === 'weekly') return { ...weeklyStreak(schedule.timesPerWeek, input), todayStatus };

  let run = 0;
  let best = 0;
  for (let d = startDate; daysBetween(d, today) >= 0; d = addDays(d, 1)) {
    const status = logs.get(d);
    if (status === 'done') {
      best = Math.max(best, ++run);
    } else if (status === 'skipped' || !isScheduled(schedule, d) || d === today) {
      continue;
    } else {
      run = 0;
    }
  }
  return { current: run, best, unit: 'days', todayStatus };
}

function weeklyStreak(target: number, { startDate, today, logs }: BuildInput): Omit<StreakResult, 'todayStatus'> {
  const firstWeek = weekStart(startDate);
  const thisWeek = weekStart(today);
  let run = 0;
  let best = 0;
  for (let w = firstWeek; daysBetween(w, thisWeek) >= 0; w = addDays(w, 7)) {
    let done = 0;
    for (let i = 0; i < 7; i++) if (logs.get(addDays(w, i)) === 'done') done++;
    if (done >= target) {
      best = Math.max(best, ++run);
    } else if (w !== thisWeek && w !== firstWeek) {
      run = 0;
    }
  }
  return { current: run, best, unit: 'weeks' };
}

// ─────────────────────────────── quit habits ───────────────────────────────

export interface QuitInput {
  startedAt: Date;
  /** relapse instants, any order */
  relapses: readonly Date[];
  now: Date;
  timeZone: string;
}

export interface QuitResult {
  /** the live counter starts here */
  cleanSince: Date;
  currentDays: number;
  bestDays: number;
  /** completed local days since starting without any relapse — drives "value saved" */
  totalCleanDays: number;
  relapseCount: number;
  todayStatus: 'clean' | 'relapse';
}

export function quitStats({ startedAt, relapses, now, timeZone }: QuitInput): QuitResult {
  const events = relapses
    .filter((r) => r >= startedAt && r <= now)
    .slice()
    .sort((a, b) => a.getTime() - b.getTime());
  const fullDays = (from: Date, to: Date) => Math.max(0, Math.floor((to.getTime() - from.getTime()) / DAY_MS));

  let bestDays = 0;
  let previous = startedAt;
  for (const r of events) {
    bestDays = Math.max(bestDays, fullDays(previous, r));
    previous = r;
  }
  const currentDays = fullDays(previous, now);
  bestDays = Math.max(bestDays, currentDays);

  const today = localDateOf(now, timeZone);
  const relapseDays = new Set(events.map((r) => localDateOf(r, timeZone)));
  const completedDays = Math.max(0, daysBetween(localDateOf(startedAt, timeZone), today));
  let relapseDaysBeforeToday = 0;
  for (const d of relapseDays) if (d !== today) relapseDaysBeforeToday++;

  return {
    cleanSince: previous,
    currentDays,
    bestDays,
    totalCleanDays: Math.max(0, completedDays - relapseDaysBeforeToday),
    relapseCount: events.length,
    todayStatus: relapseDays.has(today) ? 'relapse' : 'clean',
  };
}

// ─────────────────────────────── calendar & rates ───────────────────────────────

export type CalendarInput =
  | { kind: 'build'; schedule: Schedule; startDate: LocalDate; today: LocalDate; logs: ReadonlyMap<LocalDate, LogStatus> }
  | { kind: 'quit'; startDate: LocalDate; today: LocalDate; relapseCounts: ReadonlyMap<LocalDate, number> };

export interface CalendarDay {
  date: LocalDate;
  status: DayStatus;
  /** quit habits: relapses that day */
  count?: number;
}

export function calendar(input: CalendarInput, from: LocalDate, to: LocalDate): CalendarDay[] {
  const days: CalendarDay[] = [];
  for (let d = from; daysBetween(d, to) >= 0; d = addDays(d, 1)) days.push(dayStatus(input, d));
  return days;
}

function dayStatus(input: CalendarInput, date: LocalDate): CalendarDay {
  if (daysBetween(input.startDate, date) < 0) return { date, status: 'before_start' };
  if (daysBetween(date, input.today) < 0) return { date, status: 'future' };

  if (input.kind === 'quit') {
    const count = input.relapseCounts.get(date) ?? 0;
    if (count > 0) return { date, status: 'relapse', count };
    return { date, status: date === input.today ? 'pending' : 'clean' };
  }

  const log = input.logs.get(date);
  if (log) return { date, status: log };
  if (input.schedule.type === 'weekly') return { date, status: date === input.today ? 'pending' : 'open' };
  if (!isScheduled(input.schedule, date)) return { date, status: 'not_scheduled' };
  return { date, status: date === input.today ? 'pending' : 'missed' };
}

/**
 * Success rate over the last `window` completed days (today excluded — it isn't over yet).
 * build: done / (done + missed); weekly: done / expected; quit: clean / (clean + relapse).
 * null when there is nothing to measure yet.
 */
export function successRate(input: CalendarInput, window = 30): number | null {
  const yesterday = addDays(input.today, -1);
  return rateOf(input, calendar(input, addDays(yesterday, -(window - 1)), yesterday));
}

/**
 * Success rate over any range (weekly / monthly reviews). Days that haven't happened yet
 * or are still pending simply don't count, so a running week isn't penalized.
 */
export function periodRate(input: CalendarInput, from: LocalDate, to: LocalDate): number | null {
  return rateOf(input, calendar(input, from, to));
}

function rateOf(input: CalendarInput, days: CalendarDay[]): number | null {
  if (input.kind === 'build' && input.schedule.type === 'weekly') {
    const tracked = days.filter((d) => d.status !== 'before_start' && d.status !== 'future').length;
    if (tracked === 0) return null;
    const expected = (input.schedule.timesPerWeek * tracked) / 7;
    const done = days.filter((d) => d.status === 'done').length;
    return Math.min(1, done / expected);
  }

  const good = days.filter((d) => d.status === 'done' || d.status === 'clean').length;
  const bad = days.filter((d) => d.status === 'missed' || d.status === 'relapse').length;
  return good + bad === 0 ? null : good / (good + bad);
}

/** Value saved by a quit habit: clean days × what one day of the habit used to cost. */
export function valueSaved(totalCleanDays: number, costPerDayMinor: bigint | null, minutesPerDay: number | null) {
  return {
    moneyMinor: costPerDayMinor === null ? null : costPerDayMinor * BigInt(totalCleanDays),
    minutes: minutesPerDay === null ? null : minutesPerDay * totalCleanDays,
  };
}
