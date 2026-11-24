import { Router } from 'express';
import { z } from 'zod';
import { LocalDateSchema, addDays, localDateOf, localToDbDate } from '../../core/dates';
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

/** /v1/reports — basic numbers are free; time-of-day patterns, trends and triggers need reports.advanced. */
export function reportsRoutes(reports: ReportsService, entitlements: EntitlementsService): Router {
  const router = Router();
  router.use(requireAuth);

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
