import type { Food, FoodLog, Prisma } from '@prisma/client';
import { addDays, daysBetween, dbDateToLocal, localToDbDate, type LocalDate } from '../../core/dates';
import { AppError } from '../../core/errors';
import { newId } from '../../core/ids';
import { translate, type Locale, type Translations } from '../../core/locale';
import type { EntitlementsService } from '../../entitlements/entitlements.service';
import { isEnabled } from '../../entitlements/resolve';
import { macroSplit, movingAverage, remainingKcal, scale, sum, trendChange, type Macros } from './nutrition.domain';
import type { NutritionRepository } from './nutrition.repository';
import type { ActivityInput, CreateFoodInput, LogInput, TargetsInput } from './nutrition.schemas';

const MEALS = ['breakfast', 'lunch', 'dinner', 'snack'] as const;
const DEFAULT_TARGETS = { kcal: 2200, proteinG: null, carbsG: null, fatG: null, waterMl: 2500, steps: 8000 };

const n = (d: Prisma.Decimal) => d.toNumber();
const macrosOf = (r: Pick<Food, 'kcal' | 'proteinG' | 'carbsG' | 'fatG'>): Macros => ({
  kcal: n(r.kcal),
  proteinG: n(r.proteinG),
  carbsG: n(r.carbsG),
  fatG: n(r.fatG),
});

/** Custom foods store their serving as plain text; presets as { en, ar, ckb }. */
const localized = (v: Prisma.JsonValue, locale: Locale) =>
  typeof v === 'string' ? v : translate((v as Translations | null) ?? {}, locale);

export const toFoodDto = (f: Food, locale: Locale) => ({
  id: f.id,
  key: f.key,
  name: f.name ?? localized(f.labels, locale),
  serving: localized(f.serving, locale),
  ...macrosOf(f),
  custom: f.userId !== null,
});

/** Free plan sees calories; protein / carbs / fat are Pro. */
function toLogDto(l: FoodLog, showMacros: boolean) {
  const m = macrosOf(l);
  return {
    id: l.id,
    meal: l.meal,
    foodId: l.foodId,
    name: l.name,
    servings: n(l.servings),
    kcal: m.kcal,
    proteinG: showMacros ? m.proteinG : null,
    carbsG: showMacros ? m.carbsG : null,
    fatG: showMacros ? m.fatG : null,
  };
}

export function createNutritionService(deps: { repo: NutritionRepository; entitlements: EntitlementsService }) {
  const { repo, entitlements } = deps;

  const canSeeMacros = async (userId: string) => isEnabled((await entitlements.forUser(userId)).entitlements, 'nutrition.macros');

  async function targetsOf(userId: string) {
    const t = await repo.target(userId);
    return t ? { kcal: t.kcal, proteinG: t.proteinG, carbsG: t.carbsG, fatG: t.fatG, waterMl: t.waterMl, steps: t.steps } : DEFAULT_TARGETS;
  }

  async function requireFood(userId: string, id: string) {
    const food = await repo.findFood(userId, id);
    if (!food) throw AppError.notFound('food');
    return food;
  }

  return {
    // ─────────── the day ───────────

    /** Everything the nutrition screen shows for one day, in a constant number of queries. */
    async day(userId: string, date: LocalDate) {
      const d = localToDbDate(date);
      const [logs, targets, activity, weight, macros] = await Promise.all([
        repo.logsForDay(userId, d),
        targetsOf(userId),
        repo.activity(userId, d),
        repo.latestWeight(userId, d),
        canSeeMacros(userId),
      ]);
      const totals = sum(logs.map(macrosOf));
      const active = { steps: activity?.steps ?? 0, activeKcal: activity?.activeKcal ?? 0, waterMl: activity?.waterMl ?? 0 };

      return {
        date,
        macrosLocked: !macros,
        targets: macros ? targets : { ...targets, proteinG: null, carbsG: null, fatG: null },
        totals: macros ? totals : { kcal: totals.kcal, proteinG: null, carbsG: null, fatG: null },
        split: macros ? macroSplit(totals) : null,
        remainingKcal: remainingKcal(targets.kcal, totals.kcal, active.activeKcal),
        meals: Object.fromEntries(MEALS.map((m) => [m, logs.filter((l) => l.meal === m).map((l) => toLogDto(l, macros))])),
        activity: active,
        weight: weight ? { date: dbDateToLocal(weight.date), weightKg: n(weight.weightKg) } : null,
      };
    },

    // ─────────── foods ───────────

    async listFoods(userId: string, query: string | undefined, locale: Locale) {
      const all = (await repo.listFoods(userId)).map((f) => toFoodDto(f, locale));
      const q = query?.trim().toLowerCase();
      return q ? all.filter((f) => f.name.toLowerCase().includes(q)) : all;
    },

    async createFood(userId: string, input: CreateFoodInput, locale: Locale) {
      const food = await repo.createFood({
        id: input.id ?? newId(),
        userId,
        name: input.name,
        serving: input.serving,
        kcal: input.kcal,
        proteinG: input.proteinG,
        carbsG: input.carbsG,
        fatG: input.fatG,
      });
      return toFoodDto(food, locale);
    },

    async deleteFood(userId: string, id: string) {
      if ((await repo.softDeleteFood(userId, id)) === 0) throw AppError.notFound('food'); // presets stay
    },

    // ─────────── logging ───────────

    async log(userId: string, input: LogInput, locale: Locale) {
      const food = input.foodId ? await requireFood(userId, input.foodId) : null;
      const per: Macros = food ? macrosOf(food) : { kcal: input.quick!.kcal, proteinG: input.quick!.proteinG, carbsG: input.quick!.carbsG, fatG: input.quick!.fatG };
      const totals = scale(per, input.servings);
      const row = await repo.createLog({
        id: input.id ?? newId(),
        userId,
        date: localToDbDate(input.date),
        meal: input.meal,
        foodId: food?.id ?? null,
        name: food ? toFoodDto(food, locale).name : input.quick!.name,
        servings: input.servings,
        ...totals,
      });
      return toLogDto(row, await canSeeMacros(userId));
    },

    /** Changing servings rescales the snapshot proportionally (no need to re-read the food). */
    async updateLog(userId: string, id: string, input: { servings?: number; meal?: FoodLog['meal'] }) {
      const log = await repo.findLog(userId, id);
      if (!log) throw AppError.notFound('entry');
      const servings = input.servings ?? n(log.servings);
      const ratio = servings / n(log.servings);
      const row = await repo.updateLog(id, {
        ...(input.meal && { meal: input.meal }),
        servings,
        ...scale(macrosOf(log), ratio),
      });
      return toLogDto(row, await canSeeMacros(userId));
    },

    async deleteLog(userId: string, id: string) {
      if (!(await repo.findLog(userId, id))) throw AppError.notFound('entry');
      await repo.softDeleteLog(id);
    },

    // ─────────── targets & meal plan ───────────

    targets: targetsOf,

    async setTargets(userId: string, input: TargetsInput) {
      const t = await repo.upsertTarget(userId, {
        kcal: input.kcal,
        proteinG: input.proteinG ?? null,
        carbsG: input.carbsG ?? null,
        fatG: input.fatG ?? null,
        waterMl: input.waterMl,
        steps: input.steps,
      });
      return { kcal: t.kcal, proteinG: t.proteinG, carbsG: t.carbsG, fatG: t.fatG, waterMl: t.waterMl, steps: t.steps };
    },

    async plan(userId: string, locale: Locale) {
      return (await repo.plan(userId)).map((i) => ({
        id: i.id,
        meal: i.meal,
        servings: n(i.servings),
        food: toFoodDto(i.food, locale),
        ...scale(macrosOf(i.food), n(i.servings)),
      }));
    },

    async setPlan(userId: string, items: { meal: FoodLog['meal']; foodId: string; servings: number }[], locale: Locale) {
      const ids = [...new Set(items.map((i) => i.foodId))];
      if ((await repo.countFoods(userId, ids)) !== ids.length) throw AppError.notFound('food');
      await repo.replacePlan(
        userId,
        items.map((i, idx) => ({ id: newId(), userId, meal: i.meal, foodId: i.foodId, servings: i.servings, sortOrder: idx })),
      );
      return this.plan(userId, locale);
    },

    /** Logs every plan item not already logged that day (tapping twice adds nothing). */
    async applyPlan(userId: string, date: LocalDate, locale: Locale) {
      const d = localToDbDate(date);
      const [items, applied] = await Promise.all([repo.plan(userId), repo.appliedPlanItems(userId, d)]);
      await repo.createLogs(
        items
          .filter((i) => !applied.has(i.id))
          .map((i) => ({
            id: newId(),
            userId,
            date: d,
            meal: i.meal,
            foodId: i.foodId,
            planItemId: i.id,
            name: toFoodDto(i.food, locale).name,
            servings: i.servings,
            ...scale(macrosOf(i.food), n(i.servings)),
          })),
      );
      return this.day(userId, date);
    },

    // ─────────── activity & weight ───────────

    async setActivity(userId: string, date: LocalDate, input: ActivityInput) {
      const row = await repo.upsertActivity(newId(), userId, localToDbDate(date), input);
      return { steps: row.steps, activeKcal: row.activeKcal, waterMl: row.waterMl };
    },

    async addWater(userId: string, date: LocalDate, ml: number) {
      const row = await repo.addWater(newId(), userId, localToDbDate(date), ml);
      return { steps: row.steps, activeKcal: row.activeKcal, waterMl: row.waterMl };
    },

    async setWeight(userId: string, date: LocalDate, weightKg: number, bodyFatPct: number | null | undefined) {
      const row = await repo.upsertWeight(newId(), userId, localToDbDate(date), weightKg, bodyFatPct ?? null);
      return { date, weightKg: n(row.weightKg), bodyFatPct: row.bodyFatPct ? n(row.bodyFatPct) : null };
    },

    async deleteWeight(userId: string, date: LocalDate) {
      await repo.deleteWeight(userId, localToDbDate(date));
    },

    /** Weigh-ins with a 7-entry moving average and the trend over the range. */
    async weights(userId: string, from: LocalDate, to: LocalDate) {
      const rows = await repo.weights(userId, localToDbDate(from), localToDbDate(to));
      const points = rows.map((r) => ({ date: dbDateToLocal(r.date), weightKg: n(r.weightKg) }));
      return { points, average: movingAverage(points), change: trendChange(points) };
    },

    /** Per-day calories, steps, water and weight for week/month charts. */
    async summary(userId: string, from: LocalDate, to: LocalDate) {
      const [kcal, activity, weights] = await Promise.all([
        repo.kcalByDate(userId, localToDbDate(from), localToDbDate(to)),
        repo.activities(userId, localToDbDate(from), localToDbDate(to)),
        repo.weights(userId, localToDbDate(from), localToDbDate(to)),
      ]);
      const kcalBy = new Map(kcal.map((k) => [dbDateToLocal(k.date), k._sum.kcal?.toNumber() ?? 0]));
      const actBy = new Map(activity.map((a) => [dbDateToLocal(a.date), a]));
      const weightBy = new Map(weights.map((w) => [dbDateToLocal(w.date), n(w.weightKg)]));
      const days = [];
      for (let d = from; daysBetween(d, to) >= 0; d = addDays(d, 1)) {
        const a = actBy.get(d);
        days.push({ date: d, kcal: kcalBy.get(d) ?? 0, steps: a?.steps ?? 0, waterMl: a?.waterMl ?? 0, weightKg: weightBy.get(d) ?? null });
      }
      return { days };
    },
  };
}

export type NutritionService = ReturnType<typeof createNutritionService>;
