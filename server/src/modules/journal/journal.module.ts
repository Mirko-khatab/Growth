/**
 * Daily reflection: one entry per local day (mood, wins, what to improve, free note).
 * Small enough to keep repository, service and routes together.
 */
import type { JournalEntry } from '@prisma/client';
import { Router } from 'express';
import { z } from 'zod';
import { LocalDateSchema, dbDateToLocal, localToDbDate, rangeQuery, type LocalDate } from '../../core/dates';
import { db, type Db } from '../../core/db';
import { AppError } from '../../core/errors';
import { handle, ok } from '../../core/http';
import { newId } from '../../core/ids';
import { currentUserId, requireAuth } from '../auth/auth.middleware';

const Text = z.string().trim().max(5000).nullable().optional();

export const JournalBody = z
  .object({ mood: z.number().int().min(1).max(5).nullable().optional(), wins: Text, improve: Text, note: Text })
  .refine((b) => Object.values(b).some((v) => v !== undefined), { message: 'Nothing to save' });

const DateParams = z.object({ date: LocalDateSchema });
const RangeQuery = rangeQuery(366);

const toDto = (e: JournalEntry) => ({
  date: dbDateToLocal(e.date),
  mood: e.mood,
  wins: e.wins,
  improve: e.improve,
  note: e.note,
  updatedAt: e.updatedAt.toISOString(),
});

export function createJournalService(prisma: Db = db) {
  const key = (userId: string, date: LocalDate) => ({ userId_date: { userId, date: localToDbDate(date) } });

  return {
    async list(userId: string, from: LocalDate, to: LocalDate) {
      const rows = await prisma.journalEntry.findMany({
        where: { userId, date: { gte: localToDbDate(from), lte: localToDbDate(to) } },
        orderBy: { date: 'desc' },
      });
      return rows.map(toDto);
    },

    async get(userId: string, date: LocalDate) {
      const row = await prisma.journalEntry.findUnique({ where: key(userId, date) });
      if (!row) throw AppError.notFound('journal entry');
      return toDto(row);
    },

    /** Upsert: the app autosaves while typing, so this must be idempotent. */
    async save(userId: string, date: LocalDate, input: z.infer<typeof JournalBody>) {
      const data = {
        ...(input.mood !== undefined && { mood: input.mood }),
        ...(input.wins !== undefined && { wins: input.wins || null }),
        ...(input.improve !== undefined && { improve: input.improve || null }),
        ...(input.note !== undefined && { note: input.note || null }),
      };
      const row = await prisma.journalEntry.upsert({
        where: key(userId, date),
        create: { id: newId(), userId, date: localToDbDate(date), ...data },
        update: data,
      });
      return toDto(row);
    },

    async remove(userId: string, date: LocalDate) {
      await prisma.journalEntry.deleteMany({ where: { userId, date: localToDbDate(date) } });
    },
  };
}

export type JournalService = ReturnType<typeof createJournalService>;

/** /v1/journal */
export function journalRoutes(journal: JournalService): Router {
  const router = Router();
  router.use(requireAuth);

  router.get(
    '/',
    handle({ query: RangeQuery }, async (req, res) => {
      ok(res, await journal.list(currentUserId(req), req.valid.query.from, req.valid.query.to));
    }),
  );

  router.get(
    '/:date',
    handle({ params: DateParams }, async (req, res) => {
      ok(res, await journal.get(currentUserId(req), req.valid.params.date));
    }),
  );

  router.put(
    '/:date',
    handle({ params: DateParams, body: JournalBody }, async (req, res) => {
      ok(res, await journal.save(currentUserId(req), req.valid.params.date, req.valid.body));
    }),
  );

  router.delete(
    '/:date',
    handle({ params: DateParams }, async (req, res) => {
      await journal.remove(currentUserId(req), req.valid.params.date);
      res.status(204).end();
    }),
  );

  return router;
}
