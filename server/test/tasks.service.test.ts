import { LIMITED_GRANTS } from './fakes';
import type { Task, TaskCompletion } from '@prisma/client';
import { describe, expect, it, vi } from 'vitest';
import { dbDateToLocal } from '../src/core/dates';
import type { EntitlementsService } from '../src/entitlements/entitlements.service';
import { PLAN_MATRIX, type Entitlements } from '../src/entitlements/features';
import type { GoalsService } from '../src/modules/goals/goals.service';
import { occursOn } from '../src/modules/tasks/tasks.domain';
import type { TasksRepository } from '../src/modules/tasks/tasks.repository';
import { createTasksService } from '../src/modules/tasks/tasks.service';
import type { UsersRepository } from '../src/modules/users/users.repository';

const USER = '0193c3a0-0000-7000-8000-000000000001';
const GOAL = '0193c3a0-0000-7000-8000-0000000000aa';
const NOW = new Date('2026-11-26T09:00:00Z'); // 12:00 in Baghdad, Thursday

/** In-memory TasksRepository; mirrors the SQL filters closely enough to test the service. */
function fakeRepo() {
  const tasks: Task[] = [];
  const completions: TaskCompletion[] = [];
  const doneOn = (t: Task, date?: Date) =>
    completions.filter((c) => c.taskId === t.id && (!date || +c.date === +date)).map((c) => ({ date: c.date }));
  const live = (t: Task) => t.userId === USER && !t.deletedAt;

  const repo = {
    oneOffsForDay: async (_u: string, date: Date, overdue: boolean) =>
      tasks
        .filter((t) => live(t) && t.recurrence === 'none' && t.dueDate)
        .filter((t) => +t.dueDate! === +date || (overdue && t.dueDate! < date && doneOn(t).length === 0))
        .map((t) => ({ ...t, completions: doneOn(t).slice(0, 1) })),
    recurringForDay: async (_u: string, date: Date) =>
      tasks
        .filter((t) => live(t) && t.recurrence !== 'none' && t.dueDate! <= date && (!t.endDate || t.endDate >= date))
        .map((t) => ({ ...t, completions: doneOn(t, date) })),
    find: async (_u: string, id: string) => tasks.find((t) => t.id === id && live(t)) ?? null,
    create: async (data: Task) => {
      const t = { ...data, createdAt: NOW, updatedAt: NOW, deletedAt: null } as Task;
      tasks.push(t);
      return t;
    },
    hasAnyCompletion: async (taskId: string) => completions.some((c) => c.taskId === taskId),
    complete: async (data: Omit<TaskCompletion, 'completedAt'>) => {
      if (!completions.some((c) => c.taskId === data.taskId && +c.date === +data.date)) {
        completions.push({ ...data, completedAt: NOW });
      }
    },
    uncomplete: async (taskId: string, date: Date | null) => {
      for (let i = completions.length - 1; i >= 0; i--) {
        if (completions[i]!.taskId === taskId && (!date || +completions[i]!.date === +date)) completions.splice(i, 1);
      }
    },
  };
  return { repo: repo as unknown as TasksRepository, tasks, completions };
}

function setup(plan: Entitlements = LIMITED_GRANTS) {
  const fake = fakeRepo();
  const goals = {
    assertOwned: vi.fn(async () => undefined),
    onLinkedTaskChanged: vi.fn(async () => ({ goal: { id: GOAL }, justCompleted: true })),
  } as unknown as GoalsService;
  const service = createTasksService({
    repo: fake.repo,
    users: { settings: async () => ({ timezone: 'Asia/Baghdad', reportingCurrency: 'USD' }) } as UsersRepository,
    entitlements: { forUser: async () => ({ planId: 'x', entitlements: plan }) } as unknown as EntitlementsService,
    goals,
    now: () => NOW,
  });
  return { service, goals, ...fake };
}

const base = { category: 'personal' as const, priority: 'medium' as const, recurrence: { type: 'none' as const } };

describe('tasks service', () => {
  it('gates recurring tasks behind the plan', async () => {
    const free = setup();
    await expect(
      free.service.create(USER, { ...base, title: 'Gym', dueDate: '2026-11-26', recurrence: { type: 'daily' } }),
    ).rejects.toMatchObject({ code: 'FEATURE_LOCKED' });

    const pro = setup(PLAN_MATRIX.pro.grants);
    await expect(
      pro.service.create(USER, { ...base, title: 'Gym', dueDate: '2026-11-26', recurrence: { type: 'daily' } }),
    ).resolves.toMatchObject({ recurrence: { type: 'daily' } });
  });

  it('requires a start date for recurring tasks and a sane end date', async () => {
    const { service } = setup(PLAN_MATRIX.pro.grants);
    await expect(service.create(USER, { ...base, title: 'x', recurrence: { type: 'daily' } })).rejects.toMatchObject({
      code: 'VALIDATION_FAILED',
    });
    await expect(
      service.create(USER, { ...base, title: 'x', recurrence: { type: 'daily' }, dueDate: '2026-11-26', endDate: '2026-11-01' }),
    ).rejects.toMatchObject({ code: 'VALIDATION_FAILED' });
  });

  it("builds today's list: overdue carried forward, recurring filtered, sorted by status and priority", async () => {
    const { service } = setup(PLAN_MATRIX.pro.grants);
    await service.create(USER, { ...base, title: 'Low today', priority: 'low', dueDate: '2026-11-26' });
    await service.create(USER, { ...base, title: 'High today', priority: 'high', dueDate: '2026-11-26' });
    await service.create(USER, { ...base, title: 'Overdue', dueDate: '2026-11-20' });
    await service.create(USER, { ...base, title: 'Weekend only', dueDate: '2026-11-01', recurrence: { type: 'weekdays', days: [6, 7] } });
    const daily = await service.create(USER, { ...base, title: 'Daily', dueDate: '2026-11-01', recurrence: { type: 'daily' } });
    await service.complete(USER, daily.id, '2026-11-26');

    const today = await service.day(USER, '2026-11-26');
    expect(today.tasks.map((t) => t.title)).toEqual(['High today', 'Overdue', 'Low today', 'Daily']);
    expect(today.tasks.find((t) => t.title === 'Overdue')?.overdue).toBe(true);
    expect(today.tasks.at(-1)?.done).toBe(true);

    // past days don't pull overdue tasks forward
    const past = await service.day(USER, '2026-11-25');
    expect(past.tasks.map((t) => t.title)).toEqual(['Daily']);
  });

  it('completes one-off tasks exactly once, on their due date', async () => {
    const { service, completions } = setup();
    const t = await service.create(USER, { ...base, title: 'Pay rent', dueDate: '2026-11-20' });
    await service.complete(USER, t.id, '2026-11-26');
    await service.complete(USER, t.id, '2026-11-26');
    expect(completions).toHaveLength(1);
    expect(dbDateToLocal(completions[0]!.date)).toBe('2026-11-20');

    await service.uncomplete(USER, t.id, '2026-11-26');
    expect(completions).toHaveLength(0);
  });

  it('refuses completions on days a recurring task does not occur, or in the future', async () => {
    const { service } = setup(PLAN_MATRIX.pro.grants);
    const t = await service.create(USER, { ...base, title: 'Weekend', dueDate: '2026-11-01', recurrence: { type: 'weekdays', days: [6, 7] } });
    expect(occursOn({ recurrence: t.recurrence, dueDate: t.dueDate, endDate: null }, '2026-11-26')).toBe(false);
    await expect(service.complete(USER, t.id, '2026-11-26')).rejects.toMatchObject({ code: 'VALIDATION_FAILED' });
    await expect(service.complete(USER, t.id, '2026-11-28')).rejects.toMatchObject({ code: 'VALIDATION_FAILED' });
  });

  it('reports linked goal changes so the app can celebrate', async () => {
    const { service, goals } = setup();
    const t = await service.create(USER, { ...base, title: 'Chapter 1', dueDate: '2026-11-26', goalId: GOAL });
    const result = await service.complete(USER, t.id, '2026-11-26');
    expect(goals.onLinkedTaskChanged).toHaveBeenCalledWith(USER, GOAL);
    expect(result.goalCompleted).toBe(true);
  });
});
