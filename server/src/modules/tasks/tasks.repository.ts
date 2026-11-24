import type { Prisma, Task } from '@prisma/client';
import { db, type Db } from '../../core/db';

export type TaskWithDone = Task & { completions: { date: Date }[] };

export function createTasksRepository(prisma: Db = db) {
  const live = (userId: string) => ({ userId, deletedAt: null });

  return {
    /**
     * One-off tasks for a day. On "today" this also pulls overdue, unfinished tasks forward.
     * The overdue check is a NOT EXISTS on the indexed completions table, done in SQL.
     */
    oneOffsForDay: (userId: string, date: Date, includeOverdue: boolean): Promise<TaskWithDone[]> =>
      prisma.task.findMany({
        where: {
          ...live(userId),
          recurrence: 'none',
          OR: [{ dueDate: date }, ...(includeOverdue ? [{ dueDate: { lt: date }, completions: { none: {} } }] : [])],
        },
        include: { completions: { select: { date: true }, take: 1 } },
      }),

    /** Recurring tasks that could occur on `date`; the exact rule is applied in code. */
    recurringForDay: (userId: string, date: Date): Promise<TaskWithDone[]> =>
      prisma.task.findMany({
        where: {
          ...live(userId),
          recurrence: { not: 'none' },
          dueDate: { lte: date },
          OR: [{ endDate: null }, { endDate: { gte: date } }],
        },
        include: { completions: { where: { date }, select: { date: true } } },
      }),

    inbox: (userId: string): Promise<Task[]> =>
      prisma.task.findMany({
        where: { ...live(userId), recurrence: 'none', dueDate: null, completions: { none: {} } },
        orderBy: [{ sortOrder: 'asc' }, { createdAt: 'desc' }],
      }),

    /** Tasks that may occur in [from, to] — for the summary. */
    forRange: (userId: string, from: Date, to: Date) =>
      prisma.task.findMany({
        where: {
          ...live(userId),
          OR: [
            { recurrence: 'none', dueDate: { gte: from, lte: to } },
            { recurrence: { not: 'none' }, dueDate: { lte: to }, OR: [{ endDate: null }, { endDate: { gte: from } }] },
          ],
        },
        select: { id: true, category: true, recurrence: true, recurrenceDays: true, dueDate: true, endDate: true },
      }),

    completionsInRange: (userId: string, from: Date, to: Date) =>
      prisma.taskCompletion.findMany({
        where: { userId, date: { gte: from, lte: to } },
        select: { taskId: true, date: true },
      }),

    find: (userId: string, id: string): Promise<Task | null> => prisma.task.findFirst({ where: { ...live(userId), id } }),

    create: (data: Prisma.TaskUncheckedCreateInput): Promise<Task> => prisma.task.create({ data }),

    update: (id: string, data: Prisma.TaskUncheckedUpdateInput): Promise<Task> => prisma.task.update({ where: { id }, data }),

    softDelete: async (id: string): Promise<void> => {
      await prisma.task.update({ where: { id }, data: { deletedAt: new Date() } });
    },

    hasAnyCompletion: async (taskId: string): Promise<boolean> =>
      (await prisma.taskCompletion.count({ where: { taskId } })) > 0,

    /** Idempotent: the unique (task_id, date) index absorbs double taps. */
    complete: async (data: { id: string; taskId: string; userId: string; date: Date }): Promise<void> => {
      await prisma.taskCompletion.createMany({ data: [data], skipDuplicates: true });
    },

    uncomplete: async (taskId: string, date: Date | null): Promise<void> => {
      await prisma.taskCompletion.deleteMany({ where: { taskId, ...(date ? { date } : {}) } });
    },
  };
}

export type TasksRepository = ReturnType<typeof createTasksRepository>;
