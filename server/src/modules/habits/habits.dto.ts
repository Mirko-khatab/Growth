import type { Habit, Relapse, RelapseReason } from '@prisma/client';
import { localDateOf, type LocalDate } from '../../core/dates';
import { translate, type Locale, type Translations } from '../../core/locale';
import type { Schedule } from './habits.domain';

export interface HabitStatsDto {
  currentStreak: number;
  bestStreak: number;
  streakUnit: 'days' | 'weeks';
  /** build: done | skipped | pending | not_scheduled — quit: clean | relapse */
  todayStatus: string;
  nextMilestone: number | null;
  /** 0..1 over the last 30 completed days, null if nothing to measure */
  successRate30d: number | null;
  // quit habits only
  cleanSince?: string;
  totalCleanDays?: number;
  relapseCount?: number;
  saved?: { money: { amountMinor: bigint; currency: string } | null; minutes: number | null };
}

export function scheduleOf(h: Habit): Schedule {
  if (h.scheduleType === 'weekdays') return { type: 'weekdays', days: (h.scheduleDays as number[] | null) ?? [] };
  if (h.scheduleType === 'weekly') return { type: 'weekly', timesPerWeek: h.timesPerWeek ?? 1 };
  return { type: 'daily' };
}

export function startDateOf(h: Habit, timeZone: string): LocalDate {
  return localDateOf(h.startedAt, timeZone);
}

export function toHabitDto(h: Habit, timeZone: string, stats: HabitStatsDto) {
  return {
    id: h.id,
    kind: h.kind,
    name: h.name,
    icon: h.icon,
    color: h.color,
    schedule: scheduleOf(h),
    startedAt: h.startedAt.toISOString(),
    startDate: startDateOf(h, timeZone),
    costPerDay:
      h.costPerDayMinor !== null && h.costCurrency ? { amountMinor: h.costPerDayMinor, currency: h.costCurrency } : null,
    minutesPerDay: h.minutesPerDay,
    why: h.why,
    reminderTimes: (h.reminderTimes as string[] | null) ?? [],
    sortOrder: h.sortOrder,
    archived: h.archivedAt !== null,
    createdAt: h.createdAt.toISOString(),
    updatedAt: h.updatedAt.toISOString(),
    stats,
  };
}

export function reasonLabel(r: RelapseReason, locale: Locale): string {
  return r.name ?? translate((r.labels as Translations | null) ?? {}, locale);
}

export function toReasonDto(r: RelapseReason, locale: Locale) {
  return { id: r.id, key: r.key, label: reasonLabel(r, locale), icon: r.icon, custom: r.userId !== null };
}

export function toRelapseDto(r: Relapse & { reason: RelapseReason | null }, locale: Locale) {
  return {
    id: r.id,
    habitId: r.habitId,
    occurredAt: r.occurredAt.toISOString(),
    reason: r.reason && !r.reason.deletedAt ? toReasonDto(r.reason, locale) : null,
    trigger: r.trigger,
    mood: r.mood,
    note: r.note,
  };
}
