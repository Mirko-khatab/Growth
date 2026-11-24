import type { Prisma } from '@prisma/client';
import { db, type Db } from '../../core/db';

export function createNutritionRepository(prisma: Db = db) {
  return {
    // ─────────── foods ───────────
    listFoods: (userId: string) =>
      prisma.food.findMany({
        where: { deletedAt: null, OR: [{ userId: null }, { userId }] },
        orderBy: [{ userId: 'desc' }, { createdAt: 'asc' }], // custom foods first
      }),

    findFood: (userId: string, id: string) =>
      prisma.food.findFirst({ where: { id, deletedAt: null, OR: [{ userId: null }, { userId }] } }),

    /** Batch lookup — one query however many foods a plan uses. */
    countFoods: (userId: string, ids: string[]) =>
      prisma.food.count({ where: { id: { in: ids }, deletedAt: null, OR: [{ userId: null }, { userId }] } }),

    createFood: (data: Prisma.FoodUncheckedCreateInput) => prisma.food.create({ data }),

    softDeleteFood: async (userId: string, id: string): Promise<number> =>
      (await prisma.food.updateMany({ where: { id, userId, deletedAt: null }, data: { deletedAt: new Date() } })).count,

    // ─────────── food log ───────────
    logsForDay: (userId: string, date: Date) =>
      prisma.foodLog.findMany({ where: { userId, date, deletedAt: null }, orderBy: { createdAt: 'asc' } }),

    findLog: (userId: string, id: string) => prisma.foodLog.findFirst({ where: { id, userId, deletedAt: null } }),

    createLog: (data: Prisma.FoodLogUncheckedCreateInput) => prisma.foodLog.create({ data }),

    createLogs: async (data: Prisma.FoodLogCreateManyInput[]): Promise<void> => {
      if (data.length) await prisma.foodLog.createMany({ data });
    },

    updateLog: (id: string, data: Prisma.FoodLogUncheckedUpdateInput) => prisma.foodLog.update({ where: { id }, data }),

    softDeleteLog: async (id: string): Promise<void> => {
      await prisma.foodLog.update({ where: { id }, data: { deletedAt: new Date() } });
    },

    /** Which plan items were already logged that day — makes "log my plan" idempotent. */
    appliedPlanItems: async (userId: string, date: Date): Promise<Set<string>> =>
      new Set(
        (
          await prisma.foodLog.findMany({
            where: { userId, date, deletedAt: null, planItemId: { not: null } },
            select: { planItemId: true },
          })
        ).map((r) => r.planItemId!),
      ),

    // ─────────── targets & plan ───────────
    target: (userId: string) => prisma.nutritionTarget.findUnique({ where: { userId } }),

    upsertTarget: (userId: string, data: Omit<Prisma.NutritionTargetUncheckedCreateInput, 'userId'>) =>
      prisma.nutritionTarget.upsert({ where: { userId }, create: { userId, ...data }, update: data }),

    plan: (userId: string) =>
      prisma.mealPlanItem.findMany({ where: { userId }, orderBy: [{ meal: 'asc' }, { sortOrder: 'asc' }], include: { food: true } }),

    replacePlan: async (userId: string, items: Prisma.MealPlanItemCreateManyInput[]): Promise<void> => {
      await prisma.$transaction([
        prisma.mealPlanItem.deleteMany({ where: { userId } }),
        prisma.mealPlanItem.createMany({ data: items }),
      ]);
    },

    // ─────────── activity ───────────
    activity: (userId: string, date: Date) => prisma.dailyActivity.findUnique({ where: { userId_date: { userId, date } } }),

    upsertActivity: (id: string, userId: string, date: Date, data: { steps?: number; activeKcal?: number; waterMl?: number }) =>
      prisma.dailyActivity.upsert({ where: { userId_date: { userId, date } }, create: { id, userId, date, ...data }, update: data }),

    /** Atomic increment, so quick taps on "+250 ml" never lose an update. */
    addWater: async (id: string, userId: string, date: Date, ml: number) => {
      const row = await prisma.dailyActivity.upsert({
        where: { userId_date: { userId, date } },
        create: { id, userId, date, waterMl: Math.max(0, ml) },
        update: { waterMl: { increment: ml } },
      });
      return row.waterMl >= 0 ? row : prisma.dailyActivity.update({ where: { id: row.id }, data: { waterMl: 0 } });
    },

    // ─────────── body weight ───────────
    weights: (userId: string, from: Date, to: Date) =>
      prisma.bodyMetric.findMany({ where: { userId, date: { gte: from, lte: to } }, orderBy: { date: 'asc' } }),

    latestWeight: (userId: string, onOrBefore: Date) =>
      prisma.bodyMetric.findFirst({ where: { userId, date: { lte: onOrBefore } }, orderBy: { date: 'desc' } }),

    upsertWeight: (id: string, userId: string, date: Date, weightKg: number, bodyFatPct: number | null) =>
      prisma.bodyMetric.upsert({
        where: { userId_date: { userId, date } },
        create: { id, userId, date, weightKg, bodyFatPct },
        update: { weightKg, bodyFatPct },
      }),

    deleteWeight: async (userId: string, date: Date): Promise<void> => {
      await prisma.bodyMetric.deleteMany({ where: { userId, date } });
    },

    // ─────────── summary ───────────
    kcalByDate: (userId: string, from: Date, to: Date) =>
      prisma.foodLog.groupBy({
        by: ['date'],
        where: { userId, deletedAt: null, date: { gte: from, lte: to } },
        _sum: { kcal: true },
      }),

    activities: (userId: string, from: Date, to: Date) =>
      prisma.dailyActivity.findMany({ where: { userId, date: { gte: from, lte: to } } }),
  };
}

export type NutritionRepository = ReturnType<typeof createNutritionRepository>;
