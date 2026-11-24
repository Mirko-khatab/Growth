import type { Habit, HabitLog, HabitLogStatus, Prisma, Relapse, RelapseReason } from '@prisma/client';
import { db, type Db } from '../../core/db';

/** The only place the habits module touches Prisma. */
export function createHabitsRepository(prisma: Db = db) {
  const liveHabit = (userId: string) => ({ userId, deletedAt: null });

  return {
    // ── habits ──
    listHabits: (userId: string, archived: boolean): Promise<Habit[]> =>
      prisma.habit.findMany({
        where: { ...liveHabit(userId), archivedAt: archived ? { not: null } : null },
        orderBy: [{ sortOrder: 'asc' }, { createdAt: 'asc' }],
      }),

    findHabit: (userId: string, id: string): Promise<Habit | null> =>
      prisma.habit.findFirst({ where: { ...liveHabit(userId), id } }),

    countActiveHabits: (userId: string): Promise<number> =>
      prisma.habit.count({ where: { ...liveHabit(userId), archivedAt: null } }),

    createHabit: (data: Prisma.HabitUncheckedCreateInput): Promise<Habit> => prisma.habit.create({ data }),

    updateHabit: (id: string, data: Prisma.HabitUncheckedUpdateInput): Promise<Habit> =>
      prisma.habit.update({ where: { id }, data }),

    softDeleteHabit: async (id: string): Promise<void> => {
      await prisma.habit.update({ where: { id }, data: { deletedAt: new Date() } });
    },

    // ── logs (build habits) ──
    logsFor: (habitIds: string[]): Promise<Pick<HabitLog, 'habitId' | 'date' | 'status'>[]> =>
      habitIds.length
        ? prisma.habitLog.findMany({ where: { habitId: { in: habitIds } }, select: { habitId: true, date: true, status: true } })
        : Promise.resolve([]),

    upsertLog: async (data: {
      id: string;
      habitId: string;
      userId: string;
      date: Date;
      status: HabitLogStatus;
      note: string | null;
    }): Promise<void> => {
      await prisma.habitLog.upsert({
        where: { habitId_date: { habitId: data.habitId, date: data.date } },
        create: data,
        update: { status: data.status, note: data.note },
      });
    },

    deleteLog: async (habitId: string, date: Date): Promise<void> => {
      await prisma.habitLog.deleteMany({ where: { habitId, date } });
    },

    // ── relapses (quit habits) ──
    relapseTimesFor: (habitIds: string[]): Promise<Pick<Relapse, 'habitId' | 'occurredAt'>[]> =>
      habitIds.length
        ? prisma.relapse.findMany({
            where: { habitId: { in: habitIds }, deletedAt: null },
            select: { habitId: true, occurredAt: true },
          })
        : Promise.resolve([]),

    listRelapses: (habitId: string, limit: number, before?: Date) =>
      prisma.relapse.findMany({
        where: { habitId, deletedAt: null, ...(before ? { occurredAt: { lt: before } } : {}) },
        orderBy: { occurredAt: 'desc' },
        take: limit,
        include: { reason: true },
      }),

    createRelapse: (data: Prisma.RelapseUncheckedCreateInput) =>
      prisma.relapse.create({ data, include: { reason: true } }),

    findRelapse: (habitId: string, id: string): Promise<Relapse | null> =>
      prisma.relapse.findFirst({ where: { id, habitId, deletedAt: null } }),

    softDeleteRelapse: async (id: string): Promise<void> => {
      await prisma.relapse.update({ where: { id }, data: { deletedAt: new Date() } });
    },

    relapsesForReport: (userId: string, filter: { habitId?: string; from?: Date; to?: Date }) =>
      prisma.relapse.findMany({
        where: {
          userId,
          deletedAt: null,
          habit: { deletedAt: null },
          ...(filter.habitId ? { habitId: filter.habitId } : {}),
          occurredAt: { ...(filter.from ? { gte: filter.from } : {}), ...(filter.to ? { lt: filter.to } : {}) },
        },
        select: { occurredAt: true, reasonId: true, trigger: true, mood: true },
      }),

    // ── reasons ──
    listReasons: (userId: string): Promise<RelapseReason[]> =>
      prisma.relapseReason.findMany({
        where: { deletedAt: null, OR: [{ userId: null }, { userId }] },
        orderBy: [{ sortOrder: 'asc' }, { createdAt: 'asc' }],
      }),

    findReason: (userId: string, id: string): Promise<RelapseReason | null> =>
      prisma.relapseReason.findFirst({ where: { id, deletedAt: null, OR: [{ userId: null }, { userId }] } }),

    createReason: (data: Prisma.RelapseReasonUncheckedCreateInput): Promise<RelapseReason> =>
      prisma.relapseReason.create({ data }),

    softDeleteReason: async (id: string): Promise<void> => {
      await prisma.relapseReason.update({ where: { id }, data: { deletedAt: new Date() } });
    },
  };
}

export type HabitsRepository = ReturnType<typeof createHabitsRepository>;
