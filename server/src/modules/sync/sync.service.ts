/**
 * Two-way sync for the daily core. One request = push the device's changes, then pull everything that
 * changed on the server since the device's cursor (including what other devices pushed).
 *
 * Rules:
 *  - Last write to reach the server wins (rows are full snapshots).
 *  - A row whose id belongs to another user is ignored, never overwritten.
 *  - Habit logs / task completions / journal entries are unique per day: two devices that log the same
 *    day with different ids are merged onto the existing row (the device re-keys by the natural key).
 *  - Hard deletes leave a tombstone so other devices learn about them.
 *  - The cursor overlaps the previous window by a few seconds; applying a row twice is harmless.
 */
import { Prisma } from '@prisma/client';
import { localToDbDate } from '../../core/dates';
import { db, type Db } from '../../core/db';
import { newId } from '../../core/ids';
import type { GoalsService } from '../goals/goals.service';
import {
  completionKey,
  completionToWire,
  doseKey,
  medicationLogToWire,
  medicationToWire,
  habitLogKey,
  habitLogToWire,
  habitToWire,
  journalToWire,
  reasonToWire,
  relapseToWire,
  taskToWire,
} from './sync.mappers';
import type { SyncInput, SyncPush } from './sync.schemas';

/** How far each pull reaches back before the cursor, covering writes still committing at cursor time. */
export const CURSOR_OVERLAP_MS = 5000;

type Tx = Prisma.TransactionClient;

export function encodeCursor(at: Date): string {
  return at.toISOString();
}

/** null (first sync) or an unreadable cursor → full download. */
export function decodeCursor(cursor: string | null): Date | null {
  if (!cursor) return null;
  const at = new Date(cursor);
  return Number.isNaN(at.getTime()) ? null : new Date(at.getTime() - CURSOR_OVERLAP_MS);
}

export function createSyncService(deps: { goals?: Pick<GoalsService, 'onLinkedTaskChanged'>; prisma?: Db; now?: () => Date }) {
  const { goals, prisma = db, now = () => new Date() } = deps;

  /** ids in `ids` that exist but belong to someone else — those rows are skipped */
  async function foreignIds(
    find: (ids: string[]) => Promise<{ id: string; userId: string | null }[]>,
    userId: string,
    ids: string[],
  ): Promise<Set<string>> {
    if (ids.length === 0) return new Set();
    return new Set((await find(ids)).filter((r) => r.userId !== userId).map((r) => r.id));
  }

  async function tombstone(tx: Tx, userId: string, entity: string, entityKey: string, at: Date) {
    await tx.syncTombstone.create({ data: { id: newId(), userId, entity, entityKey, deletedAt: at } });
  }

  /** Applies a push; returns goal ids whose linked tasks changed (milestone goals recompute). */
  async function applyPush(tx: Tx, userId: string, push: SyncPush, at: Date): Promise<Set<string>> {
    const touchedGoals = new Set<string>();

    // ── relapse reasons (user-defined) ──
    const foreignReasons = await foreignIds(
      (ids) => tx.relapseReason.findMany({ where: { id: { in: ids } }, select: { id: true, userId: true } }),
      userId,
      push.relapseReasons.map((r) => r.id),
    );
    for (const r of push.relapseReasons) {
      if (foreignReasons.has(r.id)) continue;
      const data = { name: r.name, icon: r.icon, sortOrder: r.sortOrder, deletedAt: r.deleted ? at : null };
      await tx.relapseReason.upsert({ where: { id: r.id }, create: { id: r.id, userId, ...data }, update: data });
    }

    // ── habits ──
    const foreignHabits = await foreignIds(
      (ids) => tx.habit.findMany({ where: { id: { in: ids } }, select: { id: true, userId: true } }),
      userId,
      push.habits.map((h) => h.id),
    );
    for (const h of push.habits) {
      if (foreignHabits.has(h.id)) continue;
      const data = {
        kind: h.kind,
        name: h.name,
        icon: h.icon,
        color: h.color,
        scheduleType: h.schedule.type,
        scheduleDays: h.schedule.type === 'weekdays' ? h.schedule.days : Prisma.DbNull,
        timesPerWeek: h.schedule.type === 'weekly' ? h.schedule.timesPerWeek : null,
        startedAt: h.startedAt,
        costPerDayMinor: h.costPerDay ? BigInt(h.costPerDay.amountMinor) : null,
        costCurrency: h.costPerDay?.currency ?? null,
        minutesPerDay: h.minutesPerDay,
        why: h.why,
        reminderTimes: h.reminderTimes,
        sortOrder: h.sortOrder,
        // keep the original archive / delete moment when the flag didn't change
        archivedAt: h.archived ? at : null,
        deletedAt: h.deleted ? at : null,
        updatedAt: at,
      };
      const existing = await tx.habit.findUnique({ where: { id: h.id }, select: { archivedAt: true, deletedAt: true } });
      if (existing) {
        if (h.archived && existing.archivedAt) data.archivedAt = existing.archivedAt;
        if (h.deleted && existing.deletedAt) data.deletedAt = existing.deletedAt;
        await tx.habit.update({ where: { id: h.id }, data });
      } else {
        await tx.habit.create({ data: { id: h.id, userId, ...data } });
      }
    }

    // logs and relapses may only point at the user's own habits
    const habitIds = [...new Set([...push.habitLogs.map((l) => l.habitId), ...push.relapses.map((r) => r.habitId)])];
    const ownHabits = new Set(
      habitIds.length
        ? (await tx.habit.findMany({ where: { id: { in: habitIds }, userId }, select: { id: true } })).map((h) => h.id)
        : [],
    );

    // ── habit logs (unique per habit + day) ──
    for (const l of push.habitLogs) {
      if (!ownHabits.has(l.habitId)) continue;
      const where = { habitId_date: { habitId: l.habitId, date: localToDbDate(l.date) } };
      if (l.deleted) {
        const { count } = await tx.habitLog.deleteMany({ where: where.habitId_date });
        if (count) await tombstone(tx, userId, 'habitLogs', habitLogKey(l.habitId, l.date), at);
        continue;
      }
      await tx.habitLog.upsert({
        where,
        create: { id: l.id, habitId: l.habitId, userId, date: localToDbDate(l.date), status: l.status, note: l.note, updatedAt: at },
        update: { status: l.status, note: l.note, updatedAt: at },
      });
    }

    // ── relapses ──
    const reasonIds = [...new Set(push.relapses.map((r) => r.reasonId).filter((x): x is string => !!x))];
    const ownReasons = new Set(
      reasonIds.length
        ? (
            await tx.relapseReason.findMany({ where: { id: { in: reasonIds }, userId }, select: { id: true } })
          ).map((r) => r.id)
        : [],
    );
    const presetKeys = [...new Set(push.relapses.map((r) => r.reasonKey).filter((x): x is string => !!x))];
    const presetIds = new Map(
      presetKeys.length
        ? (
            await tx.relapseReason.findMany({
              where: { key: { in: presetKeys }, userId: null },
              select: { id: true, key: true },
            })
          ).map((r) => [r.key!, r.id])
        : [],
    );
    const reasonFor = (r: { reasonId: string | null; reasonKey: string | null }) =>
      (r.reasonId && ownReasons.has(r.reasonId) ? r.reasonId : null) ??
      (r.reasonKey ? (presetIds.get(r.reasonKey) ?? null) : null);
    const foreignRelapses = await foreignIds(
      (ids) => tx.relapse.findMany({ where: { id: { in: ids } }, select: { id: true, userId: true } }),
      userId,
      push.relapses.map((r) => r.id),
    );
    for (const r of push.relapses) {
      if (foreignRelapses.has(r.id) || !ownHabits.has(r.habitId)) continue;
      const data = {
        habitId: r.habitId,
        occurredAt: r.occurredAt,
        reasonId: reasonFor(r),
        trigger: r.trigger,
        mood: r.mood,
        note: r.note,
        deletedAt: r.deleted ? at : null,
        updatedAt: at,
      };
      await tx.relapse.upsert({ where: { id: r.id }, create: { id: r.id, userId, ...data }, update: data });
    }

    // ── tasks ──
    const goalIds = [...new Set(push.tasks.map((t) => t.goalId).filter((x): x is string => !!x))];
    const ownGoals = new Set(
      goalIds.length
        ? (await tx.goal.findMany({ where: { id: { in: goalIds }, userId }, select: { id: true } })).map((g) => g.id)
        : [],
    );
    const existingTasks = new Map(
      push.tasks.length
        ? (
            await tx.task.findMany({
              where: { id: { in: push.tasks.map((t) => t.id) } },
              select: { id: true, userId: true, goalId: true },
            })
          ).map((t) => [t.id, t])
        : [],
    );
    for (const t of push.tasks) {
      const existing = existingTasks.get(t.id);
      if (existing && existing.userId !== userId) continue;
      const goalId = t.goalId && ownGoals.has(t.goalId) ? t.goalId : null;
      if (existing?.goalId) touchedGoals.add(existing.goalId);
      if (goalId) touchedGoals.add(goalId);
      const recurring = t.recurrence.type !== 'none';
      const data = {
        title: t.title,
        notes: t.notes,
        category: t.category,
        priority: t.priority,
        dueDate: t.dueDate ? localToDbDate(t.dueDate) : null,
        dueTime: t.dueTime,
        recurrence: t.recurrence.type,
        recurrenceDays: t.recurrence.type === 'weekdays' ? [...new Set(t.recurrence.days)].sort() : Prisma.DbNull,
        endDate: recurring && t.endDate ? localToDbDate(t.endDate) : null,
        goalId,
        reminderMinutes: t.reminderMinutes,
        sortOrder: t.sortOrder,
        deletedAt: t.deleted ? at : null,
        updatedAt: at,
      };
      await tx.task.upsert({ where: { id: t.id }, create: { id: t.id, userId, ...data }, update: data });
    }

    // ── task completions (unique per task + day) ──
    const completionTaskIds = [...new Set(push.taskCompletions.map((c) => c.taskId))];
    const ownTasks = new Map(
      completionTaskIds.length
        ? (
            await tx.task.findMany({ where: { id: { in: completionTaskIds }, userId }, select: { id: true, goalId: true } })
          ).map((t) => [t.id, t.goalId])
        : [],
    );
    for (const c of push.taskCompletions) {
      if (!ownTasks.has(c.taskId)) continue;
      const goalId = ownTasks.get(c.taskId);
      if (goalId) touchedGoals.add(goalId);
      const where = { taskId_date: { taskId: c.taskId, date: localToDbDate(c.date) } };
      if (c.deleted) {
        const { count } = await tx.taskCompletion.deleteMany({ where: where.taskId_date });
        if (count) await tombstone(tx, userId, 'taskCompletions', completionKey(c.taskId, c.date), at);
        continue;
      }
      // completedAt is server time: it doubles as the "changed since" marker for other devices
      await tx.taskCompletion.upsert({
        where,
        create: { id: c.id, taskId: c.taskId, userId, date: localToDbDate(c.date), completedAt: at },
        update: { completedAt: at },
      });
    }

    // ── journal (unique per day) ──
    for (const j of push.journal) {
      const where = { userId_date: { userId, date: localToDbDate(j.date) } };
      if (j.deleted) {
        const { count } = await tx.journalEntry.deleteMany({ where: where.userId_date });
        if (count) await tombstone(tx, userId, 'journal', j.date, at);
        continue;
      }
      const data = { mood: j.mood, wins: j.wins, improve: j.improve, note: j.note, updatedAt: at };
      await tx.journalEntry.upsert({
        where,
        create: { id: j.id, userId, date: localToDbDate(j.date), ...data },
        update: data,
      });
    }

    // ── medications ──
    const foreignMeds = await foreignIds(
      (ids) => tx.medication.findMany({ where: { id: { in: ids } }, select: { id: true, userId: true } }),
      userId,
      push.medications.map((m) => m.id),
    );
    for (const m of push.medications) {
      if (foreignMeds.has(m.id)) continue;
      const data = {
        name: m.name,
        dose: m.dose,
        times: m.times,
        days: [...new Set(m.days)].sort(),
        startDate: localToDbDate(m.startDate),
        endDate: m.endDate ? localToDbDate(m.endDate) : null,
        notes: m.notes,
        color: m.color,
        archived: m.archived,
        deletedAt: m.deleted ? at : null,
        updatedAt: at,
      };
      await tx.medication.upsert({ where: { id: m.id }, create: { id: m.id, userId, ...data }, update: data });
    }

    // ── doses taken / skipped (unique per medication + day + time) ──
    const medIds = [...new Set(push.medicationLogs.map((l) => l.medicationId))];
    const ownMeds = new Set(
      medIds.length
        ? (await tx.medication.findMany({ where: { id: { in: medIds }, userId }, select: { id: true } })).map((m) => m.id)
        : [],
    );
    for (const l of push.medicationLogs) {
      if (!ownMeds.has(l.medicationId)) continue;
      const key = { medicationId: l.medicationId, date: localToDbDate(l.date), time: l.time };
      if (l.deleted) {
        const { count } = await tx.medicationLog.deleteMany({ where: key });
        if (count) await tombstone(tx, userId, 'medicationLogs', doseKey(l.medicationId, l.date, l.time), at);
        continue;
      }
      await tx.medicationLog.upsert({
        where: { medicationId_date_time: key },
        create: { id: l.id, userId, ...key, status: l.status, takenAt: l.takenAt, updatedAt: at },
        update: { status: l.status, takenAt: l.takenAt, updatedAt: at },
      });
    }

    return touchedGoals;
  }

  async function pull(userId: string, since: Date | null) {
    const changed = since ? { gte: since } : undefined;
    // first sync: only live rows; later syncs: deletions too, so devices can drop them
    const live = since ? {} : { deletedAt: null };

    const [habits, habitLogs, relapses, ownReasons, tasks, taskCompletions, journal, tombstones, medications, medicationLogs] =
      await Promise.all([
        prisma.habit.findMany({ where: { userId, updatedAt: changed, ...live } }),
        prisma.habitLog.findMany({ where: { userId, updatedAt: changed } }),
        prisma.relapse.findMany({
          where: { userId, updatedAt: changed, ...live },
          include: { reason: { select: { key: true, userId: true } } },
        }),
        // reasons have no updated_at: the app only adds and deletes them, never renames
        prisma.relapseReason.findMany({
          where: since ? { userId, OR: [{ createdAt: changed }, { deletedAt: changed }] } : { userId, deletedAt: null },
        }),
        prisma.task.findMany({ where: { userId, updatedAt: changed, ...live } }),
        prisma.taskCompletion.findMany({ where: { userId, completedAt: changed } }),
        prisma.journalEntry.findMany({ where: { userId, updatedAt: changed } }),
        since ? prisma.syncTombstone.findMany({ where: { userId, deletedAt: changed } }) : Promise.resolve([]),
        prisma.medication.findMany({ where: { userId, updatedAt: changed, ...live } }),
        prisma.medicationLog.findMany({ where: { userId, updatedAt: changed } }),
      ]);

    return {
      relapseReasons: ownReasons.map(reasonToWire),
      habits: habits.map(habitToWire),
      habitLogs: habitLogs.map(habitLogToWire),
      relapses: relapses.map(relapseToWire),
      tasks: tasks.map(taskToWire),
      taskCompletions: taskCompletions.map(completionToWire),
      journal: journal.map(journalToWire),
      medications: medications.map(medicationToWire),
      medicationLogs: medicationLogs.map(medicationLogToWire),
      /** apply these before the rows above: a row can be deleted and re-created within one window */
      deletions: tombstones.map((t) => ({ table: t.entity, key: t.entityKey })),
    };
  }

  return {
    async sync(userId: string, input: SyncInput) {
      const startedAt = now();
      const touchedGoals = await prisma.$transaction((tx) => applyPush(tx, userId, input.push, startedAt), {
        timeout: 30_000,
      });
      if (goals) for (const goalId of touchedGoals) await goals.onLinkedTaskChanged(userId, goalId);

      return { cursor: encodeCursor(startedAt), changes: await pull(userId, decodeCursor(input.cursor)) };
    },
  };
}

export type SyncService = ReturnType<typeof createSyncService>;
