import { Router } from 'express';
import { created, handle, ok } from '../../core/http';
import { IdParams } from '../../core/ids';
import { currentUserId, requireAuth } from '../auth/auth.middleware';
import {
  CalendarQuery,
  CreateHabitBody,
  CreateReasonBody,
  CreateRelapseBody,
  HabitParams,
  ListHabitsQuery,
  ListRelapsesQuery,
  LogParams,
  RelapseParams,
  SetLogBody,
  UpdateHabitBody,
} from './habits.schemas';
import type { HabitsService } from './habits.service';

/** /v1/habits */
export function habitsRoutes(habits: HabitsService): Router {
  const router = Router();
  router.use(requireAuth);

  router.get(
    '/',
    handle({ query: ListHabitsQuery }, async (req, res) => {
      ok(res, await habits.list(currentUserId(req), req.valid.query.archived));
    }),
  );

  router.post(
    '/',
    handle({ body: CreateHabitBody }, async (req, res) => {
      created(res, await habits.create(currentUserId(req), req.valid.body));
    }),
  );

  router.get(
    '/:id',
    handle({ params: HabitParams }, async (req, res) => {
      ok(res, await habits.get(currentUserId(req), req.valid.params.id));
    }),
  );

  router.patch(
    '/:id',
    handle({ params: HabitParams, body: UpdateHabitBody }, async (req, res) => {
      ok(res, await habits.update(currentUserId(req), req.valid.params.id, req.valid.body));
    }),
  );

  router.delete(
    '/:id',
    handle({ params: HabitParams }, async (req, res) => {
      await habits.remove(currentUserId(req), req.valid.params.id);
      res.status(204).end();
    }),
  );

  // check-ins: PUT is idempotent — tapping twice never double-counts
  router.put(
    '/:id/logs/:date',
    handle({ params: LogParams, body: SetLogBody }, async (req, res) => {
      const { id, date } = req.valid.params;
      ok(res, await habits.setLog(currentUserId(req), id, date, req.valid.body.status, req.valid.body.note));
    }),
  );

  router.delete(
    '/:id/logs/:date',
    handle({ params: LogParams }, async (req, res) => {
      ok(res, await habits.clearLog(currentUserId(req), req.valid.params.id, req.valid.params.date));
    }),
  );

  router.get(
    '/:id/calendar',
    handle({ params: HabitParams, query: CalendarQuery }, async (req, res) => {
      const { from, to } = req.valid.query;
      ok(res, await habits.calendar(currentUserId(req), req.valid.params.id, from, to));
    }),
  );

  router.get(
    '/:id/relapses',
    handle({ params: HabitParams, query: ListRelapsesQuery }, async (req, res) => {
      const { limit, before } = req.valid.query;
      ok(res, await habits.listRelapses(currentUserId(req), req.valid.params.id, limit, before, req.locale));
    }),
  );

  router.post(
    '/:id/relapses',
    handle({ params: HabitParams, body: CreateRelapseBody }, async (req, res) => {
      created(res, await habits.addRelapse(currentUserId(req), req.valid.params.id, req.valid.body, req.locale));
    }),
  );

  router.delete(
    '/:id/relapses/:relapseId',
    handle({ params: RelapseParams }, async (req, res) => {
      const { id, relapseId } = req.valid.params;
      ok(res, await habits.removeRelapse(currentUserId(req), id, relapseId));
    }),
  );

  return router;
}

/** /v1/relapse-reasons */
export function relapseReasonsRoutes(habits: HabitsService): Router {
  const router = Router();
  router.use(requireAuth);

  router.get(
    '/',
    handle({}, async (req, res) => {
      ok(res, await habits.listReasons(currentUserId(req), req.locale));
    }),
  );

  router.post(
    '/',
    handle({ body: CreateReasonBody }, async (req, res) => {
      created(res, await habits.createReason(currentUserId(req), req.valid.body, req.locale));
    }),
  );

  router.delete(
    '/:id',
    handle({ params: IdParams }, async (req, res) => {
      await habits.removeReason(currentUserId(req), req.valid.params.id);
      res.status(204).end();
    }),
  );

  return router;
}
