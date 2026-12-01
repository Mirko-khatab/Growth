/**
 * Wire format of /v1/sync. The app keeps the "daily core" (habits, tasks, journal) in a local database
 * and exchanges whole rows with the server; every row carries `deleted` so deletes travel too.
 * Rows are full snapshots (not patches): last write to reach the server wins.
 */
import { z } from 'zod';
import { LocalDateSchema, TimeOfDaySchema } from '../../core/dates';
import { SUPPORTED_CURRENCIES } from '../../core/money';
import { TASK_CATEGORIES } from '../tasks/tasks.domain';
import { ScheduleSchema } from '../habits/habits.schemas';

/** Client ids are UUIDs (v7 preferred, but any version is accepted so older rows still sync). */
const Id = z.string().uuid();
const Deleted = z.boolean().default(false);
const Text = (max: number) => z.string().max(max).nullable().default(null);
const MAX_ROWS = 1000;

export const HabitRow = z.object({
  id: Id,
  kind: z.enum(['build', 'quit']),
  name: z.string().trim().min(1).max(120),
  icon: z.string().max(48).default('spark'),
  color: z.string().regex(/^#[0-9A-Fa-f]{6}$/).default('#46BEBC'),
  schedule: ScheduleSchema.default({ type: 'daily' }),
  startedAt: z.coerce.date(),
  /** minor units as a string (no float rounding) */
  costPerDay: z
    .object({ amountMinor: z.string().regex(/^\d{1,15}$/), currency: z.enum(SUPPORTED_CURRENCIES) })
    .nullable()
    .default(null),
  minutesPerDay: z.number().int().min(0).max(1440).nullable().default(null),
  why: Text(500),
  reminderTimes: z.array(TimeOfDaySchema).max(5).default([]),
  sortOrder: z.number().int().default(0),
  archived: z.boolean().default(false),
  deleted: Deleted,
});

export const HabitLogRow = z.object({
  id: Id,
  habitId: Id,
  date: LocalDateSchema,
  status: z.enum(['done', 'skipped']),
  note: Text(500),
  deleted: Deleted,
});

export const RelapseRow = z.object({
  id: Id,
  habitId: Id,
  occurredAt: z.coerce.date(),
  /** one of the user's own reasons */
  reasonId: Id.nullable().default(null),
  /** a preset reason, by its stable key (preset ids differ per server; the app bundles the presets) */
  reasonKey: z.string().max(48).nullable().default(null),
  trigger: Text(255),
  mood: z.number().int().min(1).max(5).nullable().default(null),
  note: Text(5000),
  deleted: Deleted,
});

/** Only the user's own reasons sync; presets are bundled in the app and referenced by key. */
export const RelapseReasonRow = z.object({
  id: Id,
  name: z.string().trim().min(1).max(80),
  icon: z.string().max(48).default('help'),
  sortOrder: z.number().int().default(0),
  deleted: Deleted,
});

export const TaskRow = z.object({
  id: Id,
  title: z.string().trim().min(1).max(200),
  notes: Text(10000),
  category: z.enum(TASK_CATEGORIES).default('personal'),
  priority: z.enum(['low', 'medium', 'high']).default('medium'),
  dueDate: LocalDateSchema.nullable().default(null),
  dueTime: TimeOfDaySchema.nullable().default(null),
  recurrence: z
    .discriminatedUnion('type', [
      z.object({ type: z.literal('none') }),
      z.object({ type: z.literal('daily') }),
      z.object({ type: z.literal('weekdays'), days: z.array(z.number().int().min(1).max(7)).min(1).max(7) }),
      z.object({ type: z.literal('monthly') }),
    ])
    .default({ type: 'none' }),
  endDate: LocalDateSchema.nullable().default(null),
  goalId: Id.nullable().default(null),
  /** minutes before the due time to remind (0 = at the time); null = no reminder */
  reminderMinutes: z.number().int().min(0).max(10080).nullable().default(null),
  sortOrder: z.number().int().default(0),
  deleted: Deleted,
});

export const TaskCompletionRow = z.object({
  id: Id,
  taskId: Id,
  date: LocalDateSchema,
  deleted: Deleted,
});

export const JournalRow = z.object({
  id: Id,
  date: LocalDateSchema,
  mood: z.number().int().min(1).max(5).nullable().default(null),
  wins: Text(5000),
  improve: Text(5000),
  note: Text(5000),
  deleted: Deleted,
});

export const MedicationRow = z.object({
  id: Id,
  name: z.string().trim().min(1).max(120),
  dose: Text(60),
  times: z.array(TimeOfDaySchema).min(1).max(12).transform((t) => [...new Set(t)].sort()),
  /** ISO weekdays; empty = every day */
  days: z.array(z.number().int().min(1).max(7)).max(7).default([]),
  startDate: LocalDateSchema,
  endDate: LocalDateSchema.nullable().default(null),
  notes: Text(500),
  color: z.string().regex(/^#[0-9A-Fa-f]{6}$/).default('#46BEBC'),
  archived: z.boolean().default(false),
  deleted: Deleted,
});

/** One scheduled dose, unique per medication + day + time. */
export const MedicationLogRow = z.object({
  id: Id,
  medicationId: Id,
  date: LocalDateSchema,
  time: TimeOfDaySchema,
  status: z.enum(['taken', 'skipped']),
  takenAt: z.coerce.date().nullable().default(null),
  deleted: Deleted,
});

const rows = <T extends z.ZodTypeAny>(row: T) => z.array(row).max(MAX_ROWS).default([]);

export const SyncBody = z.object({
  /** opaque cursor from the previous response; null = first sync (everything comes down) */
  cursor: z.string().max(64).nullable().default(null),
  push: z
    .object({
      relapseReasons: rows(RelapseReasonRow),
      habits: rows(HabitRow),
      habitLogs: rows(HabitLogRow),
      relapses: rows(RelapseRow),
      tasks: rows(TaskRow),
      taskCompletions: rows(TaskCompletionRow),
      journal: rows(JournalRow),
      medications: rows(MedicationRow),
      medicationLogs: rows(MedicationLogRow),
    })
    .default({}),
});

export type SyncInput = z.infer<typeof SyncBody>;
export type SyncPush = SyncInput['push'];
export const SYNC_TABLES = ['relapseReasons', 'habits', 'habitLogs', 'relapses', 'tasks', 'taskCompletions', 'journal', 'medications', 'medicationLogs'] as const;
export type SyncTable = (typeof SYNC_TABLES)[number];
