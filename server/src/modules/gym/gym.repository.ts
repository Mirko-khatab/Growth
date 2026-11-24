import type { Prisma } from '@prisma/client';
import { db, type Db } from '../../core/db';

const programInclude = {
  days: {
    orderBy: { sortOrder: 'asc' },
    include: { exercises: { orderBy: { sortOrder: 'asc' }, include: { exercise: true } } },
  },
} as const satisfies Prisma.ProgramInclude;

export type ProgramWithDays = Prisma.ProgramGetPayload<{ include: typeof programInclude }>;
export type PlannedRow = ProgramWithDays['days'][number]['exercises'][number];

const setSelect = {
  id: true,
  sessionId: true,
  exerciseId: true,
  setIndex: true,
  weightKg: true,
  reps: true,
  durationSec: true,
  rpe: true,
  isWarmup: true,
  e1rmKg: true,
  completedAt: true,
} as const satisfies Prisma.WorkoutSetSelect;

export type SetRow = Prisma.WorkoutSetGetPayload<{ select: typeof setSelect }>;

export interface ProgramWrite {
  program: { id: string; userId: string; name: string; notes: string | null; active: boolean };
  days: { id: string; name: string; sortOrder: number }[];
  exercises: Prisma.ProgramExerciseCreateManyInput[];
}

export function createGymRepository(prisma: Db = db) {
  const liveSet = (userId: string) => ({ userId, deletedAt: null, session: { deletedAt: null } });

  return {
    // ─────────── exercises ───────────
    listExercises: (userId: string, muscle?: Prisma.ExerciseWhereInput['muscle']) =>
      prisma.exercise.findMany({
        where: { deletedAt: null, OR: [{ userId: null }, { userId }], ...(muscle ? { muscle } : {}) },
        orderBy: [{ muscle: 'asc' }, { createdAt: 'asc' }],
      }),

    findExercises: (userId: string, ids: string[]) =>
      prisma.exercise.findMany({ where: { id: { in: ids }, deletedAt: null, OR: [{ userId: null }, { userId }] } }),

    createExercise: (data: Prisma.ExerciseUncheckedCreateInput) => prisma.exercise.create({ data }),

    softDeleteExercise: async (userId: string, id: string): Promise<number> =>
      (await prisma.exercise.updateMany({ where: { id, userId, deletedAt: null }, data: { deletedAt: new Date() } })).count,

    // ─────────── programs ───────────
    listPrograms: (userId: string) =>
      prisma.program.findMany({
        where: { userId, deletedAt: null },
        orderBy: [{ active: 'desc' }, { createdAt: 'desc' }],
        include: programInclude,
      }),

    findProgram: (userId: string, id: string) =>
      prisma.program.findFirst({ where: { id, userId, deletedAt: null }, include: programInclude }),

    activeProgram: (userId: string) =>
      prisma.program.findFirst({ where: { userId, deletedAt: null, active: true }, include: programInclude }),

    /** Which day of a program did the user train last? Drives the "next workout" rotation. */
    lastTrainedDayId: async (userId: string, dayIds: string[]): Promise<string | null> =>
      (
        await prisma.workoutSession.findFirst({
          where: { userId, deletedAt: null, programDayId: { in: dayIds } },
          orderBy: { startedAt: 'desc' },
          select: { programDayId: true },
        })
      )?.programDayId ?? null,

    /**
     * Creates or replaces a whole program atomically. Day ids are upserted (sessions point at them);
     * planned exercises are simply recreated since nothing references them.
     */
    saveProgram: async (w: ProgramWrite, replace: boolean): Promise<void> => {
      const keepDayIds = w.days.map((d) => d.id);
      await prisma.$transaction([
        ...(w.program.active
          ? [prisma.program.updateMany({ where: { userId: w.program.userId, active: true }, data: { active: false } })]
          : []),
        replace
          ? prisma.program.update({ where: { id: w.program.id }, data: { name: w.program.name, notes: w.program.notes, active: w.program.active } })
          : prisma.program.create({ data: w.program }),
        ...(replace
          ? [
              prisma.programExercise.deleteMany({ where: { day: { programId: w.program.id } } }),
              prisma.programDay.deleteMany({ where: { programId: w.program.id, id: { notIn: keepDayIds } } }),
            ]
          : []),
        ...w.days.map((d) =>
          prisma.programDay.upsert({
            where: { id: d.id },
            create: { ...d, programId: w.program.id },
            update: { name: d.name, sortOrder: d.sortOrder },
          }),
        ),
        prisma.programExercise.createMany({ data: w.exercises }),
      ]);
    },

    activateProgram: async (userId: string, id: string): Promise<void> => {
      await prisma.$transaction([
        prisma.program.updateMany({ where: { userId, active: true }, data: { active: false } }),
        prisma.program.update({ where: { id }, data: { active: true } }),
      ]);
    },

    softDeleteProgram: async (id: string): Promise<void> => {
      await prisma.program.update({ where: { id }, data: { deletedAt: new Date(), active: false } });
    },

    findDay: (userId: string, dayId: string) =>
      prisma.programDay.findFirst({
        where: { id: dayId, program: { userId, deletedAt: null } },
        include: { exercises: { orderBy: { sortOrder: 'asc' }, include: { exercise: true } } },
      }),

    // ─────────── sessions ───────────
    createSession: (data: Prisma.WorkoutSessionUncheckedCreateInput) => prisma.workoutSession.create({ data }),

    findSession: (userId: string, id: string) =>
      prisma.workoutSession.findFirst({
        where: { id, userId, deletedAt: null },
        include: { sets: { where: { deletedAt: null }, orderBy: [{ setIndex: 'asc' }, { completedAt: 'asc' }], select: setSelect } },
      }),

    listSessions: (userId: string, cursor: { startedAt: Date; id: string } | null, limit: number) =>
      prisma.workoutSession.findMany({
        where: {
          userId,
          deletedAt: null,
          ...(cursor && { OR: [{ startedAt: { lt: cursor.startedAt } }, { startedAt: cursor.startedAt, id: { lt: cursor.id } }] }),
        },
        orderBy: [{ startedAt: 'desc' }, { id: 'desc' }],
        take: limit + 1,
        include: { sets: { where: { deletedAt: null }, select: setSelect } },
      }),

    /** Sessions (with their sets) whose local date falls in [from, to]. */
    sessionsInRange: (userId: string, from: Date, to: Date) =>
      prisma.workoutSession.findMany({
        where: { userId, deletedAt: null, date: { gte: from, lte: to } },
        select: { id: true, programDayId: true, sets: { where: { deletedAt: null }, select: setSelect } },
      }),

    updateSession: (id: string, data: Prisma.WorkoutSessionUncheckedUpdateInput) => prisma.workoutSession.update({ where: { id }, data }),

    softDeleteSession: async (id: string): Promise<void> => {
      await prisma.workoutSession.update({ where: { id }, data: { deletedAt: new Date() } });
    },

    // ─────────── sets ───────────
    findSet: (sessionId: string, id: string) => prisma.workoutSet.findFirst({ where: { id, sessionId, deletedAt: null } }),

    /** Idempotent by id — the app may resend a set after a flaky connection. */
    upsertSet: (data: Prisma.WorkoutSetUncheckedCreateInput) => {
      const { id, sessionId, userId, ...rest } = data;
      return prisma.workoutSet.upsert({
        where: { id: id! },
        create: { id, sessionId, userId, ...rest },
        update: { ...rest, deletedAt: null },
        select: setSelect,
      });
    },

    softDeleteSet: async (id: string): Promise<void> => {
      await prisma.workoutSet.update({ where: { id }, data: { deletedAt: new Date() } });
    },

    /** All-time bests for an exercise, ignoring one set (the one being written). */
    bests: async (userId: string, exerciseId: string, excludeSetId?: string) => {
      const r = await prisma.workoutSet.aggregate({
        where: { ...liveSet(userId), exerciseId, isWarmup: false, ...(excludeSetId && { id: { not: excludeSetId } }) },
        _max: { e1rmKg: true, weightKg: true },
      });
      return { e1rmKg: r._max.e1rmKg?.toNumber() ?? null, weightKg: r._max.weightKg?.toNumber() ?? null };
    },

    /**
     * Recent sets for many exercises in ONE query (bounded by `since`), newest first —
     * enough to build suggestions for a whole workout.
     */
    recentSets: (userId: string, exerciseIds: string[], since: Date, before: Date) =>
      exerciseIds.length
        ? prisma.workoutSet.findMany({
            where: { ...liveSet(userId), exerciseId: { in: exerciseIds }, completedAt: { gte: since, lt: before } },
            orderBy: { completedAt: 'desc' },
            select: { ...setSelect, session: { select: { date: true } } },
          })
        : Promise.resolve([]),

    /** The last `limit` sessions containing an exercise, with that exercise's sets. */
    exerciseSessions: async (userId: string, exerciseId: string, limit: number) => {
      const latest = await prisma.workoutSet.findMany({
        where: { ...liveSet(userId), exerciseId },
        orderBy: { completedAt: 'desc' },
        distinct: ['sessionId'],
        take: limit,
        select: { sessionId: true },
      });
      if (!latest.length) return [];
      return prisma.workoutSet.findMany({
        where: { ...liveSet(userId), exerciseId, sessionId: { in: latest.map((l) => l.sessionId) } },
        orderBy: [{ completedAt: 'desc' }],
        select: { ...setSelect, session: { select: { date: true, startedAt: true } } },
      });
    },
  };
}

export type GymRepository = ReturnType<typeof createGymRepository>;
