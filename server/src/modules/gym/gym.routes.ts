import { Router, type Response } from 'express';
import { created, handle, ok } from '../../core/http';
import { currentUserId, requireAuth } from '../auth/auth.middleware';
import {
  CreateExerciseBody,
  ExercisesQuery,
  HistoryQuery,
  IdParams,
  PageQuery,
  ProgramBody,
  SetBody,
  SetParams,
  StartSessionBody,
  UpdateSessionBody,
} from './gym.schemas';
import type { GymService } from './gym.service';

/** /v1/gym */
export function gymRoutes(gym: GymService): Router {
  const router = Router();
  router.use(requireAuth);
  const noContent = (res: Response) => res.status(204).end();

  router.get(
    '/today',
    handle({}, async (req, res) => {
      ok(res, await gym.today(currentUserId(req), req.locale));
    }),
  );

  // ── exercise library ──
  router.get(
    '/exercises',
    handle({ query: ExercisesQuery }, async (req, res) => {
      ok(res, await gym.listExercises(currentUserId(req), req.valid.query.muscle, req.locale));
    }),
  );
  router.post(
    '/exercises',
    handle({ body: CreateExerciseBody }, async (req, res) => {
      created(res, await gym.createExercise(currentUserId(req), req.valid.body, req.locale));
    }),
  );
  router.delete(
    '/exercises/:id',
    handle({ params: IdParams }, async (req, res) => {
      await gym.deleteExercise(currentUserId(req), req.valid.params.id);
      noContent(res);
    }),
  );
  router.get(
    '/exercises/:id/history',
    handle({ params: IdParams, query: HistoryQuery }, async (req, res) => {
      ok(res, await gym.exerciseHistory(currentUserId(req), req.valid.params.id, req.valid.query.limit, req.locale));
    }),
  );

  // ── programs ──
  router.get(
    '/programs',
    handle({}, async (req, res) => {
      ok(res, await gym.listPrograms(currentUserId(req), req.locale));
    }),
  );
  router.post(
    '/programs',
    handle({ body: ProgramBody }, async (req, res) => {
      created(res, await gym.saveProgram(currentUserId(req), null, req.valid.body, req.locale));
    }),
  );
  router.get(
    '/programs/:id',
    handle({ params: IdParams }, async (req, res) => {
      ok(res, await gym.getProgram(currentUserId(req), req.valid.params.id, req.locale));
    }),
  );
  router.put(
    '/programs/:id',
    handle({ params: IdParams, body: ProgramBody }, async (req, res) => {
      ok(res, await gym.saveProgram(currentUserId(req), req.valid.params.id, req.valid.body, req.locale));
    }),
  );
  router.post(
    '/programs/:id/activate',
    handle({ params: IdParams }, async (req, res) => {
      await gym.activateProgram(currentUserId(req), req.valid.params.id);
      noContent(res);
    }),
  );
  router.delete(
    '/programs/:id',
    handle({ params: IdParams }, async (req, res) => {
      await gym.deleteProgram(currentUserId(req), req.valid.params.id);
      noContent(res);
    }),
  );

  // ── sessions & sets ──
  router.get(
    '/sessions',
    handle({ query: PageQuery }, async (req, res) => {
      ok(res, await gym.listSessions(currentUserId(req), req.valid.query.cursor, req.valid.query.limit));
    }),
  );
  router.post(
    '/sessions',
    handle({ body: StartSessionBody }, async (req, res) => {
      created(res, await gym.startSession(currentUserId(req), req.valid.body, req.locale));
    }),
  );
  router.get(
    '/sessions/:id',
    handle({ params: IdParams }, async (req, res) => {
      ok(res, await gym.getSession(currentUserId(req), req.valid.params.id, req.locale));
    }),
  );
  router.patch(
    '/sessions/:id',
    handle({ params: IdParams, body: UpdateSessionBody }, async (req, res) => {
      ok(res, await gym.updateSession(currentUserId(req), req.valid.params.id, req.valid.body, req.locale));
    }),
  );
  router.delete(
    '/sessions/:id',
    handle({ params: IdParams }, async (req, res) => {
      await gym.deleteSession(currentUserId(req), req.valid.params.id);
      noContent(res);
    }),
  );
  // PUT with a client-generated set id: safe to retry
  router.put(
    '/sessions/:id/sets/:setId',
    handle({ params: SetParams, body: SetBody }, async (req, res) => {
      const { id, setId } = req.valid.params;
      ok(res, await gym.logSet(currentUserId(req), id, setId, req.valid.body));
    }),
  );
  router.delete(
    '/sessions/:id/sets/:setId',
    handle({ params: SetParams }, async (req, res) => {
      await gym.deleteSet(currentUserId(req), req.valid.params.id, req.valid.params.setId);
      noContent(res);
    }),
  );

  return router;
}
