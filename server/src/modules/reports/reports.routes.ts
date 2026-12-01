import { Router } from 'express';
import { z } from 'zod';
import {
  LocalDateSchema,
  addDays,
  dbDateToLocal,
  localDateOf,
  localToDbDate,
  rangeQuery,
  type LocalDate,
} from '../../core/dates';
import { db, type Db } from '../../core/db';
import { buildMedicationReport } from './medication-report';
import { handle, ok } from '../../core/http';
import { IdSchema } from '../../core/ids';
import type { Locale } from '../../core/locale';
import { loadEntitlements, type EntitlementsService } from '../../entitlements/entitlements.service';
import { isEnabled } from '../../entitlements/resolve';
import { currentUserId, requireAuth } from '../auth/auth.middleware';
import { reasonLabel } from '../habits/habits.dto';
import type { HabitsRepository } from '../habits/habits.repository';
import type { UsersRepository } from '../users/users.repository';
import { buildRelapseReport, type ReasonInfo } from './relapse-report';

const RelapseReportQuery = z.object({
  habitId: IdSchema.optional(),
  from: LocalDateSchema.optional(),
  to: LocalDateSchema.optional(),
});

export function createReportsService(deps: { habits: HabitsRepository; users: UsersRepository }) {
  return {
    /** "Why and when do I slip?" — `from`/`to` are inclusive local dates. */
    async relapses(userId: string, q: z.infer<typeof RelapseReportQuery>, locale: Locale) {
      const { timezone } = await deps.users.settings(userId);
      // widen the UTC window by a day each side, then filter precisely on the local date
      const rows = await deps.habits.relapsesForReport(userId, {
        habitId: q.habitId,
        from: q.from ? localToDbDate(addDays(q.from, -1)) : undefined,
        to: q.to ? localToDbDate(addDays(q.to, 2)) : undefined,
      });
      const inRange = rows.filter((r) => {
        const d = localDateOf(r.occurredAt, timezone);
        return (!q.from || d >= q.from) && (!q.to || d <= q.to);
      });
      const reasons = new Map<string, ReasonInfo>(
        (await deps.habits.listReasons(userId)).map((r) => [r.id, { label: reasonLabel(r, locale), icon: r.icon }]),
      );
      return buildRelapseReport(inRange, reasons, timezone);
    },
  };
}

export type ReportsService = ReturnType<typeof createReportsService>;

const MedicationReportQuery = rangeQuery(92);

/** The user's local wall-clock "HH:mm". */
function localTimeOf(instant: Date, timeZone: string): string {
  const parts = new Intl.DateTimeFormat('en-GB', { timeZone, hour: '2-digit', minute: '2-digit', hourCycle: 'h23' })
    .formatToParts(instant);
  const get = (t: string) => parts.find((p) => p.type === t)?.value ?? '00';
  return `${get('hour')}:${get('minute')}`;
}

/** Medication adherence from the synced medications / dose logs. */
export function createMedicationReportService(deps: { users: UsersRepository; prisma?: Db; now?: () => Date }) {
  const { users, prisma = db, now = () => new Date() } = deps;
  return {
    async report(userId: string, from: LocalDate, to: LocalDate) {
      const { timezone } = await users.settings(userId);
      const at = now();
      const [meds, logs] = await Promise.all([
        prisma.medication.findMany({ where: { userId, deletedAt: null } }),
        prisma.medicationLog.findMany({
          where: { userId, date: { gte: localToDbDate(from), lte: localToDbDate(to) } },
        }),
      ]);
      return buildMedicationReport(
        meds.map((m) => ({
          id: m.id,
          name: m.name,
          dose: m.dose,
          times: (m.times as string[] | null) ?? [],
          days: (m.days as number[] | null) ?? [],
          startDate: dbDateToLocal(m.startDate),
          endDate: m.endDate ? dbDateToLocal(m.endDate) : null,
          stoppedAfter: m.archived ? localDateOf(m.updatedAt, timezone) : null,
        })),
        logs.map((l) => ({
          medicationId: l.medicationId,
          date: dbDateToLocal(l.date),
          time: l.time,
          status: l.status === 'skipped' ? 'skipped' : 'taken',
        })),
        { from, to },
        { today: localDateOf(at, timezone), time: localTimeOf(at, timezone) },
      );
    },
  };
}

export type MedicationReportService = ReturnType<typeof createMedicationReportService>;

/** /v1/reports — basic numbers are free; time-of-day patterns, trends and triggers need reports.advanced. */
export function reportsRoutes(
  reports: ReportsService,
  entitlements: EntitlementsService,
  medications?: MedicationReportService,
): Router {
  const router = Router();
  router.use(requireAuth);

  if (medications) {
    router.get(
      '/medications',
      handle({ query: MedicationReportQuery }, async (req, res) => {
        ok(res, await medications.report(currentUserId(req), req.valid.query.from, req.valid.query.to));
      }),
    );
  }

  router.get(
    '/relapses',
    handle({ query: RelapseReportQuery }, async (req, res) => {
      const report = await reports.relapses(currentUserId(req), req.valid.query, req.locale);
      const unlocked = isEnabled(await loadEntitlements(req, entitlements), 'reports.advanced');
      ok(res, { ...report, advanced: unlocked ? report.advanced : null, advancedLocked: !unlocked });
    }),
  );

  return router;
}
