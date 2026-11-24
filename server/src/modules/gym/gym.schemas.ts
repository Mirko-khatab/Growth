import { z } from 'zod';
import { IdSchema } from '../../core/ids';

const Muscle = z.enum(['chest', 'back', 'shoulders', 'legs', 'arms', 'core', 'full_body', 'cardio']);
const Metric = z.enum(['weight_reps', 'reps', 'duration']);

export const ExercisesQuery = z.object({ muscle: Muscle.optional() });

export const CreateExerciseBody = z.object({
  id: IdSchema.optional(),
  name: z.string().trim().min(1).max(80),
  muscle: Muscle,
  metric: Metric.default('weight_reps'),
});

const PlannedExercise = z
  .object({
    id: IdSchema.optional(),
    exerciseId: IdSchema,
    sets: z.number().int().min(1).max(10),
    repMin: z.number().int().min(1).max(100),
    repMax: z.number().int().min(1).max(100),
    restSeconds: z.number().int().min(0).max(900).nullable().optional(),
    incrementKg: z.number().min(0).max(50).nullable().optional(),
    notes: z.string().trim().max(300).nullable().optional(),
  })
  .refine((e) => e.repMax >= e.repMin, { message: 'repMax must be ≥ repMin', path: ['repMax'] });

const ProgramDayInput = z.object({
  id: IdSchema.optional(),
  name: z.string().trim().min(1).max(60),
  exercises: z.array(PlannedExercise).max(30),
});

/** The whole plan in one body — create, or replace on PUT (day ids are kept so session history stays linked). */
export const ProgramBody = z.object({
  id: IdSchema.optional(),
  name: z.string().trim().min(1).max(80),
  notes: z.string().trim().max(1000).nullable().optional(),
  active: z.boolean().optional(),
  days: z.array(ProgramDayInput).min(1).max(14),
});

export const StartSessionBody = z.object({
  id: IdSchema.optional(),
  programDayId: IdSchema.nullable().optional(),
  name: z.string().trim().min(1).max(80).optional(),
  startedAt: z.coerce.date().optional(),
});

export const UpdateSessionBody = z.object({
  name: z.string().trim().min(1).max(80).optional(),
  notes: z.string().trim().max(1000).nullable().optional(),
  /** true stamps endedAt = now */
  finish: z.boolean().optional(),
});

export const SetBody = z
  .object({
    exerciseId: IdSchema,
    setIndex: z.number().int().min(0).max(99),
    weightKg: z.number().min(0).max(1000).multipleOf(0.25).nullable().optional(),
    reps: z.number().int().min(0).max(500).nullable().optional(),
    durationSec: z.number().int().min(0).max(36000).nullable().optional(),
    rpe: z.number().min(1).max(10).multipleOf(0.5).nullable().optional(),
    isWarmup: z.boolean().default(false),
  })
  .refine((s) => s.reps != null || s.durationSec != null, { message: 'Log reps or a duration', path: ['reps'] });

export const PageQuery = z.object({
  cursor: z.string().max(200).optional(),
  limit: z.coerce.number().int().min(1).max(50).default(20),
});
export const HistoryQuery = z.object({ limit: z.coerce.number().int().min(1).max(100).default(20) });

export const IdParams = z.object({ id: IdSchema });
export const SetParams = z.object({ id: IdSchema, setId: IdSchema });

export type ProgramInput = z.infer<typeof ProgramBody>;
export type SetInput = z.infer<typeof SetBody>;
export type StartSessionInput = z.infer<typeof StartSessionBody>;
export type UpdateSessionInput = z.infer<typeof UpdateSessionBody>;
