import { Router } from 'express';
import { created, handle, ok } from '../../core/http';
import { currentUserId, requireAuth } from '../auth/auth.middleware';
import { CreateEntryBody, CreateGoalBody, EntryParams, GoalParams, ListGoalsQuery, UpdateGoalBody } from './goals.schemas';
import type { GoalsService } from './goals.service';

/** /v1/goals */
export function goalsRoutes(goals: GoalsService): Router {
  const router = Router();
  router.use(requireAuth);

  router.get(
    '/',
    handle({ query: ListGoalsQuery }, async (req, res) => {
      ok(res, await goals.list(currentUserId(req), req.valid.query.status));
    }),
  );

  router.post(
    '/',
    handle({ body: CreateGoalBody }, async (req, res) => {
      created(res, await goals.create(currentUserId(req), req.valid.body));
    }),
  );

  router.get(
    '/:id',
    handle({ params: GoalParams }, async (req, res) => {
      ok(res, await goals.get(currentUserId(req), req.valid.params.id));
    }),
  );

  router.patch(
    '/:id',
    handle({ params: GoalParams, body: UpdateGoalBody }, async (req, res) => {
      ok(res, await goals.update(currentUserId(req), req.valid.params.id, req.valid.body));
    }),
  );

  router.delete(
    '/:id',
    handle({ params: GoalParams }, async (req, res) => {
      await goals.remove(currentUserId(req), req.valid.params.id);
      res.status(204).end();
    }),
  );

  router.post(
    '/:id/entries',
    handle({ params: GoalParams, body: CreateEntryBody }, async (req, res) => {
      created(res, await goals.addEntry(currentUserId(req), req.valid.params.id, req.valid.body));
    }),
  );

  router.delete(
    '/:id/entries/:entryId',
    handle({ params: EntryParams }, async (req, res) => {
      ok(res, await goals.removeEntry(currentUserId(req), req.valid.params.id, req.valid.params.entryId));
    }),
  );

  return router;
}
