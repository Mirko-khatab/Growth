import type { Exercise, Prisma } from '@prisma/client';
import { decodeCursor, encodeCursor } from '../../core/cursor';
import { DAY_MS, dbDateToLocal, localDateOf, localToDbDate, type LocalDate } from '../../core/dates';
import { AppError } from '../../core/errors';
import { newId } from '../../core/ids';
import { translate, type Locale, type Translations } from '../../core/locale';
import type { EntitlementsService } from '../../entitlements/entitlements.service';
import { isEnabled } from '../../entitlements/resolve';
import type { UsersRepository } from '../users/users.repository';
import {
  DEFAULT_TARGET,
  defaultIncrementKg,
  epley,
  sessionStats,
  suggestNext,
  type LoggedSet,
  type Metric,
  type PastSession,
  type Target,
} from './gym.domain';
import type { GymRepository, PlannedRow, ProgramWithDays, SetRow } from './gym.repository';
import type { ProgramInput, SetInput, StartSessionInput, UpdateSessionInput } from './gym.schemas';

/** How far back suggestions look; older lifts don't say much about next session. */
const HISTORY_WINDOW_DAYS = 180;

const num = (d: Prisma.Decimal | null) => d?.toNumber() ?? null;

export const toExerciseDto = (e: Exercise, locale: Locale) => ({
  id: e.id,
  key: e.key,
  name: e.name ?? translate((e.labels as Translations | null) ?? {}, locale),
  muscle: e.muscle,
  metric: e.metric,
  custom: e.userId !== null,
});

const toSetDto = (s: SetRow) => ({
  id: s.id,
  exerciseId: s.exerciseId,
  setIndex: s.setIndex,
  weightKg: num(s.weightKg),
  reps: s.reps,
  durationSec: s.durationSec,
  rpe: num(s.rpe),
  isWarmup: s.isWarmup,
  e1rmKg: num(s.e1rmKg),
  completedAt: s.completedAt.toISOString(),
});

const logged = (s: Pick<SetRow, 'weightKg' | 'reps' | 'durationSec' | 'isWarmup'>): LoggedSet => ({
  weightKg: num(s.weightKg),
  reps: s.reps,
  durationSec: s.durationSec,
  isWarmup: s.isWarmup,
});

const targetOf = (p: PlannedRow): Target => ({
  sets: p.sets,
  repMin: p.repMin,
  repMax: p.repMax,
  incrementKg: num(p.incrementKg) ?? defaultIncrementKg(p.exercise.muscle),
});

const defaultTarget = (e: Exercise): Target => ({ ...DEFAULT_TARGET, incrementKg: defaultIncrementKg(e.muscle) });

function toProgramDto(p: ProgramWithDays, locale: Locale) {
  return {
    id: p.id,
    name: p.name,
    notes: p.notes,
    active: p.active,
    days: p.days.map((d) => ({
      id: d.id,
      name: d.name,
      exercises: d.exercises.map((e) => ({
        id: e.id,
        exercise: toExerciseDto(e.exercise, locale),
        sets: e.sets,
        repMin: e.repMin,
        repMax: e.repMax,
        restSeconds: e.restSeconds,
        incrementKg: num(e.incrementKg),
        notes: e.notes,
      })),
    })),
  };
}

/** Groups sets (newest first) into per-session lists, keeping at most `max` sessions. */
function groupSessions<T extends { sessionId: string; session: { date: Date } }>(rows: T[], max: number) {
  const sessions = new Map<string, { sessionId: string; date: string; rows: T[] }>();
  for (const r of rows) {
    let group = sessions.get(r.sessionId);
    if (!group) {
      if (sessions.size === max) continue;
      group = { sessionId: r.sessionId, date: dbDateToLocal(r.session.date), rows: [] };
      sessions.set(r.sessionId, group);
    }
    group.rows.push(r);
  }
  return [...sessions.values()];
}

export function createGymService(deps: {
  repo: GymRepository;
  users: UsersRepository;
  entitlements: EntitlementsService;
  now?: () => Date;
}) {
  const { repo, users, entitlements, now = () => new Date() } = deps;

  const canProgress = async (userId: string) => isEnabled((await entitlements.forUser(userId)).entitlements, 'gym.progression');

  async function requireSession(userId: string, id: string) {
    const session = await repo.findSession(userId, id);
    if (!session) throw AppError.notFound('session');
    return session;
  }

  async function requireExercises(userId: string, ids: string[]): Promise<Map<string, Exercise>> {
    const unique = [...new Set(ids)];
    const found = await repo.findExercises(userId, unique);
    if (found.length !== unique.length) throw AppError.notFound('exercise');
    return new Map(found.map((e) => [e.id, e]));
  }

  /** Last two sessions per exercise, from one bounded query. */
  async function pastSessions(userId: string, exerciseIds: string[], before: Date): Promise<Map<string, PastSession[]>> {
    const rows = await repo.recentSets(userId, exerciseIds, new Date(before.getTime() - HISTORY_WINDOW_DAYS * DAY_MS), before);
    const byExercise = new Map<string, typeof rows>();
    for (const r of rows) byExercise.set(r.exerciseId, [...(byExercise.get(r.exerciseId) ?? []), r]);
    return new Map(
      [...byExercise.entries()].map(([id, list]) => [
        id,
        groupSessions(list, 2).map((s) => ({ date: s.date, sets: [...s.rows].reverse().map(logged) })),
      ]),
    );
  }

  /** Targets + suggestions + "last time" for a list of exercises, as of `before`. */
  async function planView(
    userId: string,
    items: { exercise: Exercise; target: Target; planned?: PlannedRow }[],
    before: Date,
    locale: Locale,
  ) {
    const [history, progression] = await Promise.all([
      pastSessions(userId, items.map((i) => i.exercise.id), before),
      canProgress(userId),
    ]);
    return {
      progressionLocked: !progression,
      exercises: items.map(({ exercise, target, planned }) => {
        const past = history.get(exercise.id) ?? [];
        return {
          exercise: toExerciseDto(exercise, locale),
          target: {
            ...target,
            restSeconds: planned?.restSeconds ?? null,
            notes: planned?.notes ?? null,
            planned: planned !== undefined,
          },
          suggestion: progression ? suggestNext(exercise.metric as Metric, target, past) : null,
          previous: past[0] ?? null,
        };
      }),
    };
  }

  return {
    // ─────────── exercises ───────────

    async listExercises(userId: string, muscle: Prisma.ExerciseWhereInput['muscle'] | undefined, locale: Locale) {
      return (await repo.listExercises(userId, muscle)).map((e) => toExerciseDto(e, locale));
    },

    async createExercise(userId: string, input: { id?: string; name: string; muscle: Exercise['muscle']; metric: Exercise['metric'] }, locale: Locale) {
      const e = await repo.createExercise({ id: input.id ?? newId(), userId, name: input.name, muscle: input.muscle, metric: input.metric });
      return toExerciseDto(e, locale);
    },

    async deleteExercise(userId: string, id: string) {
      if ((await repo.softDeleteExercise(userId, id)) === 0) throw AppError.notFound('exercise'); // presets stay
    },

    // ─────────── programs (the coach's plan) ───────────

    async listPrograms(userId: string, locale: Locale) {
      return (await repo.listPrograms(userId)).map((p) => toProgramDto(p, locale));
    },

    async getProgram(userId: string, id: string, locale: Locale) {
      const p = await repo.findProgram(userId, id);
      if (!p) throw AppError.notFound('program');
      return toProgramDto(p, locale);
    },

    /** Create (id null) or replace a whole program in one request. */
    async saveProgram(userId: string, programId: string | null, input: ProgramInput, locale: Locale) {
      const existing = programId ? await repo.findProgram(userId, programId) : null;
      if (programId && !existing) throw AppError.notFound('program');
      await requireExercises(userId, input.days.flatMap((d) => d.exercises.map((e) => e.exerciseId)));

      // only keep day ids that already belong to THIS program — never adopt someone else's row
      const ownDayIds = new Set(existing?.days.map((d) => d.id) ?? []);
      const id = existing?.id ?? newId();
      const days = input.days.map((d, i) => ({ id: d.id && ownDayIds.has(d.id) ? d.id : newId(), name: d.name, sortOrder: i, input: d }));
      const hasActive = (await repo.activeProgram(userId)) !== null;

      await repo.saveProgram(
        {
          program: {
            id,
            userId,
            name: input.name,
            notes: input.notes ?? null,
            // the first program becomes active automatically
            active: input.active ?? (existing ? existing.active : !hasActive),
          },
          days: days.map(({ input: _input, ...d }) => d),
          exercises: days.flatMap((d) =>
            d.input.exercises.map((e, i) => ({
              id: newId(),
              dayId: d.id,
              exerciseId: e.exerciseId,
              sets: e.sets,
              repMin: e.repMin,
              repMax: e.repMax,
              restSeconds: e.restSeconds ?? null,
              incrementKg: e.incrementKg ?? null,
              notes: e.notes ?? null,
              sortOrder: i,
            })),
          ),
        },
        existing !== null,
      );
      return this.getProgram(userId, id, locale);
    },

    async activateProgram(userId: string, id: string) {
      if (!(await repo.findProgram(userId, id))) throw AppError.notFound('program');
      await repo.activateProgram(userId, id);
    },

    async deleteProgram(userId: string, id: string) {
      if (!(await repo.findProgram(userId, id))) throw AppError.notFound('program');
      await repo.softDeleteProgram(id);
    },

    /** "What do I train today?" — the day after the last one you trained, in program order. */
    async today(userId: string, locale: Locale) {
      const program = await repo.activeProgram(userId);
      if (!program || !program.days.length) return { program: null };
      const lastId = await repo.lastTrainedDayId(userId, program.days.map((d) => d.id));
      const lastIndex = program.days.findIndex((d) => d.id === lastId);
      const day = program.days[(lastIndex + 1) % program.days.length]!;
      const plan = await planView(
        userId,
        day.exercises.map((p) => ({ exercise: p.exercise, target: targetOf(p), planned: p })),
        now(),
        locale,
      );
      return {
        program: { id: program.id, name: program.name },
        day: { id: day.id, name: day.name },
        days: program.days.map((d) => ({ id: d.id, name: d.name, exerciseCount: d.exercises.length })),
        ...plan,
      };
    },

    /** Cheap dashboard status: next plan day + whether you've trained today (no suggestions). */
    async status(userId: string, date: LocalDate) {
      const [program, today] = await Promise.all([
        repo.activeProgram(userId),
        repo.sessionsInRange(userId, localToDbDate(date), localToDbDate(date)),
      ]);
      let nextDay: string | null = null;
      if (program?.days.length) {
        const lastId = await repo.lastTrainedDayId(userId, program.days.map((d) => d.id));
        nextDay = program.days[(program.days.findIndex((d) => d.id === lastId) + 1) % program.days.length]!.name;
      }
      return { nextDay, trainedToday: today.length > 0, sessionId: today[0]?.id ?? null };
    },

    /** Totals for reviews: sessions, working sets, volume. */
    async rangeStats(userId: string, from: LocalDate, to: LocalDate) {
      const sessions = await repo.sessionsInRange(userId, localToDbDate(from), localToDbDate(to));
      const stats = sessionStats(sessions.flatMap((s) => s.sets.map(logged)));
      return { sessions: sessions.length, workingSets: stats.workingSets, volumeKg: stats.volumeKg };
    },

    // ─────────── sessions ───────────

    async startSession(userId: string, input: StartSessionInput, locale: Locale) {
      const day = input.programDayId ? await repo.findDay(userId, input.programDayId) : null;
      if (input.programDayId && !day) throw AppError.notFound('program day');
      const startedAt = input.startedAt ?? now();
      const { timezone } = await users.settings(userId);
      const session = await repo.createSession({
        id: input.id ?? newId(),
        userId,
        programDayId: day?.id ?? null,
        name: input.name ?? day?.name ?? 'Workout',
        date: localToDbDate(localDateOf(startedAt, timezone)),
        startedAt,
      });
      return this.getSession(userId, session.id, locale);
    },

    /**
     * A session as the workout screen needs it: planned exercises first (with targets and
     * suggestions computed from history *before* this session), then anything extra you did.
     */
    async getSession(userId: string, id: string, locale: Locale) {
      const session = await requireSession(userId, id);
      const day = session.programDayId ? await repo.findDay(userId, session.programDayId) : null;
      const plannedIds = new Set(day?.exercises.map((p) => p.exerciseId) ?? []);
      const extraIds = [...new Set(session.sets.map((s) => s.exerciseId))].filter((x) => !plannedIds.has(x));
      const extras = extraIds.length ? await requireExercises(userId, extraIds) : new Map<string, Exercise>();

      const plan = await planView(
        userId,
        [
          ...(day?.exercises.map((p) => ({ exercise: p.exercise, target: targetOf(p), planned: p })) ?? []),
          ...extraIds.map((x) => ({ exercise: extras.get(x)!, target: defaultTarget(extras.get(x)!) })),
        ],
        session.startedAt,
        locale,
      );
      const setsByExercise = new Map<string, ReturnType<typeof toSetDto>[]>();
      for (const s of session.sets) setsByExercise.set(s.exerciseId, [...(setsByExercise.get(s.exerciseId) ?? []), toSetDto(s)]);

      return {
        id: session.id,
        name: session.name,
        date: dbDateToLocal(session.date),
        startedAt: session.startedAt.toISOString(),
        endedAt: session.endedAt?.toISOString() ?? null,
        notes: session.notes,
        programDayId: session.programDayId,
        stats: sessionStats(session.sets.map(logged)),
        progressionLocked: plan.progressionLocked,
        exercises: plan.exercises.map((e) => ({ ...e, sets: setsByExercise.get(e.exercise.id) ?? [] })),
      };
    },

    async listSessions(userId: string, rawCursor: string | undefined, limit: number) {
      const cursor = rawCursor ? decodeCursor(rawCursor) : null;
      if (rawCursor && !cursor) throw AppError.badRequest([{ path: 'cursor', message: 'Invalid cursor' }]);
      const rows = await repo.listSessions(userId, cursor && { startedAt: cursor.at, id: cursor.id }, limit);
      const page = rows.slice(0, limit);
      return {
        items: page.map((s) => ({
          id: s.id,
          name: s.name,
          date: dbDateToLocal(s.date),
          startedAt: s.startedAt.toISOString(),
          endedAt: s.endedAt?.toISOString() ?? null,
          durationMin: s.endedAt ? Math.round((s.endedAt.getTime() - s.startedAt.getTime()) / 60000) : null,
          exerciseCount: new Set(s.sets.map((x) => x.exerciseId)).size,
          stats: sessionStats(s.sets.map(logged)),
        })),
        nextCursor: rows.length > limit ? encodeCursor(page.at(-1)!.startedAt, page.at(-1)!.id) : null,
      };
    },

    async updateSession(userId: string, id: string, input: UpdateSessionInput, locale: Locale) {
      const session = await requireSession(userId, id);
      await repo.updateSession(id, {
        ...(input.name !== undefined && { name: input.name }),
        ...(input.notes !== undefined && { notes: input.notes }),
        ...(input.finish && { endedAt: session.endedAt ?? now() }),
      });
      return this.getSession(userId, id, locale);
    },

    async deleteSession(userId: string, id: string) {
      await requireSession(userId, id);
      await repo.softDeleteSession(id);
    },

    // ─────────── sets ───────────

    /** Saves a set (idempotent by id) and reports whether it is a new personal record. */
    async logSet(userId: string, sessionId: string, setId: string, input: SetInput) {
      await requireSession(userId, sessionId);
      const exercise = (await requireExercises(userId, [input.exerciseId])).get(input.exerciseId)!;
      const weight = exercise.metric === 'weight_reps' ? (input.weightKg ?? null) : null;
      const e1rm = epley(weight, input.reps ?? null);

      // compare against everything *except* this set, so editing a set can't beat itself
      const before = !input.isWarmup && weight !== null ? await repo.bests(userId, exercise.id, setId) : null;
      const set = await repo.upsertSet({
        id: setId,
        sessionId,
        userId,
        exerciseId: exercise.id,
        setIndex: input.setIndex,
        weightKg: weight,
        reps: input.reps ?? null,
        durationSec: input.durationSec ?? null,
        rpe: input.rpe ?? null,
        isWarmup: input.isWarmup,
        e1rmKg: e1rm,
        completedAt: now(),
      });

      // a first-ever lift is a baseline, not a record
      const pr = {
        e1rm: before?.e1rmKg != null && e1rm !== null && e1rm > before.e1rmKg,
        weight: before?.weightKg != null && weight !== null && weight > before.weightKg,
      };
      return { set: toSetDto(set), pr };
    },

    async deleteSet(userId: string, sessionId: string, setId: string) {
      await requireSession(userId, sessionId);
      if (!(await repo.findSet(sessionId, setId))) throw AppError.notFound('set');
      await repo.softDeleteSet(setId);
    },

    // ─────────── history ───────────

    /** Every past session of one exercise, all-time bests, and what to aim for next. */
    async exerciseHistory(userId: string, exerciseId: string, limit: number, locale: Locale) {
      const exercise = (await requireExercises(userId, [exerciseId])).get(exerciseId)!;
      const [rows, bests, program, progression] = await Promise.all([
        repo.exerciseSessions(userId, exerciseId, limit),
        repo.bests(userId, exerciseId),
        repo.activeProgram(userId),
        canProgress(userId),
      ]);
      const sessions = groupSessions(rows, limit).map((s) => {
        const ordered = [...s.rows].reverse();
        return {
          sessionId: s.sessionId,
          date: s.date,
          sets: ordered.map(toSetDto),
          stats: sessionStats(ordered.map(logged)),
        };
      });
      const planned = program?.days.flatMap((d) => d.exercises).find((p) => p.exerciseId === exerciseId);
      const target = planned ? targetOf(planned) : defaultTarget(exercise);
      const past: PastSession[] = sessions.slice(0, 2).map((s) => ({ date: s.date, sets: s.sets }));

      return {
        exercise: toExerciseDto(exercise, locale),
        records: { bestE1rmKg: bests.e1rmKg, heaviestKg: bests.weightKg },
        target,
        suggestion: progression ? suggestNext(exercise.metric as Metric, target, past) : null,
        progressionLocked: !progression,
        sessions,
      };
    },
  };
}

export type GymService = ReturnType<typeof createGymService>;
