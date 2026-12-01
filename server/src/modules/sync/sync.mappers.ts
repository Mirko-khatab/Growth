/** Database row → wire row. Pure, so the shapes are unit-tested without MySQL. */
import type {
  Habit,
  HabitLog,
  JournalEntry,
  Medication,
  MedicationLog,
  Relapse,
  RelapseReason,
  Task,
  TaskCompletion,
} from '@prisma/client';
import { dbDateToLocal } from '../../core/dates';
import { scheduleOf } from '../habits/habits.dto';

export const habitLogKey = (habitId: string, date: string) => `${habitId}|${date}`;
export const completionKey = (taskId: string, date: string) => `${taskId}|${date}`;
export const doseKey = (medicationId: string, date: string, time: string) => `${medicationId}|${date}|${time}`;

export function habitToWire(h: Habit) {
  return {
    id: h.id,
    kind: h.kind,
    name: h.name,
    icon: h.icon,
    color: h.color,
    schedule: scheduleOf(h),
    startedAt: h.startedAt.toISOString(),
    costPerDay:
      h.costPerDayMinor !== null && h.costCurrency
        ? { amountMinor: h.costPerDayMinor.toString(), currency: h.costCurrency }
        : null,
    minutesPerDay: h.minutesPerDay,
    why: h.why,
    reminderTimes: (h.reminderTimes as string[] | null) ?? [],
    sortOrder: h.sortOrder,
    archived: h.archivedAt !== null,
    deleted: h.deletedAt !== null,
    updatedAt: h.updatedAt.toISOString(),
  };
}

export function habitLogToWire(l: HabitLog) {
  return {
    id: l.id,
    habitId: l.habitId,
    date: dbDateToLocal(l.date),
    status: l.status,
    note: l.note,
    deleted: false,
    updatedAt: l.updatedAt.toISOString(),
  };
}

export function relapseToWire(r: Relapse & { reason: Pick<RelapseReason, 'key' | 'userId'> | null }) {
  return {
    id: r.id,
    habitId: r.habitId,
    occurredAt: r.occurredAt.toISOString(),
    reasonId: r.reason && r.reason.userId !== null ? r.reasonId : null,
    reasonKey: r.reason && r.reason.userId === null ? r.reason.key : null,
    trigger: r.trigger,
    mood: r.mood,
    note: r.note,
    deleted: r.deletedAt !== null,
    updatedAt: r.updatedAt.toISOString(),
  };
}

export function reasonToWire(r: RelapseReason) {
  return {
    id: r.id,
    preset: r.userId === null,
    key: r.key,
    labels: (r.labels as Record<string, string> | null) ?? null,
    name: r.name,
    icon: r.icon,
    sortOrder: r.sortOrder,
    deleted: r.deletedAt !== null,
  };
}

export function taskToWire(t: Task) {
  return {
    id: t.id,
    title: t.title,
    notes: t.notes,
    category: t.category,
    priority: t.priority,
    dueDate: t.dueDate ? dbDateToLocal(t.dueDate) : null,
    dueTime: t.dueTime,
    recurrence:
      t.recurrence === 'weekdays'
        ? { type: 'weekdays' as const, days: (t.recurrenceDays as number[] | null) ?? [] }
        : { type: t.recurrence },
    endDate: t.endDate ? dbDateToLocal(t.endDate) : null,
    goalId: t.goalId,
    reminderMinutes: t.reminderMinutes,
    sortOrder: t.sortOrder,
    deleted: t.deletedAt !== null,
    updatedAt: t.updatedAt.toISOString(),
  };
}

export function completionToWire(c: TaskCompletion) {
  return { id: c.id, taskId: c.taskId, date: dbDateToLocal(c.date), deleted: false };
}

export function journalToWire(e: JournalEntry) {
  return {
    id: e.id,
    date: dbDateToLocal(e.date),
    mood: e.mood,
    wins: e.wins,
    improve: e.improve,
    note: e.note,
    deleted: false,
    updatedAt: e.updatedAt.toISOString(),
  };
}

export function medicationToWire(m: Medication) {
  return {
    id: m.id,
    name: m.name,
    dose: m.dose,
    times: (m.times as string[] | null) ?? [],
    days: (m.days as number[] | null) ?? [],
    startDate: dbDateToLocal(m.startDate),
    endDate: m.endDate ? dbDateToLocal(m.endDate) : null,
    notes: m.notes,
    color: m.color,
    archived: m.archived,
    deleted: m.deletedAt !== null,
    updatedAt: m.updatedAt.toISOString(),
  };
}

export function medicationLogToWire(l: MedicationLog) {
  return {
    id: l.id,
    medicationId: l.medicationId,
    date: dbDateToLocal(l.date),
    time: l.time,
    status: l.status,
    takenAt: l.takenAt?.toISOString() ?? null,
    deleted: false,
    updatedAt: l.updatedAt.toISOString(),
  };
}