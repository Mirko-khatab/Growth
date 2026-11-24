import type { Goal, GoalStatus, Prisma } from '@prisma/client';
import { db, type Db } from '../../core/db';
import type { ProgressInput } from './goals.domain';

export function createGoalsRepository(prisma: Db = db) {
  const live = (userId: string) => ({ userId, deletedAt: null });

  return {
    list: (userId: string, status: GoalStatus): Promise<Goal[]> =>
      prisma.goal.findMany({ where: { ...live(userId), status }, orderBy: [{ deadline: 'asc' }, { createdAt: 'asc' }] }),

    find: (userId: string, id: string): Promise<Goal | null> => prisma.goal.findFirst({ where: { ...live(userId), id } }),

    countActive: (userId: string): Promise<number> => prisma.goal.count({ where: { ...live(userId), status: 'active' } }),

    create: (data: Prisma.GoalUncheckedCreateInput): Promise<Goal> => prisma.goal.create({ data }),

    update: (id: string, data: Prisma.GoalUncheckedUpdateInput): Promise<Goal> => prisma.goal.update({ where: { id }, data }),

    softDelete: async (id: string): Promise<void> => {
      await prisma.goal.update({ where: { id }, data: { deletedAt: new Date() } });
    },

    entries: (goalId: string, limit: number) =>
      prisma.goalEntry.findMany({ where: { goalId }, orderBy: [{ date: 'desc' }, { createdAt: 'desc' }], take: limit }),

    createEntry: (data: Prisma.GoalEntryUncheckedCreateInput) => prisma.goalEntry.create({ data }),

    findEntry: (goalId: string, id: string) => prisma.goalEntry.findFirst({ where: { id, goalId } }),

    deleteEntry: async (id: string): Promise<void> => {
      await prisma.goalEntry.delete({ where: { id } });
    },

    linkedTasks: (goalId: string) =>
      prisma.task.findMany({
        where: { goalId, deletedAt: null },
        orderBy: [{ dueDate: 'asc' }, { createdAt: 'asc' }],
        select: { id: true, title: true, dueDate: true, recurrence: true, _count: { select: { completions: true } } },
      }),

    /**
     * Everything needed to compute progress for many goals in at most four queries,
     * whatever the number of goals (no N+1).
     */
    async progressInputs(goals: readonly Goal[]): Promise<Map<string, ProgressInput>> {
      const ids = (type: Goal['type']) => goals.filter((g) => g.type === type).map((g) => g.id);
      const increments = ids('increment');
      const absolutes = ids('absolute');
      const milestones = ids('milestones');

      const [sums, latest, linkedTotal, linkedDone] = await Promise.all([
        increments.length
          ? prisma.goalEntry.groupBy({ by: ['goalId'], where: { goalId: { in: increments } }, _sum: { value: true } })
          : [],
        absolutes.length
          ? prisma.goalEntry.findMany({
              where: { goalId: { in: absolutes } },
              orderBy: [{ date: 'desc' }, { createdAt: 'desc' }],
              distinct: ['goalId'],
              select: { goalId: true, value: true },
            })
          : [],
        // milestones = one-off linked tasks; a recurring task never "finishes"
        milestones.length
          ? prisma.task.groupBy({
              by: ['goalId'],
              where: { goalId: { in: milestones }, deletedAt: null, recurrence: 'none' },
              _count: { _all: true },
            })
          : [],
        milestones.length
          ? prisma.task.groupBy({
              by: ['goalId'],
              where: { goalId: { in: milestones }, deletedAt: null, recurrence: 'none', completions: { some: {} } },
              _count: { _all: true },
            })
          : [],
      ]);

      const result = new Map<string, ProgressInput>(goals.map((g) => [g.id, { aggregate: null, linked: { total: 0, done: 0 } }]));
      for (const s of sums) result.get(s.goalId)!.aggregate = s._sum.value?.toNumber() ?? 0;
      for (const l of latest) result.get(l.goalId)!.aggregate = l.value.toNumber();
      for (const t of linkedTotal) if (t.goalId) result.get(t.goalId)!.linked.total = t._count._all;
      for (const t of linkedDone) if (t.goalId) result.get(t.goalId)!.linked.done = t._count._all;
      return result;
    },
  };
}

export type GoalsRepository = ReturnType<typeof createGoalsRepository>;
