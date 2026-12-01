import { LIMITED_GRANTS } from './fakes';
import { Prisma, type Exercise } from '@prisma/client';
import { describe, expect, it } from 'vitest';
import type { EntitlementsService } from '../src/entitlements/entitlements.service';
import { PLAN_MATRIX } from '../src/entitlements/features';
import type { GymRepository, ProgramWrite } from '../src/modules/gym/gym.repository';
import { createGymService } from '../src/modules/gym/gym.service';
import type { UsersRepository } from '../src/modules/users/users.repository';

const USER = '0193c3a0-0000-7000-8000-000000000001';
const BENCH = '0193c3a0-0000-7000-8000-0000000000b1';
const SQUAT = '0193c3a0-0000-7000-8000-0000000000b2';
const NOW = new Date('2026-11-26T15:00:00Z');
const id = (n: number) => `0193c3a0-0000-7000-8000-${n.toString().padStart(12, '0')}`;

const exercises: Exercise[] = [
  { id: BENCH, userId: null, key: 'bench_press', labels: { en: 'Bench press' }, name: null, muscle: 'chest', metric: 'weight_reps', createdAt: NOW, deletedAt: null },
  { id: SQUAT, userId: null, key: 'squat', labels: { en: 'Back squat' }, name: null, muscle: 'legs', metric: 'weight_reps', createdAt: NOW, deletedAt: null },
];

type FakeSet = { id: string; sessionId: string; exerciseId: string; setIndex: number; weightKg: Prisma.Decimal | null; reps: number | null; durationSec: number | null; rpe: null; isWarmup: boolean; e1rmKg: Prisma.Decimal | null; completedAt: Date; deletedAt: Date | null };

/** Just enough of the repository for the service rules under test. */
function fakeRepo() {
  const sets: FakeSet[] = [];
  const sessions = new Map<string, { id: string; userId: string; programDayId: string | null; name: string; date: Date; startedAt: Date; endedAt: Date | null; notes: null }>();
  const saved: { write: ProgramWrite; replace: boolean }[] = [];
  const dec = (n: unknown) => (n === null || n === undefined ? null : new Prisma.Decimal(n as number));

  const repo = {
    findExercises: async (_u: string, ids: string[]) => exercises.filter((e) => ids.includes(e.id)),
    findSession: async (_u: string, sid: string) => {
      const s = sessions.get(sid);
      return s ? { ...s, sets: sets.filter((x) => x.sessionId === sid && !x.deletedAt) } : null;
    },
    createSession: async (data: { id: string; programDayId: string | null; name: string; date: Date; startedAt: Date }) => {
      const s = { ...data, userId: USER, endedAt: null, notes: null };
      sessions.set(data.id, s);
      return s;
    },
    findDay: async () => null,
    recentSets: async () => [],
    bests: async (_u: string, exerciseId: string, exclude?: string) => {
      const pool = sets.filter((s) => s.exerciseId === exerciseId && !s.isWarmup && s.id !== exclude);
      const max = (k: 'e1rmKg' | 'weightKg') =>
        pool.reduce<number | null>((m, s) => (s[k] && (m === null || s[k]!.toNumber() > m) ? s[k]!.toNumber() : m), null);
      return { e1rmKg: max('e1rmKg'), weightKg: max('weightKg') };
    },
    upsertSet: async (data: Record<string, unknown>) => {
      const row = { ...data, weightKg: dec(data.weightKg), e1rmKg: dec(data.e1rmKg), rpe: null, deletedAt: null } as unknown as FakeSet;
      const i = sets.findIndex((s) => s.id === row.id);
      if (i >= 0) sets[i] = row;
      else sets.push(row);
      return row;
    },
    /** Reads back what saveProgram stored, shaped like the Prisma include. */
    findProgram: async (_u: string, pid: string) => {
      const w = saved.findLast((s) => s.write.program.id === pid)?.write;
      if (!w) return null;
      return {
        ...w.program,
        createdAt: NOW,
        updatedAt: NOW,
        deletedAt: null,
        days: w.days.map((d) => ({
          ...d,
          programId: pid,
          exercises: w.exercises
            .filter((e) => e.dayId === d.id)
            .map((e) => ({ ...e, incrementKg: null, exercise: exercises.find((x) => x.id === e.exerciseId)! })),
        })),
      };
    },
    activeProgram: async () => null,
    saveProgram: async (write: ProgramWrite, replace: boolean) => {
      saved.push({ write, replace });
    },
  };
  return { repo: repo as unknown as GymRepository, sets, saved };
}

function setup(plan = PLAN_MATRIX.pro.grants) {
  const fake = fakeRepo();
  const service = createGymService({
    repo: fake.repo,
    users: { settings: async () => ({ timezone: 'Asia/Baghdad', reportingCurrency: 'USD' }) } as UsersRepository,
    entitlements: { forUser: async () => ({ planId: 'x', entitlements: plan }) } as unknown as EntitlementsService,
    now: () => NOW,
  });
  return { service, ...fake };
}

const lift = (exerciseId: string, setIndex: number, weightKg: number, reps: number, isWarmup = false) => ({
  exerciseId,
  setIndex,
  weightKg,
  reps,
  isWarmup,
});

describe('gym service — sets & records', () => {
  it('flags personal records, but not on the very first lift', async () => {
    const { service } = setup();
    const s = await service.startSession(USER, { id: id(1) }, 'en');

    const first = await service.logSet(USER, s.id, id(10), lift(BENCH, 0, 60, 10));
    expect(first.pr).toEqual({ e1rm: false, weight: false }); // baseline
    expect(first.set.e1rmKg).toBe(80);

    const same = await service.logSet(USER, s.id, id(11), lift(BENCH, 1, 60, 8));
    expect(same.pr).toEqual({ e1rm: false, weight: false });

    const heavier = await service.logSet(USER, s.id, id(12), lift(BENCH, 2, 65, 8));
    expect(heavier.pr).toEqual({ e1rm: true, weight: true });
  });

  it('judges a set against every OTHER set, so retries and edits stay consistent', async () => {
    const { service, sets } = setup();
    const s = await service.startSession(USER, { id: id(2) }, 'en');
    await service.logSet(USER, s.id, id(20), lift(BENCH, 0, 60, 10));
    const first = await service.logSet(USER, s.id, id(21), lift(BENCH, 1, 70, 5));
    expect(first.pr.weight).toBe(true);

    // re-sending the same set after a flaky connection: same answer, no duplicate row
    const retry = await service.logSet(USER, s.id, id(21), lift(BENCH, 1, 70, 5));
    expect(retry.pr).toEqual(first.pr);
    expect(sets).toHaveLength(2);

    // correcting a typo downwards removes the record
    const corrected = await service.logSet(USER, s.id, id(21), lift(BENCH, 1, 55, 5));
    expect(corrected.pr).toEqual({ e1rm: false, weight: false });
  });

  it('warm-ups are logged but never records', async () => {
    const { service, sets } = setup();
    const s = await service.startSession(USER, { id: id(3) }, 'en');
    await service.logSet(USER, s.id, id(30), lift(SQUAT, 0, 100, 5));
    const warm = await service.logSet(USER, s.id, id(31), lift(SQUAT, 1, 140, 3, true));
    expect(warm.pr).toEqual({ e1rm: false, weight: false });
    expect(sets).toHaveLength(2);
  });

  it('returns logged sets grouped under their exercise, with session stats', async () => {
    const { service } = setup();
    const s = await service.startSession(USER, { id: id(4), name: 'Push' }, 'en');
    await service.logSet(USER, s.id, id(40), lift(BENCH, 0, 60, 10));
    await service.logSet(USER, s.id, id(41), lift(BENCH, 1, 60, 10));
    const view = await service.getSession(USER, s.id, 'en');
    expect(view.name).toBe('Push');
    expect(view.date).toBe('2026-11-26');
    expect(view.exercises).toHaveLength(1);
    expect(view.exercises[0]!.exercise.name).toBe('Bench press');
    expect(view.exercises[0]!.sets.map((x) => x.setIndex)).toEqual([0, 1]);
    expect(view.stats.volumeKg).toBe(1200);
    // no history before this session → first time, at the default 8–12 range
    expect(view.exercises[0]!.suggestion).toEqual({ kind: 'first_time', reps: 8 });
  });

  it('hides suggestions on the free plan', async () => {
    const { service } = setup(LIMITED_GRANTS);
    const s = await service.startSession(USER, { id: id(5) }, 'en');
    await service.logSet(USER, s.id, id(50), lift(BENCH, 0, 60, 10));
    const view = await service.getSession(USER, s.id, 'en');
    expect(view.progressionLocked).toBe(true);
    expect(view.exercises[0]!.suggestion).toBeNull();
  });
});

describe('gym service — programs', () => {
  it('creates a program with fresh ids and makes the first one active', async () => {
    const { service, saved } = setup();
    const foreignDayId = id(999);
    const program = await service.saveProgram(
      USER,
      null,
      { name: 'PPL', days: [{ id: foreignDayId, name: 'Push', exercises: [{ exerciseId: BENCH, sets: 3, repMin: 8, repMax: 12 }] }] },
      'en',
    );
    expect(saved[0]!.replace).toBe(false);
    expect(program.active).toBe(true);
    // a client-supplied day id that doesn't belong to this program is never adopted
    expect(program.days[0]!.id).not.toBe(foreignDayId);
    expect(program.days[0]!.exercises[0]).toMatchObject({ sets: 3, repMin: 8, repMax: 12, exercise: { name: 'Bench press' } });

    // replacing keeps the program's own day ids, so past sessions stay linked to their day
    const dayId = program.days[0]!.id;
    const replaced = await service.saveProgram(USER, program.id, { name: 'PPL v2', days: [{ id: dayId, name: 'Push A', exercises: [] }] }, 'en');
    expect(saved[1]!.replace).toBe(true);
    expect(replaced.days[0]).toMatchObject({ id: dayId, name: 'Push A' });
  });

  it('rejects programs that reference unknown exercises', async () => {
    const { service } = setup();
    await expect(
      service.saveProgram(USER, null, { name: 'X', days: [{ name: 'A', exercises: [{ exerciseId: id(777), sets: 3, repMin: 8, repMax: 12 }] }] }, 'en'),
    ).rejects.toMatchObject({ code: 'NOT_FOUND' });
  });
});
