import { z } from 'zod';
import { LocalDateSchema } from '../../core/dates';
import { IdSchema } from '../../core/ids';
import { TASK_CATEGORIES } from '../tasks/tasks.domain';

const Amount = z.number().finite().min(-1e11).max(1e11);

const GoalFields = z.object({
  title: z.string().trim().min(1).max(160),
  description: z.string().trim().max(1000).nullable().optional(),
  category: z.enum(TASK_CATEGORIES).default('personal'),
  type: z.enum(['increment', 'absolute', 'milestones']),
  startValue: Amount.nullable().optional(),
  targetValue: Amount.nullable().optional(),
  unit: z.string().trim().max(24).nullable().optional(),
  deadline: LocalDateSchema.nullable().optional(),
  icon: z.string().max(48).default('flag'),
  color: z
    .string()
    .regex(/^#[0-9A-Fa-f]{6}$/)
    .default('#46BEBC'),
});

export const CreateGoalBody = GoalFields.extend({ id: IdSchema.optional() }).superRefine((g, ctx) => {
  if (g.type !== 'milestones' && (g.targetValue === null || g.targetValue === undefined)) {
    ctx.addIssue({ code: z.ZodIssueCode.custom, path: ['targetValue'], message: 'Numeric goals need a target' });
  }
});

// type can't change after creation: progress history would no longer make sense
export const UpdateGoalBody = GoalFields.omit({ type: true })
  .partial()
  .extend({ status: z.enum(['active', 'completed', 'archived']).optional() });

export const ListGoalsQuery = z.object({ status: z.enum(['active', 'completed', 'archived']).default('active') });

export const GoalParams = z.object({ id: IdSchema });
export const EntryParams = z.object({ id: IdSchema, entryId: IdSchema });

export const CreateEntryBody = z.object({
  id: IdSchema.optional(),
  date: LocalDateSchema.optional(),
  value: Amount,
  note: z.string().trim().max(500).nullable().optional(),
});

export type CreateGoalInput = z.infer<typeof CreateGoalBody>;
export type UpdateGoalInput = z.infer<typeof UpdateGoalBody>;
export type CreateEntryInput = z.infer<typeof CreateEntryBody>;
