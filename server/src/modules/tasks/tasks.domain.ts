/**
 * Pure task logic: when does a task occur, and how did a range of days go.
 */
import { addDays, daysBetween, daysInMonth, isoWeekday, type LocalDate } from '../../core/dates';

export const TASK_CATEGORIES = ['personal', 'work', 'health', 'learning', 'home', 'family', 'finance', 'other'] as const;
export type TaskCategory = (typeof TASK_CATEGORIES)[number];

export type Recurrence =
  | { type: 'none' }
  | { type: 'daily' }
  | { type: 'weekdays'; days: number[] }
  | { type: 'monthly' };

export interface TaskTiming {
  recurrence: Recurrence;
  /** one-off: due day (null = inbox). recurring: first occurrence. */
  dueDate: LocalDate | null;
  /** recurring only: last possible occurrence (inclusive) */
  endDate: LocalDate | null;
}

/** Does the task have an occurrence on `date`? */
export function occursOn(t: TaskTiming, date: LocalDate): boolean {
  if (!t.dueDate) return false;
  if (t.recurrence.type === 'none') return t.dueDate === date;
  if (daysBetween(t.dueDate, date) < 0) return false;
  if (t.endDate && daysBetween(date, t.endDate) < 0) return false;

  switch (t.recurrence.type) {
    case 'daily':
      return true;
    case 'weekdays':
      return t.recurrence.days.includes(isoWeekday(date));
    case 'monthly': {
      // the 31st recurs on the last day of shorter months
      const [y, m, d] = date.split('-').map(Number) as [number, number, number];
      const anchor = Number(t.dueDate.slice(8, 10));
      return d === Math.min(anchor, daysInMonth(y, m));
    }
  }
}

export interface SummaryTask extends TaskTiming {
  id: string;
  category: string;
}

export interface DaySummary {
  date: LocalDate;
  due: number;
  done: number;
}

export interface RangeSummary {
  days: DaySummary[];
  totalDue: number;
  totalDone: number;
  /** 0..1, null when nothing was due */
  completionRate: number | null;
  /** days where everything due was done */
  perfectDays: number;
  byCategory: { category: string; due: number; done: number }[];
}

/**
 * How a range of days went. `completions` are "taskId|date" keys.
 * Future days are included (so the week view shows what's planned) but only count as done if done.
 */
export function summarize(
  tasks: readonly SummaryTask[],
  completions: ReadonlySet<string>,
  from: LocalDate,
  to: LocalDate,
): RangeSummary {
  const days: DaySummary[] = [];
  const categories = new Map<string, { due: number; done: number }>();
  let totalDue = 0;
  let totalDone = 0;
  let perfectDays = 0;

  for (let date = from; daysBetween(date, to) >= 0; date = addDays(date, 1)) {
    let due = 0;
    let done = 0;
    for (const t of tasks) {
      if (!occursOn(t, date)) continue;
      const isDone = completions.has(completionKey(t.id, date));
      due++;
      if (isDone) done++;
      const cat = categories.get(t.category) ?? { due: 0, done: 0 };
      cat.due++;
      if (isDone) cat.done++;
      categories.set(t.category, cat);
    }
    days.push({ date, due, done });
    totalDue += due;
    totalDone += done;
    if (due > 0 && done === due) perfectDays++;
  }

  return {
    days,
    totalDue,
    totalDone,
    completionRate: totalDue ? totalDone / totalDue : null,
    perfectDays,
    byCategory: [...categories.entries()]
      .map(([category, v]) => ({ category, ...v }))
      .sort((a, b) => b.due - a.due),
  };
}

export const completionKey = (taskId: string, date: LocalDate) => `${taskId}|${date}`;
