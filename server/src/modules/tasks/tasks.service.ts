import { Prisma, type Task } from '@prisma/client';
import { dbDateToLocal, localDateOf, localToDbDate, type LocalDate } from '../../core/dates';
import { AppError } from '../../core/errors';
import { newId } from '../../core/ids';
import type { EntitlementsService } from '../../entitlements/entitlements.service';
import { assertFeature } from '../../entitlements/resolve';
import type { GoalsService } from '../goals/goals.service';
import type { UsersRepository } from '../users/users.repository';
import { completionKey, occursOn, summarize, type Recurrence, type TaskTiming } from './tasks.domain';
import type { TasksRepository, TaskWithDone } from './tasks.repository';
import type { CreateTaskInput, RecurrenceInput, UpdateTaskInput } from './tasks.schemas';

const PRIORITY_RANK = { high: 0, medium: 1, low: 2 } as const;

type TimingRow = Pick<Task, 'recurrence' | 'recurrenceDays' | 'dueDate' | 'endDate'>;

function timingOf(t: TimingRow): TaskTiming {
  const recurrence: Recurrence =
    t.recurrence === 'weekdays'
      ? { type: 'weekdays', days: (t.recurrenceDays as number[] | null) ?? [] }
      : { type: t.recurrence };
  return {
    recurrence,
    dueDate: t.dueDate ? dbDateToLocal(t.dueDate) : null,
    endDate: t.endDate ? dbDateToLocal(t.endDate) : null,
  };
}

function toTaskDto(t: Task, extra: { done?: boolean; overdue?: boolean } = {}) {
  const timing = timingOf(t);
  return {
    id: t.id,
    title: t.title,
    notes: t.notes,
    category: t.category,
    priority: t.priority,
    dueDate: timing.dueDate,
    dueTime: t.dueTime,
    recurrence: timing.recurrence,
    endDate: timing.endDate,
    goalId: t.goalId,
    sortOrder: t.sortOrder,
    createdAt: t.createdAt.toISOString(),
    ...extra,
  };
}

export type TaskDto = ReturnType<typeof toTaskDto>;

/** Not done first, then by priority, time of day, manual order. */
function compareForDay(a: TaskDto, b: TaskDto): number {
  return (
    Number(a.done) - Number(b.done) ||
    PRIORITY_RANK[a.priority] - PRIORITY_RANK[b.priority] ||
    (a.dueTime ?? '99:99').localeCompare(b.dueTime ?? '99:99') ||
    a.sortOrder - b.sortOrder
  );
}

export function createTasksService(deps: {
  repo: TasksRepository;
  users: UsersRepository;
  entitlements: EntitlementsService;
  goals: GoalsService;
  now?: () => Date;
}) {
  const { repo, users, entitlements, goals, now = () => new Date() } = deps;

  async function today(userId: string): Promise<LocalDate> {
    return localDateOf(now(), (await users.settings(userId)).timezone);
  }

  async function requireTask(userId: string, id: string): Promise<Task> {
    const task = await repo.find(userId, id);
    if (!task) throw AppError.notFound('task');
    return task;
  }

  function recurrenceColumns(r: RecurrenceInput) {
    return { recurrence: r.type, recurrenceDays: r.type === 'weekdays' ? r.days : Prisma.DbNull };
  }

  /** Cross-field rules, checked on the final state of the task (create or merged update). */
  async function validateTiming(userId: string, timing: TaskTiming, goalId: string | null | undefined) {
    if (timing.recurrence.type !== 'none') {
      assertFeature((await entitlements.forUser(userId)).entitlements, 'tasks.recurring');
      if (!timing.dueDate) throw AppError.badRequest([{ path: 'dueDate', message: 'Recurring tasks need a start date' }]);
    }
    if (timing.endDate && timing.dueDate && timing.endDate < timing.dueDate) {
      throw AppError.badRequest([{ path: 'endDate', message: 'End date is before the start date' }]);
    }
    if (goalId) await goals.assertOwned(userId, goalId);
  }

  /** After a completion changes, linked milestone goals may complete or reopen. */
  async function goalUpdate(userId: string, task: Task) {
    if (!task.goalId) return { goal: null, goalCompleted: false };
    const result = await goals.onLinkedTaskChanged(userId, task.goalId);
    return { goal: result?.goal ?? null, goalCompleted: result?.justCompleted ?? false };
  }

  return {
    /** Everything due on a day, each marked done / overdue. Constant number of queries. */
    async day(userId: string, date: LocalDate) {
      const isToday = date === (await today(userId));
      const dbDate = localToDbDate(date);
      const [oneOffs, recurring] = await Promise.all([
        repo.oneOffsForDay(userId, dbDate, isToday),
        repo.recurringForDay(userId, dbDate),
      ]);

      const dto = (t: TaskWithDone) => {
        const due = t.dueDate ? dbDateToLocal(t.dueDate) : null;
        return toTaskDto(t, { done: t.completions.length > 0, overdue: due !== null && due < date });
      };
      const tasks = [...oneOffs.map(dto), ...recurring.filter((t) => occursOn(timingOf(t), date)).map(dto)];
      return { date, tasks: tasks.sort(compareForDay) };
    },

    async inbox(userId: string) {
      return (await repo.inbox(userId)).map((t) => toTaskDto(t, { done: false }));
    },

    /** Per-day due/done counts for a week or month view (range capped by the schema). */
    async summary(userId: string, from: LocalDate, to: LocalDate) {
      const [rows, completions] = await Promise.all([
        repo.forRange(userId, localToDbDate(from), localToDbDate(to)),
        repo.completionsInRange(userId, localToDbDate(from), localToDbDate(to)),
      ]);
      const done = new Set(completions.map((c) => completionKey(c.taskId, dbDateToLocal(c.date))));
      return summarize(
        rows.map((r) => ({ id: r.id, category: r.category, ...timingOf(r) })),
        done,
        from,
        to,
      );
    },

    async get(userId: string, id: string) {
      const task = await requireTask(userId, id);
      return toTaskDto(task);
    },

    async create(userId: string, input: CreateTaskInput) {
      const timing: TaskTiming = {
        recurrence: input.recurrence,
        dueDate: input.dueDate ?? null,
        endDate: input.recurrence.type === 'none' ? null : (input.endDate ?? null),
      };
      await validateTiming(userId, timing, input.goalId);
      const task = await repo.create({
        id: input.id ?? newId(),
        userId,
        title: input.title,
        notes: input.notes ?? null,
        category: input.category,
        priority: input.priority,
        dueDate: timing.dueDate ? localToDbDate(timing.dueDate) : null,
        dueTime: input.dueTime ?? null,
        ...recurrenceColumns(input.recurrence),
        endDate: timing.endDate ? localToDbDate(timing.endDate) : null,
        goalId: input.goalId ?? null,
        sortOrder: input.sortOrder ?? 0,
      });
      return toTaskDto(task, { done: false });
    },

    async update(userId: string, id: string, input: UpdateTaskInput) {
      const task = await requireTask(userId, id);
      const current = timingOf(task);
      const timing: TaskTiming = {
        recurrence: input.recurrence ?? current.recurrence,
        dueDate: input.dueDate !== undefined ? input.dueDate : current.dueDate,
        endDate: input.endDate !== undefined ? input.endDate : current.endDate,
      };
      if (timing.recurrence.type === 'none') timing.endDate = null;
      await validateTiming(userId, timing, input.goalId);

      const { recurrence, dueDate, endDate, ...rest } = input;
      const updated = await repo.update(id, {
        ...rest,
        ...(recurrence && recurrenceColumns(recurrence)),
        ...(dueDate !== undefined && { dueDate: dueDate ? localToDbDate(dueDate) : null }),
        endDate: timing.endDate ? localToDbDate(timing.endDate) : null,
      });
      return toTaskDto(updated);
    },

    async remove(userId: string, id: string) {
      const task = await requireTask(userId, id);
      await repo.softDelete(id);
      await goalUpdate(userId, task);
    },

    /**
     * Marks an occurrence done. One-off tasks complete once (on their due date, or today for
     * inbox tasks); recurring tasks complete per occurrence and must actually occur that day.
     */
    async complete(userId: string, id: string, date: LocalDate) {
      const task = await requireTask(userId, id);
      const timing = timingOf(task);
      if (date > (await today(userId))) throw AppError.badRequest([{ path: 'date', message: 'Date is in the future' }]);

      if (timing.recurrence.type === 'none') {
        if (!(await repo.hasAnyCompletion(id))) {
          await repo.complete({ id: newId(), taskId: id, userId, date: localToDbDate(timing.dueDate ?? date) });
        }
      } else {
        if (!occursOn(timing, date)) throw AppError.badRequest([{ path: 'date', message: 'Task does not occur on this date' }]);
        await repo.complete({ id: newId(), taskId: id, userId, date: localToDbDate(date) });
      }
      return { task: toTaskDto(task, { done: true }), ...(await goalUpdate(userId, task)) };
    },

    async uncomplete(userId: string, id: string, date: LocalDate) {
      const task = await requireTask(userId, id);
      const oneOff = task.recurrence === 'none';
      await repo.uncomplete(id, oneOff ? null : localToDbDate(date));
      return { task: toTaskDto(task, { done: false }), ...(await goalUpdate(userId, task)) };
    },
  };
}

export type TasksService = ReturnType<typeof createTasksService>;
