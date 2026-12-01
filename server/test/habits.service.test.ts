import { LIMITED_GRANTS } from './fakes';
import type { Habit, HabitLog, Relapse, RelapseReason } from '@prisma/client';
import { describe, expect, it } from 'vitest';
import { dbDateToLocal } from '../src/core/dates';
import { PLAN_MATRIX, type Entitlements } from '../src/entitlements/features';
import type { EntitlementsService } from '../src/entitlements/entitlements.service';
import type { HabitsRepository } from '../src/modules/habits/habits.repository';
import { createHabitsService } from '../src/modules/habits/habits.service';
import type { UsersRepository } from '../src/modules/users/users.repository';

const USER = '0193c3a0-0000-7000-8000-000000000001';
// 2026-11-26 21:00 in Baghdad
const NOW = new Date('2026-11-26T18:00:00Z');

/** Minimal in-memory implementation of the repository methods the service uses. */
function fakeRepo() {
  const habits: Habit[] = [];
  const logs: HabitLog[] = [];
  const relapses: Relapse[] = [];
  const reasons: RelapseReason[] = [];

  const repo = {
    listHabits: async (userId: string, archived: boolean) =>
      habits.filter((h) => h.userId === userId && !h.deletedAt && (archived ? !!h.archivedAt : !h.archivedAt)),
    findHabit: async (userId: string, id: string) =>
      habits.find((h) => h.userId === userId && h.id === id && !h.deletedAt) ?? null,
    countActiveHabits: async (userId: string) =>
      habits.filter((h) => h.userId === userId && !h.deletedAt && !h.archivedAt).length,
    createHabit: async (data: Partial<Habit>) => {
      const h = {
        icon: 'spark',
        color: '#45C1BE',
        scheduleDays: null,
        timesPerWeek: null,
        costPerDayMinor: null,
        costCurrency: null,
        minutesPerDay: null,
        why: null,
        reminderTimes: null,
        sortOrder: 0,
        archivedAt: null,
        createdAt: NOW,
        updatedAt: NOW,
        deletedAt: null,
        ...data,
      } as Habit;
      habits.push(h);
      return h;
    },
    updateHabit: async (id: string, data: Partial<Habit>) => Object.assign(habits.find((h) => h.id === id)!, data),
    softDeleteHabit: async (id: string) => {
      habits.find((h) => h.id === id)!.deletedAt = NOW;
    },
    logsFor: async (ids: string[]) => logs.filter((l) => ids.includes(l.habitId)),
    upsertLog: async (data: Omit<HabitLog, 'createdAt' | 'updatedAt'>) => {
      const existing = logs.find((l) => l.habitId === data.habitId && +l.date === +data.date);
      if (existing) Object.assign(existing, { status: data.status, note: data.note });
      else logs.push({ ...data, createdAt: NOW, updatedAt: NOW });
    },
    deleteLog: async (habitId: string, date: Date) => {
      const i = logs.findIndex((l) => l.habitId === habitId && +l.date === +date);
      if (i >= 0) logs.splice(i, 1);
    },
    relapseTimesFor: async (ids: string[]) => relapses.filter((r) => ids.includes(r.habitId) && !r.deletedAt),
    createRelapse: async (data: Relapse) => {
      const r = { ...data, createdAt: NOW, updatedAt: NOW, deletedAt: null };
      relapses.push(r);
      return { ...r, reason: reasons.find((x) => x.id === r.reasonId) ?? null };
    },
    findRelapse: async (habitId: string, id: string) =>
      relapses.find((r) => r.habitId === habitId && r.id === id && !r.deletedAt) ?? null,
    softDeleteRelapse: async (id: string) => {
      relapses.find((r) => r.id === id)!.deletedAt = NOW;
    },
    findReason: async (_userId: string, id: string) => reasons.find((r) => r.id === id) ?? null,
  };
  return { repo: repo as unknown as HabitsRepository, habits, logs, relapses, reasons };
}

function setup(plan: Entitlements = LIMITED_GRANTS) {
  const fake = fakeRepo();
  const users = { settings: async () => ({ timezone: 'Asia/Baghdad', reportingCurrency: 'USD' }) } as UsersRepository;
  const entitlements = { forUser: async () => ({ planId: 'x', entitlements: plan }) } as unknown as EntitlementsService;
  const service = createHabitsService({ repo: fake.repo, users, entitlements, now: () => NOW });
  return { service, ...fake };
}

describe('habits service', () => {
  it('enforces the free plan habit limit', async () => {
    const { service } = setup();
    for (let i = 0; i < 3; i++) {
      await service.create(USER, { kind: 'build', name: `H${i}`, icon: 'spark', color: '#45C1BE', schedule: { type: 'daily' }, reminderTimes: [] });
    }
    await expect(
      service.create(USER, { kind: 'build', name: 'H4', icon: 'spark', color: '#45C1BE', schedule: { type: 'daily' }, reminderTimes: [] }),
    ).rejects.toMatchObject({ code: 'LIMIT_REACHED' });
  });

  it('allows unlimited habits on pro', async () => {
    const { service } = setup(PLAN_MATRIX.pro.grants);
    for (let i = 0; i < 5; i++) {
      await service.create(USER, { kind: 'quit', name: `Q${i}`, icon: 'spark', color: '#45C1BE', schedule: { type: 'daily' }, reminderTimes: [] });
    }
    expect(await service.list(USER, false)).toHaveLength(5);
  });

  it('checks in idempotently and celebrates milestones', async () => {
    const { service, logs } = setup();
    const habit = await service.create(USER, {
      kind: 'build',
      name: 'Read',
      icon: 'book',
      color: '#45C1BE',
      schedule: { type: 'daily' },
      startedAt: new Date('2026-11-24T06:00:00Z'),
      reminderTimes: [],
    });

    // backfilling the 24th while the 25th is still missing doesn't touch the current streak
    const backfill = await service.setLog(USER, habit.id, '2026-11-24', 'done', null);
    expect(backfill.celebrate).toBeNull();
    expect(backfill.habit.stats.currentStreak).toBe(0);
    expect((await service.setLog(USER, habit.id, '2026-11-25', 'done', null)).celebrate).toBeNull(); // 2 isn't a milestone
    const third = await service.setLog(USER, habit.id, '2026-11-26', 'done', null);
    expect(third.celebrate).toBe(3);
    expect(third.habit.stats).toMatchObject({ currentStreak: 3, todayStatus: 'done', nextMilestone: 7 });

    // tapping again doesn't double count or re-celebrate
    const again = await service.setLog(USER, habit.id, '2026-11-26', 'done', null);
    expect(again.celebrate).toBeNull();
    expect(logs).toHaveLength(3);
    expect(logs.map((l) => dbDateToLocal(l.date))).toEqual(['2026-11-24', '2026-11-25', '2026-11-26']);
  });

  it('rejects check-ins in the future or before the start', async () => {
    const { service } = setup();
    const habit = await service.create(USER, {
      kind: 'build',
      name: 'Run',
      icon: 'run',
      color: '#45C1BE',
      schedule: { type: 'daily' },
      startedAt: new Date('2026-11-25T06:00:00Z'),
      reminderTimes: [],
    });
    await expect(service.setLog(USER, habit.id, '2026-11-27', 'done', null)).rejects.toMatchObject({ code: 'VALIDATION_FAILED' });
    await expect(service.setLog(USER, habit.id, '2026-11-20', 'done', null)).rejects.toMatchObject({ code: 'VALIDATION_FAILED' });
  });

  it('tracks quit habits, relapses and value saved', async () => {
    const { service } = setup();
    const habit = await service.create(USER, {
      kind: 'quit',
      name: 'No social media at night',
      icon: 'phone_off',
      color: '#45C1BE',
      schedule: { type: 'daily' },
      startedAt: new Date('2026-11-16T18:00:00Z'),
      costPerDay: { amount: '1.50', currency: 'USD' },
      minutesPerDay: 90,
      reminderTimes: ['22:00'],
    });
    expect(habit.stats).toMatchObject({ currentStreak: 10, totalCleanDays: 10 });
    expect(habit.stats.saved).toEqual({ money: { amountMinor: 1500n, currency: 'USD' }, minutes: 900 });

    const { habit: after } = await service.addRelapse(
      USER,
      habit.id,
      { occurredAt: new Date('2026-11-24T20:00:00Z'), mood: 2, trigger: 'notification' },
      'en',
    );
    expect(after.stats).toMatchObject({ currentStreak: 1, bestStreak: 8, relapseCount: 1, totalCleanDays: 9 });
  });

  it('refuses relapses on build habits and check-ins on quit habits', async () => {
    const { service } = setup();
    const build = await service.create(USER, { kind: 'build', name: 'B', icon: 'x', color: '#45C1BE', schedule: { type: 'daily' }, reminderTimes: [] });
    const quit = await service.create(USER, { kind: 'quit', name: 'Q', icon: 'x', color: '#45C1BE', schedule: { type: 'daily' }, reminderTimes: [] });
    await expect(service.addRelapse(USER, build.id, {}, 'en')).rejects.toMatchObject({ code: 'VALIDATION_FAILED' });
    await expect(service.setLog(USER, quit.id, '2026-11-26', 'done', null)).rejects.toMatchObject({ code: 'VALIDATION_FAILED' });
  });
});
