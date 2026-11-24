import { Prisma, type Habit } from '@prisma/client';
import { daysBetween, dbDateToLocal, localDateOf, localToDbDate, type LocalDate } from '../../core/dates';
import { AppError } from '../../core/errors';
import { newId } from '../../core/ids';
import type { Locale } from '../../core/locale';
import { toMinor } from '../../core/money';
import type { EntitlementsService } from '../../entitlements/entitlements.service';
import { assertWithinLimit } from '../../entitlements/resolve';
import type { UsersRepository } from '../users/users.repository';
import {
  buildStreak,
  calendar,
  isMilestone,
  nextMilestone,
  periodRate,
  quitStats,
  successRate,
  valueSaved,
  type CalendarInput,
  type LogStatus,
} from './habits.domain';
import { scheduleOf, startDateOf, toHabitDto, toReasonDto, toRelapseDto, type HabitStatsDto } from './habits.dto';
import type { HabitsRepository } from './habits.repository';
import type {
  CreateHabitInput,
  CreateRelapseInput,
  ScheduleInput,
  UpdateHabitInput,
} from './habits.schemas';

interface History {
  logs: Map<LocalDate, LogStatus>;
  relapses: Date[];
}

export function createHabitsService(deps: {
  repo: HabitsRepository;
  users: UsersRepository;
  entitlements: EntitlementsService;
  now?: () => Date;
}) {
  const { repo, users, entitlements, now = () => new Date() } = deps;

  // ─────────── helpers ───────────

  async function historyFor(habits: Habit[]): Promise<Map<string, History>> {
    const ids = habits.map((h) => h.id);
    const [logs, relapses] = await Promise.all([repo.logsFor(ids), repo.relapseTimesFor(ids)]);
    const byHabit = new Map<string, History>(ids.map((id) => [id, { logs: new Map(), relapses: [] }]));
    for (const l of logs) byHabit.get(l.habitId)?.logs.set(dbDateToLocal(l.date), l.status);
    for (const r of relapses) byHabit.get(r.habitId)?.relapses.push(r.occurredAt);
    return byHabit;
  }

  function calendarInput(h: Habit, history: History, timeZone: string, at: Date): CalendarInput {
    const today = localDateOf(at, timeZone);
    const startDate = startDateOf(h, timeZone);
    if (h.kind === 'build') return { kind: 'build', schedule: scheduleOf(h), startDate, today, logs: history.logs };
    const relapseCounts = new Map<LocalDate, number>();
    for (const r of history.relapses) {
      const d = localDateOf(r, timeZone);
      relapseCounts.set(d, (relapseCounts.get(d) ?? 0) + 1);
    }
    return { kind: 'quit', startDate, today, relapseCounts };
  }

  function statsFor(h: Habit, history: History, timeZone: string): HabitStatsDto {
    const at = now();
    const rate = successRate(calendarInput(h, history, timeZone, at));

    if (h.kind === 'build') {
      const s = buildStreak({
        schedule: scheduleOf(h),
        startDate: startDateOf(h, timeZone),
        today: localDateOf(at, timeZone),
        logs: history.logs,
      });
      return {
        currentStreak: s.current,
        bestStreak: s.best,
        streakUnit: s.unit,
        todayStatus: s.todayStatus,
        nextMilestone: nextMilestone(s.current),
        successRate30d: rate,
      };
    }

    const q = quitStats({ startedAt: h.startedAt, relapses: history.relapses, now: at, timeZone });
    const saved = valueSaved(q.totalCleanDays, h.costPerDayMinor, h.minutesPerDay);
    return {
      currentStreak: q.currentDays,
      bestStreak: q.bestDays,
      streakUnit: 'days',
      todayStatus: q.todayStatus,
      nextMilestone: nextMilestone(q.currentDays),
      successRate30d: rate,
      cleanSince: q.cleanSince.toISOString(),
      totalCleanDays: q.totalCleanDays,
      relapseCount: q.relapseCount,
      saved: {
        money: saved.moneyMinor !== null && h.costCurrency ? { amountMinor: saved.moneyMinor, currency: h.costCurrency } : null,
        minutes: saved.minutes,
      },
    };
  }

  async function requireHabit(userId: string, id: string): Promise<Habit> {
    const habit = await repo.findHabit(userId, id);
    if (!habit) throw AppError.notFound('habit');
    return habit;
  }

  async function dtoFor(habit: Habit, timeZone: string, history?: History) {
    const h = history ?? (await historyFor([habit])).get(habit.id)!;
    return toHabitDto(habit, timeZone, statsFor(habit, h, timeZone));
  }

  async function assertCanAddHabit(userId: string) {
    const { entitlements: ent } = await entitlements.forUser(userId);
    assertWithinLimit(ent, 'habits.max', await repo.countActiveHabits(userId));
  }

  function scheduleColumns(s: ScheduleInput) {
    return {
      scheduleType: s.type,
      scheduleDays: s.type === 'weekdays' ? s.days : Prisma.DbNull,
      timesPerWeek: s.type === 'weekly' ? s.timesPerWeek : null,
    };
  }

  function costColumns(cost: CreateHabitInput['costPerDay']) {
    if (!cost) return { costPerDayMinor: null, costCurrency: null };
    return { costPerDayMinor: toMinor(cost.amount, cost.currency), costCurrency: cost.currency };
  }

  // ─────────── habits ───────────

  return {
    async list(userId: string, archived: boolean) {
      const [{ timezone }, habits] = await Promise.all([users.settings(userId), repo.listHabits(userId, archived)]);
      const histories = await historyFor(habits);
      return habits.map((h) => toHabitDto(h, timezone, statsFor(h, histories.get(h.id)!, timezone)));
    },

    /** Each active habit's success rate over [from, to] — one history load for all habits. */
    async periodRates(userId: string, from: LocalDate, to: LocalDate) {
      const [{ timezone }, habits] = await Promise.all([users.settings(userId), repo.listHabits(userId, false)]);
      const histories = await historyFor(habits);
      const at = now();
      return habits.map((h) => ({
        id: h.id,
        name: h.name,
        rate: periodRate(calendarInput(h, histories.get(h.id)!, timezone, at), from, to),
      }));
    },

    async get(userId: string, id: string) {
      const [{ timezone }, habit] = await Promise.all([users.settings(userId), requireHabit(userId, id)]);
      return dtoFor(habit, timezone);
    },

    async create(userId: string, input: CreateHabitInput) {
      await assertCanAddHabit(userId);
      const { timezone } = await users.settings(userId);
      const habit = await repo.createHabit({
        id: input.id ?? newId(),
        userId,
        kind: input.kind,
        name: input.name,
        icon: input.icon,
        color: input.color,
        ...scheduleColumns(input.schedule),
        startedAt: input.startedAt ?? now(),
        ...costColumns(input.costPerDay),
        minutesPerDay: input.minutesPerDay ?? null,
        why: input.why ?? null,
        reminderTimes: input.reminderTimes,
      });
      return dtoFor(habit, timezone, { logs: new Map(), relapses: [] });
    },

    async update(userId: string, id: string, input: UpdateHabitInput) {
      const habit = await requireHabit(userId, id);
      if (input.archived === false && habit.archivedAt) await assertCanAddHabit(userId);

      const data: Prisma.HabitUncheckedUpdateInput = {
        ...(input.name !== undefined && { name: input.name }),
        ...(input.icon !== undefined && { icon: input.icon }),
        ...(input.color !== undefined && { color: input.color }),
        ...(input.schedule !== undefined && scheduleColumns(input.schedule)),
        ...(input.startedAt !== undefined && { startedAt: input.startedAt }),
        ...(input.costPerDay !== undefined && costColumns(input.costPerDay)),
        ...(input.minutesPerDay !== undefined && { minutesPerDay: input.minutesPerDay }),
        ...(input.why !== undefined && { why: input.why }),
        ...(input.reminderTimes !== undefined && { reminderTimes: input.reminderTimes }),
        ...(input.sortOrder !== undefined && { sortOrder: input.sortOrder }),
        ...(input.archived !== undefined && { archivedAt: input.archived ? (habit.archivedAt ?? now()) : null }),
      };
      const [{ timezone }, updated] = await Promise.all([users.settings(userId), repo.updateHabit(id, data)]);
      return dtoFor(updated, timezone);
    },

    async remove(userId: string, id: string) {
      await requireHabit(userId, id);
      await repo.softDeleteHabit(id);
    },

    // ─────────── check-ins ───────────

    /** Returns the updated habit plus `celebrate` = the milestone just reached (or null). */
    async setLog(userId: string, id: string, date: LocalDate, status: LogStatus, note: string | null | undefined) {
      const [{ timezone }, habit] = await Promise.all([users.settings(userId), requireHabit(userId, id)]);
      if (habit.kind !== 'build') throw AppError.badRequest([{ path: 'id', message: 'Only build habits have check-ins' }]);
      const today = localDateOf(now(), timezone);
      if (daysBetween(date, today) < 0) throw AppError.badRequest([{ path: 'date', message: 'Date is in the future' }]);
      if (daysBetween(startDateOf(habit, timezone), date) < 0) {
        throw AppError.badRequest([{ path: 'date', message: 'Date is before the habit started' }]);
      }

      const history = (await historyFor([habit])).get(habit.id)!;
      const before = statsFor(habit, history, timezone).currentStreak;

      await repo.upsertLog({ id: newId(), habitId: id, userId, date: localToDbDate(date), status, note: note ?? null });
      history.logs.set(date, status);

      const dto = toHabitDto(habit, timezone, statsFor(habit, history, timezone));
      const after = dto.stats.currentStreak;
      return { habit: dto, celebrate: status === 'done' && after > before && isMilestone(after) ? after : null };
    },

    async clearLog(userId: string, id: string, date: LocalDate) {
      const [{ timezone }, habit] = await Promise.all([users.settings(userId), requireHabit(userId, id)]);
      await repo.deleteLog(id, localToDbDate(date));
      return dtoFor(habit, timezone);
    },

    /** Range size is validated by the route schema. */
    async calendar(userId: string, id: string, from: LocalDate, to: LocalDate) {
      const [{ timezone }, habit] = await Promise.all([users.settings(userId), requireHabit(userId, id)]);
      const history = (await historyFor([habit])).get(habit.id)!;
      return { from, to, days: calendar(calendarInput(habit, history, timezone, now()), from, to) };
    },

    // ─────────── relapses ───────────

    async listRelapses(userId: string, id: string, limit: number, before: Date | undefined, locale: Locale) {
      await requireHabit(userId, id);
      const rows = await repo.listRelapses(id, limit, before);
      return rows.map((r) => toRelapseDto(r, locale));
    },

    async addRelapse(userId: string, id: string, input: CreateRelapseInput, locale: Locale) {
      const [{ timezone }, habit] = await Promise.all([users.settings(userId), requireHabit(userId, id)]);
      if (habit.kind !== 'quit') throw AppError.badRequest([{ path: 'id', message: 'Only quit habits have relapses' }]);

      const occurredAt = input.occurredAt ?? now();
      if (occurredAt.getTime() > now().getTime() + 5 * 60_000) {
        throw AppError.badRequest([{ path: 'occurredAt', message: 'Cannot be in the future' }]);
      }
      if (occurredAt < habit.startedAt) {
        throw AppError.badRequest([{ path: 'occurredAt', message: 'Before the habit started' }]);
      }
      if (input.reasonId && !(await repo.findReason(userId, input.reasonId))) throw AppError.notFound('reason');

      const relapse = await repo.createRelapse({
        id: input.id ?? newId(),
        habitId: id,
        userId,
        occurredAt,
        reasonId: input.reasonId ?? null,
        trigger: input.trigger ?? null,
        mood: input.mood ?? null,
        note: input.note ?? null,
      });
      return { relapse: toRelapseDto(relapse, locale), habit: await dtoFor(habit, timezone) };
    },

    async removeRelapse(userId: string, id: string, relapseId: string) {
      const [{ timezone }, habit] = await Promise.all([users.settings(userId), requireHabit(userId, id)]);
      if (!(await repo.findRelapse(id, relapseId))) throw AppError.notFound('relapse');
      await repo.softDeleteRelapse(relapseId);
      return dtoFor(habit, timezone);
    },

    // ─────────── reasons ───────────

    async listReasons(userId: string, locale: Locale) {
      return (await repo.listReasons(userId)).map((r) => toReasonDto(r, locale));
    },

    async createReason(userId: string, input: { id?: string; name: string; icon: string }, locale: Locale) {
      const reason = await repo.createReason({ id: input.id ?? newId(), userId, name: input.name, icon: input.icon, sortOrder: 1000 });
      return toReasonDto(reason, locale);
    },

    async removeReason(userId: string, id: string) {
      const reason = await repo.findReason(userId, id);
      if (!reason || reason.userId !== userId) throw AppError.notFound('reason'); // presets can't be deleted
      await repo.softDeleteReason(id);
    },
  };
}

export type HabitsService = ReturnType<typeof createHabitsService>;
