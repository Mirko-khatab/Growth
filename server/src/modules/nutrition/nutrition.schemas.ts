import { z } from 'zod';
import { LocalDateSchema, rangeQuery } from '../../core/dates';
import { IdSchema } from '../../core/ids';

export const MealSchema = z.enum(['breakfast', 'lunch', 'dinner', 'snack']);
const Servings = z.number().positive().max(50).multipleOf(0.01);
const Grams = z.number().min(0).max(1000);

export const DayQuery = z.object({ date: LocalDateSchema });
export const DateParams = z.object({ date: LocalDateSchema });
export const IdParams = z.object({ id: IdSchema });
export const SummaryQuery = rangeQuery(92);
export const WeightQuery = rangeQuery(731);

export const CreateFoodBody = z.object({
  id: IdSchema.optional(),
  name: z.string().trim().min(1).max(100),
  serving: z.string().trim().min(1).max(60),
  kcal: z.number().min(0).max(5000),
  proteinG: Grams.default(0),
  carbsG: Grams.default(0),
  fatG: Grams.default(0),
});

/** Log a library food, or a quick entry with just a name and numbers. */
export const LogBody = z
  .object({
    id: IdSchema.optional(),
    date: LocalDateSchema,
    meal: MealSchema,
    servings: Servings.default(1),
    foodId: IdSchema.optional(),
    quick: z
      .object({
        name: z.string().trim().min(1).max(100),
        kcal: z.number().min(0).max(10000),
        proteinG: Grams.default(0),
        carbsG: Grams.default(0),
        fatG: Grams.default(0),
      })
      .optional(),
  })
  .refine((b) => Boolean(b.foodId) !== Boolean(b.quick), { message: 'Give either foodId or quick', path: ['foodId'] });

export const UpdateLogBody = z.object({ servings: Servings.optional(), meal: MealSchema.optional() });

export const TargetsBody = z.object({
  kcal: z.number().int().min(800).max(10000),
  proteinG: z.number().int().min(0).max(600).nullable().optional(),
  carbsG: z.number().int().min(0).max(1500).nullable().optional(),
  fatG: z.number().int().min(0).max(600).nullable().optional(),
  waterMl: z.number().int().min(0).max(10000),
  steps: z.number().int().min(0).max(100000),
});

export const PlanBody = z.object({
  items: z
    .array(z.object({ meal: MealSchema, foodId: IdSchema, servings: Servings }))
    .max(60),
});

export const ApplyPlanBody = z.object({ date: LocalDateSchema });

export const ActivityBody = z
  .object({
    steps: z.number().int().min(0).max(200000).optional(),
    activeKcal: z.number().int().min(0).max(20000).optional(),
    waterMl: z.number().int().min(0).max(20000).optional(),
  })
  .refine((b) => Object.values(b).some((v) => v !== undefined), { message: 'Nothing to save' });

export const WaterBody = z.object({ ml: z.number().int().min(-2000).max(5000) });

export const WeightBody = z.object({
  weightKg: z.number().min(20).max(400).multipleOf(0.05),
  bodyFatPct: z.number().min(2).max(70).multipleOf(0.1).nullable().optional(),
});

export type LogInput = z.infer<typeof LogBody>;
export type TargetsInput = z.infer<typeof TargetsBody>;
export type ActivityInput = z.infer<typeof ActivityBody>;
export type CreateFoodInput = z.infer<typeof CreateFoodBody>;
