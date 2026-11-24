import { z } from 'zod';
import { LocalDateSchema, TimeOfDaySchema, rangeQuery } from '../../core/dates';
import { IdSchema } from '../../core/ids';
import { TASK_CATEGORIES } from './tasks.domain';

export const RecurrenceSchema = z.discriminatedUnion('type', [
  z.object({ type: z.literal('none') }),
  z.object({ type: z.literal('daily') }),
  z.object({
    type: z.literal('weekdays'),
    days: z
      .array(z.number().int().min(1).max(7))
      .min(1)
      .max(7)
      .transform((d) => [...new Set(d)].sort()),
  }),
  z.object({ type: z.literal('monthly') }),
]);

const TaskFields = z.object({
  title: z.string().trim().min(1).max(200),
  notes: z.string().trim().max(5000).nullable().optional(),
  category: z.enum(TASK_CATEGORIES).default('personal'),
  priority: z.enum(['low', 'medium', 'high']).default('medium'),
  dueDate: LocalDateSchema.nullable().optional(),
  dueTime: TimeOfDaySchema.nullable().optional(),
  recurrence: RecurrenceSchema.default({ type: 'none' }),
  endDate: LocalDateSchema.nullable().optional(),
  goalId: IdSchema.nullable().optional(),
  sortOrder: z.number().int().min(0).optional(),
});

export const CreateTaskBody = TaskFields.extend({ id: IdSchema.optional() });

/** Timing rules are checked on the merged result in the service (they span several fields). */
export const UpdateTaskBody = TaskFields.partial();

export const DayQuery = z.object({ date: LocalDateSchema });
export const SummaryQuery = rangeQuery(92);
export const TaskParams = z.object({ id: IdSchema });
export const CompletionParams = z.object({ id: IdSchema, date: LocalDateSchema });

export type CreateTaskInput = z.infer<typeof CreateTaskBody>;
export type UpdateTaskInput = z.infer<typeof UpdateTaskBody>;
export type RecurrenceInput = z.infer<typeof RecurrenceSchema>;
