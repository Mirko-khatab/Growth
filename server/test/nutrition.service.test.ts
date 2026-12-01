import { LIMITED_GRANTS } from './fakes';
import { Prisma, type Food, type FoodLog } from '@prisma/client';
import { describe, expect, it } from 'vitest';
import type { EntitlementsService } from '../src/entitlements/entitlements.service';
import { PLAN_MATRIX } from '../src/entitlements/features';
import type { NutritionRepository } from '../src/modules/nutrition/nutrition.repository';
import { createNutritionService } from '../src/modules/nutrition/nutrition.service';

const USER = '0193c3a0-0000-7000-8000-000000000001';
const SAMOON = '0193c3a0-0000-7000-8000-0000000000c1';
const EGG = '0193c3a0-0000-7000-8000-0000000000c2';
const NOW = new Date('2026-11-26T09:00:00Z');
const dec = (v: number) => new Prisma.Decimal(v);

const foods: Food[] = [
  { id: SAMOON, userId: null, key: 'samoon', labels: { en: 'Samoon bread', ar: 'صمون' }, name: null, serving: { en: '1 samoon' }, kcal: dec(270), proteinG: dec(9), carbsG: dec(55), fatG: dec(1.5), createdAt: NOW, deletedAt: null },
  { id: EGG, userId: null, key: 'egg', labels: { en: 'Egg' }, name: null, serving: { en: '1 egg' }, kcal: dec(78), proteinG: dec(6.3), carbsG: dec(0.6), fatG: dec(5.3), createdAt: NOW, deletedAt: null },
];

function fakeRepo() {
  const logs: FoodLog[] = [];
  const plan = [
    { id: 'p1', userId: USER, meal: 'breakfast' as const, foodId: SAMOON, servings: dec(1), sortOrder: 0, food: foods[0]! },
    { id: 'p2', userId: USER, meal: 'breakfast' as const, foodId: EGG, servings: dec(2), sortOrder: 1, food: foods[1]! },
  ];
  const toRow = (d: Record<string, unknown>): FoodLog =>
    ({
      planItemId: null,
      foodId: null,
      createdAt: NOW,
      deletedAt: null,
      ...d,
      servings: dec(d.servings as number),
      kcal: dec(d.kcal as number),
      proteinG: dec(d.proteinG as number),
      carbsG: dec(d.carbsG as number),
      fatG: dec(d.fatG as number),
    }) as FoodLog;

  const repo = {
    findFood: async (_u: string, id: string) => foods.find((f) => f.id === id) ?? null,
    logsForDay: async (_u: string, date: Date) => logs.filter((l) => +l.date === +date && !l.deletedAt),
    findLog: async (_u: string, id: string) => logs.find((l) => l.id === id && !l.deletedAt) ?? null,
    createLog: async (d: Record<string, unknown>) => {
      const row = toRow(d);
      logs.push(row);
      return row;
    },
    createLogs: async (rows: Record<string, unknown>[]) => {
      logs.push(...rows.map(toRow));
    },
    updateLog: async (id: string, d: Record<string, unknown>) => {
      const i = logs.findIndex((l) => l.id === id);
      logs[i] = toRow({ ...logs[i], ...d, servings: Number(d.servings) });
      return logs[i]!;
    },
    appliedPlanItems: async (_u: string, date: Date) =>
      new Set(logs.filter((l) => +l.date === +date && l.planItemId).map((l) => l.planItemId!)),
    plan: async () => plan,
    target: async () => ({ userId: USER, kcal: 2000, proteinG: 150, carbsG: 200, fatG: 60, waterMl: 3000, steps: 10000 }),
    activity: async () => ({ id: 'a', userId: USER, date: NOW, steps: 6000, activeKcal: 300, waterMl: 1000 }),
    latestWeight: async () => null,
  };
  return { repo: repo as unknown as NutritionRepository, logs };
}

function setup(plan = PLAN_MATRIX.pro.grants) {
  const fake = fakeRepo();
  const service = createNutritionService({
    repo: fake.repo,
    entitlements: { forUser: async () => ({ planId: 'x', entitlements: plan }) } as unknown as EntitlementsService,
  });
  return { service, ...fake };
}

describe('nutrition service', () => {
  it('logs foods scaled by servings and totals the day against targets + activity', async () => {
    const { service } = setup();
    await service.log(USER, { date: '2026-11-26', meal: 'breakfast', foodId: SAMOON, servings: 1.5 }, 'en');
    await service.log(USER, { date: '2026-11-26', meal: 'lunch', quick: { name: 'Kebab plate', kcal: 700, proteinG: 40, carbsG: 30, fatG: 45 }, servings: 1 }, 'en');

    const day = await service.day(USER, '2026-11-26');
    expect(day.meals.breakfast).toEqual([
      expect.objectContaining({ name: 'Samoon bread', servings: 1.5, kcal: 405, proteinG: 13.5 }),
    ]);
    expect(day.totals).toEqual({ kcal: 1105, proteinG: 53.5, carbsG: 112.5, fatG: 47.3 });
    expect(day.remainingKcal).toBe(2000 - 1105 + 300);
    expect(day.split).not.toBeNull();
  });

  it('hides protein / carbs / fat on the free plan but keeps calories', async () => {
    const { service } = setup(LIMITED_GRANTS);
    await service.log(USER, { date: '2026-11-26', meal: 'breakfast', foodId: EGG, servings: 2 }, 'en');
    const day = await service.day(USER, '2026-11-26');
    expect(day.macrosLocked).toBe(true);
    expect(day.totals).toEqual({ kcal: 156, proteinG: null, carbsG: null, fatG: null });
    expect(day.targets.proteinG).toBeNull();
    expect(day.meals.breakfast![0]).toMatchObject({ kcal: 156, proteinG: null });
  });

  it('applies the meal plan once, however many times it is tapped', async () => {
    const { service, logs } = setup();
    await service.applyPlan(USER, '2026-11-26', 'en');
    const again = await service.applyPlan(USER, '2026-11-26', 'en');
    expect(logs).toHaveLength(2);
    expect(again.totals.kcal).toBe(270 + 156);
    // another day gets its own copy
    await service.applyPlan(USER, '2026-11-27', 'en');
    expect(logs).toHaveLength(4);
  });

  it('rescales an entry when servings change', async () => {
    const { service } = setup();
    const entry = await service.log(USER, { date: '2026-11-26', meal: 'snack', foodId: EGG, servings: 1 }, 'en');
    const updated = await service.updateLog(USER, entry.id, { servings: 3 });
    expect(updated).toMatchObject({ servings: 3, kcal: 234, proteinG: 18.9 });
  });

  it('rejects unknown foods', async () => {
    const { service } = setup();
    await expect(
      service.log(USER, { date: '2026-11-26', meal: 'snack', foodId: '0193c3a0-0000-7000-8000-0000000000ff', servings: 1 }, 'en'),
    ).rejects.toMatchObject({ code: 'NOT_FOUND' });
  });
});
