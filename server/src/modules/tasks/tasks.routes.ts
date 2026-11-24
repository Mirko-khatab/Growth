import { Router } from 'express';
import { created, handle, ok } from '../../core/http';
import { currentUserId, requireAuth } from '../auth/auth.middleware';
import { CompletionParams, CreateTaskBody, DayQuery, SummaryQuery, TaskParams, UpdateTaskBody } from './tasks.schemas';
import type { TasksService } from './tasks.service';

/** /v1/tasks — fixed paths (/day, /inbox, /summary) are registered before /:id. */
export function tasksRoutes(tasks: TasksService): Router {
  const router = Router();
  router.use(requireAuth);

  router.get(
    '/day',
    handle({ query: DayQuery }, async (req, res) => {
      ok(res, await tasks.day(currentUserId(req), req.valid.query.date));
    }),
  );

  router.get(
    '/inbox',
    handle({}, async (req, res) => {
      ok(res, await tasks.inbox(currentUserId(req)));
    }),
  );

  router.get(
    '/summary',
    handle({ query: SummaryQuery }, async (req, res) => {
      ok(res, await tasks.summary(currentUserId(req), req.valid.query.from, req.valid.query.to));
    }),
  );

  router.post(
    '/',
    handle({ body: CreateTaskBody }, async (req, res) => {
      created(res, await tasks.create(currentUserId(req), req.valid.body));
    }),
  );

  router.get(
    '/:id',
    handle({ params: TaskParams }, async (req, res) => {
      ok(res, await tasks.get(currentUserId(req), req.valid.params.id));
    }),
  );

  router.patch(
    '/:id',
    handle({ params: TaskParams, body: UpdateTaskBody }, async (req, res) => {
      ok(res, await tasks.update(currentUserId(req), req.valid.params.id, req.valid.body));
    }),
  );

  router.delete(
    '/:id',
    handle({ params: TaskParams }, async (req, res) => {
      await tasks.remove(currentUserId(req), req.valid.params.id);
      res.status(204).end();
    }),
  );

  router.put(
    '/:id/completions/:date',
    handle({ params: CompletionParams }, async (req, res) => {
      ok(res, await tasks.complete(currentUserId(req), req.valid.params.id, req.valid.params.date));
    }),
  );

  router.delete(
    '/:id/completions/:date',
    handle({ params: CompletionParams }, async (req, res) => {
      ok(res, await tasks.uncomplete(currentUserId(req), req.valid.params.id, req.valid.params.date));
    }),
  );

  return router;
}
