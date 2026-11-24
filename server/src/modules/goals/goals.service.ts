import type { Goal, GoalEntry, GoalStatus } from '@prisma/client';
import { daysBetween, dbDateToLocal, localDateOf, localToDbDate } from '../../core/dates';
import { AppError } from '../../core/errors';
import { newId } from '../../core/ids';
import type { EntitlementsService } from '../../entitlements/entitlements.service';
import { assertWithinLimit } from '../../entitlements/resolve';
import type { UsersRepository } from '../users/users.repository';
import { goalProgress, type GoalProgress, type ProgressInput } from './goals.domain';
import type { GoalsRepository } from './goals.repository';
import type { CreateEntryInput, CreateGoalInput, UpdateGoalInput } from './goals.schemas';

const num = (d: { toNumber(): number } | null) => (d === null ? null : d.toNumber());

function toGoalDto(g: Goal, progress: GoalProgress, today: string) {
  const deadline = g.deadline ? dbDateToLocal(g.deadline) : null;
  return {
    id: g.id,
    title: g.title,
    description: g.description,
    category: g.category,
    type: g.type,
    startValue: num(g.startValue),
    targetValue: num(g.targetValue),
    unit: g.unit,
    deadline,
    daysLeft: deadline ? daysBetween(today, deadline) : null,
    icon: g.icon,
    color: g.color,
    status: g.status,
    completedAt: g.completedAt?.toISOString() ?? null,
    createdAt: g.createdAt.toISOString(),
    progress,
  };
}

export type GoalDto = ReturnType<typeof toGoalDto>;

const toEntryDto = (e: GoalEntry) => ({
  id: e.id,
  date: dbDateToLocal(e.date),
  value: e.value.toNumber(),
  note: e.note,
  createdAt: e.createdAt.toISOString(),
});

export function createGoalsService(deps: {
  repo: GoalsRepository;
  users: UsersRepository;
  entitlements: EntitlementsService;
  now?: () => Date;
}) {
  const { repo, users, entitlements, now = () => new Date() } = deps;

  async function today(userId: string) {
    return localDateOf(now(), (await users.settings(userId)).timezone);
  }

  async function requireGoal(userId: string, id: string): Promise<Goal> {
    const goal = await repo.find(userId, id);
    if (!goal) throw AppError.notFound('goal');
    return goal;
  }

  const progressOf = (g: Goal, input: ProgressInput) =>
    goalProgress({ type: g.type, startValue: num(g.startValue), targetValue: num(g.targetValue) }, input);

  /**
   * Recomputes progress and moves the goal between active ⇄ completed when the target is crossed.
   * Archived goals are left alone. `justCompleted` drives the celebration in the app.
   */
  async function refresh(userId: string, goal: Goal) {
    const input = (await repo.progressInputs([goal])).get(goal.id)!;
    const progress = progressOf(goal, input);
    let current = goal;
    let justCompleted = false;
    if (progress.reached && goal.status === 'active') {
      current = await repo.update(goal.id, { status: 'completed', completedAt: now() });
      justCompleted = true;
    } else if (!progress.reached && goal.status === 'completed') {
      current = await repo.update(goal.id, { status: 'active', completedAt: null });
    }
    return { goal: toGoalDto(current, progress, await today(userId)), justCompleted };
  }

  return {
    async list(userId: string, status: GoalStatus) {
      const [goals, day] = await Promise.all([repo.list(userId, status), today(userId)]);
      const inputs = await repo.progressInputs(goals);
      return goals.map((g) => toGoalDto(g, progressOf(g, inputs.get(g.id)!), day));
    },

    async get(userId: string, id: string) {
      const goal = await requireGoal(userId, id);
      const [inputs, entries, tasks, day] = await Promise.all([
        repo.progressInputs([goal]),
        repo.entries(id, 100),
        repo.linkedTasks(id),
        today(userId),
      ]);
      return {
        ...toGoalDto(goal, progressOf(goal, inputs.get(id)!), day),
        entries: entries.map(toEntryDto),
        tasks: tasks.map((t) => ({
          id: t.id,
          title: t.title,
          dueDate: t.dueDate ? dbDateToLocal(t.dueDate) : null,
          recurring: t.recurrence !== 'none',
          done: t.recurrence === 'none' && t._count.completions > 0,
        })),
      };
    },

    async create(userId: string, input: CreateGoalInput) {
      const { entitlements: ent } = await entitlements.forUser(userId);
      assertWithinLimit(ent, 'goals.max', await repo.countActive(userId));
      const goal = await repo.create({
        id: input.id ?? newId(),
        userId,
        title: input.title,
        description: input.description ?? null,
        category: input.category,
        type: input.type,
        startValue: input.type === 'milestones' ? null : (input.startValue ?? 0),
        targetValue: input.type === 'milestones' ? null : input.targetValue,
        unit: input.unit ?? null,
        deadline: input.deadline ? localToDbDate(input.deadline) : null,
        icon: input.icon,
        color: input.color,
      });
      return (await refresh(userId, goal)).goal;
    },

    async update(userId: string, id: string, input: UpdateGoalInput) {
      const goal = await requireGoal(userId, id);
      if (input.status === 'active' && goal.status !== 'active') {
        const { entitlements: ent } = await entitlements.forUser(userId);
        assertWithinLimit(ent, 'goals.max', await repo.countActive(userId));
      }
      const { deadline, status, ...rest } = input;
      const updated = await repo.update(id, {
        ...rest,
        ...(deadline !== undefined && { deadline: deadline ? localToDbDate(deadline) : null }),
        ...(status !== undefined && { status, completedAt: status === 'completed' ? (goal.completedAt ?? now()) : null }),
      });
      // a manual status change wins; otherwise the target change may complete / reopen the goal
      if (status !== undefined) {
        const inputs = await repo.progressInputs([updated]);
        return toGoalDto(updated, progressOf(updated, inputs.get(id)!), await today(userId));
      }
      return (await refresh(userId, updated)).goal;
    },

    async remove(userId: string, id: string) {
      await requireGoal(userId, id);
      await repo.softDelete(id);
    },

    async addEntry(userId: string, id: string, input: CreateEntryInput) {
      const goal = await requireGoal(userId, id);
      if (goal.type === 'milestones') {
        throw AppError.badRequest([{ path: 'id', message: 'Milestone goals progress through linked tasks' }]);
      }
      const date = input.date ?? (await today(userId));
      await repo.createEntry({
        id: input.id ?? newId(),
        goalId: id,
        userId,
        date: localToDbDate(date),
        value: input.value,
        note: input.note ?? null,
      });
      return refresh(userId, goal);
    },

    async removeEntry(userId: string, id: string, entryId: string) {
      const goal = await requireGoal(userId, id);
      if (!(await repo.findEntry(id, entryId))) throw AppError.notFound('entry');
      await repo.deleteEntry(entryId);
      return refresh(userId, goal);
    },

    /** Called by the tasks module after a linked task is completed / un-completed. */
    async onLinkedTaskChanged(userId: string, goalId: string) {
      const goal = await repo.find(userId, goalId);
      return goal ? refresh(userId, goal) : null;
    },

    async assertOwned(userId: string, goalId: string) {
      await requireGoal(userId, goalId);
    },
  };
}

export type GoalsService = ReturnType<typeof createGoalsService>;
