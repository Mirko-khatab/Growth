import { z } from 'zod';
import { LocalDateSchema, TimeOfDaySchema, rangeQuery } from '../../core/dates';
import { IdSchema } from '../../core/ids';
import { SUPPORTED_CURRENCIES } from '../../core/money';

export const ScheduleSchema = z.discriminatedUnion('type', [
  z.object({ type: z.literal('daily') }),
  z.object({
    type: z.literal('weekdays'),
    days: z
      .array(z.number().int().min(1).max(7))
      .min(1)
      .max(7)
      .transform((d) => [...new Set(d)].sort()),
  }),
  z.object({ type: z.literal('weekly'), timesPerWeek: z.number().int().min(1).max(7) }),
]);

/** Decimal string so no precision is lost: { amount: "2.50", currency: "USD" } */
export const MoneyInputSchema = z.object({
  amount: z.string().regex(/^\d{1,12}(\.\d{1,2})?$/, 'Expected a positive decimal amount'),
  currency: z.enum(SUPPORTED_CURRENCIES),
});

export const CreateHabitBody = z.object({
  id: IdSchema.optional(),
  kind: z.enum(['build', 'quit']),
  name: z.string().trim().min(1).max(120),
  icon: z.string().max(48).default('spark'),
  color: z
    .string()
    .regex(/^#[0-9A-Fa-f]{6}$/)
    .default('#46BEBC'),
  schedule: ScheduleSchema.default({ type: 'daily' }),
  /** defaults to now */
  startedAt: z.coerce.date().optional(),
  costPerDay: MoneyInputSchema.nullable().optional(),
  minutesPerDay: z.number().int().min(0).max(1440).nullable().optional(),
  why: z.string().trim().max(500).nullable().optional(),
  reminderTimes: z.array(TimeOfDaySchema).max(5).default([]),
});

// .partial() skips defaults for omitted fields, so PATCH only touches what was sent
export const UpdateHabitBody = CreateHabitBody.omit({ id: true, kind: true })
  .partial()
  .extend({ archived: z.boolean().optional(), sortOrder: z.number().int().min(0).optional() });

export const ListHabitsQuery = z.object({
  archived: z
    .enum(['true', 'false'])
    .default('false')
    .transform((v) => v === 'true'),
});

export const HabitParams = z.object({ id: IdSchema });
export const LogParams = z.object({ id: IdSchema, date: LocalDateSchema });

export const SetLogBody = z.object({
  status: z.enum(['done', 'skipped']).default('done'),
  note: z.string().trim().max(500).nullable().optional(),
});

export const CalendarQuery = rangeQuery(400);

export const CreateRelapseBody = z.object({
  id: IdSchema.optional(),
  occurredAt: z.coerce.date().optional(),
  reasonId: IdSchema.nullable().optional(),
  trigger: z.string().trim().max(255).nullable().optional(),
  mood: z.number().int().min(1).max(5).nullable().optional(),
  note: z.string().trim().max(2000).nullable().optional(),
});

export const ListRelapsesQuery = z.object({
  limit: z.coerce.number().int().min(1).max(100).default(30),
  before: z.coerce.date().optional(),
});

export const RelapseParams = z.object({ id: IdSchema, relapseId: IdSchema });

export const CreateReasonBody = z.object({
  id: IdSchema.optional(),
  name: z.string().trim().min(1).max(80),
  icon: z.string().max(48).default('other'),
});

export type CreateHabitInput = z.infer<typeof CreateHabitBody>;
export type UpdateHabitInput = z.infer<typeof UpdateHabitBody>;
export type CreateRelapseInput = z.infer<typeof CreateRelapseBody>;
export type ScheduleInput = z.infer<typeof ScheduleSchema>;
