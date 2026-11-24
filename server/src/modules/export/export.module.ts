/**
 * CSV export (Pro): transactions, habits, workouts, food — any range up to a year.
 * Names are written in the user's language; numbers stay machine-readable.
 */
import { Router } from 'express';
import { z } from 'zod';
import { dbDateToLocal, localToDbDate, rangeQuery, type LocalDate } from '../../core/dates';
import { db, type Db } from '../../core/db';
import { handle } from '../../core/http';
import { translate, type Locale, type Translations } from '../../core/locale';
import { fromMinor, isCurrency } from '../../core/money';
import { requireFeature, type EntitlementsService } from '../../entitlements/entitlements.service';
import { currentUserId, requireAuth } from '../auth/auth.middleware';
import { categoryLabel } from '../finance/finance.dto';
import { reasonLabel } from '../habits/habits.dto';
import { toCsv } from '../reviews/review.domain';

export const EXPORT_TYPES = ['transactions', 'habits', 'workouts', 'food'] as const;
export type ExportType = (typeof EXPORT_TYPES)[number];

const label = (name: string | null, labels: unknown, locale: Locale) => name ?? translate((labels as Translations | null) ?? {}, locale);
const num = (d: { toNumber(): number } | null) => (d === null ? null : d.toNumber());

export function createExportService(prisma: Db = db) {
  const builders: Record<ExportType, (userId: string, from: Date, to: Date, locale: Locale) => Promise<string>> = {
    async transactions(userId, from, to, locale) {
      const rows = await prisma.transaction.findMany({
        where: { userId, deletedAt: null, date: { gte: from, lte: to } },
        orderBy: { occurredAt: 'asc' },
        include: { wallet: { select: { name: true } }, category: true },
      });
      return toCsv(
        ['date', 'time', 'wallet', 'type', 'category', 'amount', 'currency', 'note'],
        rows.map((t) => [
          dbDateToLocal(t.date),
          t.occurredAt.toISOString(),
          t.wallet.name,
          t.type,
          t.category ? categoryLabel(t.category, locale) : null,
          isCurrency(t.currency) ? fromMinor(t.amountMinor, t.currency) : t.amountMinor.toString(),
          t.currency,
          t.note,
        ]),
      );
    },

    async habits(userId, from, to, locale) {
      const [logs, relapses] = await Promise.all([
        prisma.habitLog.findMany({
          where: { userId, date: { gte: from, lte: to }, habit: { deletedAt: null } },
          include: { habit: { select: { name: true, kind: true } } },
        }),
        prisma.relapse.findMany({
          where: { userId, deletedAt: null, occurredAt: { gte: from, lt: new Date(to.getTime() + 86_400_000) }, habit: { deletedAt: null } },
          include: { habit: { select: { name: true, kind: true } }, reason: true },
        }),
      ]);
      const rows = [
        ...logs.map((l) => [dbDateToLocal(l.date), l.habit.name, l.habit.kind, l.status, null, null, null, l.note]),
        ...relapses.map((r) => [
          r.occurredAt.toISOString().slice(0, 10),
          r.habit.name,
          r.habit.kind,
          'relapse',
          r.reason ? reasonLabel(r.reason, locale) : null,
          r.trigger,
          r.mood,
          r.note,
        ]),
      ].sort((a, b) => String(a[0]).localeCompare(String(b[0])));
      return toCsv(['date', 'habit', 'kind', 'event', 'reason', 'trigger', 'mood', 'note'], rows);
    },

    async workouts(userId, from, to, locale) {
      const sets = await prisma.workoutSet.findMany({
        where: { userId, deletedAt: null, session: { deletedAt: null, date: { gte: from, lte: to } } },
        orderBy: [{ completedAt: 'asc' }],
        include: { session: { select: { name: true, date: true } }, exercise: true },
      });
      return toCsv(
        ['date', 'workout', 'exercise', 'set', 'weight_kg', 'reps', 'duration_sec', 'warmup', 'e1rm_kg'],
        sets.map((s) => [
          dbDateToLocal(s.session.date),
          s.session.name,
          label(s.exercise.name, s.exercise.labels, locale),
          s.setIndex + 1,
          num(s.weightKg),
          s.reps,
          s.durationSec,
          s.isWarmup ? 'yes' : 'no',
          num(s.e1rmKg),
        ]),
      );
    },

    async food(userId, from, to) {
      const logs = await prisma.foodLog.findMany({
        where: { userId, deletedAt: null, date: { gte: from, lte: to } },
        orderBy: [{ date: 'asc' }, { createdAt: 'asc' }],
      });
      return toCsv(
        ['date', 'meal', 'food', 'servings', 'kcal', 'protein_g', 'carbs_g', 'fat_g'],
        logs.map((l) => [dbDateToLocal(l.date), l.meal, l.name, num(l.servings), num(l.kcal), num(l.proteinG), num(l.carbsG), num(l.fatG)]),
      );
    },
  };

  return {
    csv: (type: ExportType, userId: string, from: LocalDate, to: LocalDate, locale: Locale) =>
      builders[type](userId, localToDbDate(from), localToDbDate(to), locale),
  };
}

export type ExportService = ReturnType<typeof createExportService>;

/** /v1/export/:type?from&to → text/csv (Pro). */
export function exportRoutes(exporter: ExportService, entitlements: EntitlementsService): Router {
  const router = Router();
  router.use(requireAuth, requireFeature('export.data', entitlements));

  router.get(
    '/:type',
    handle({ params: z.object({ type: z.enum(EXPORT_TYPES) }), query: rangeQuery(366) }, async (req, res) => {
      const { type } = req.valid.params;
      const { from, to } = req.valid.query;
      const csv = await exporter.csv(type, currentUserId(req), from, to, req.locale);
      res
        .status(200)
        .type('text/csv; charset=utf-8')
        .attachment(`growth-${type}-${from}-to-${to}.csv`)
        .send(csv);
    }),
  );

  return router;
}
