import { Router } from 'express';
import { handle, ok } from '../../core/http';
import { currentUserId, requireAuth } from '../auth/auth.middleware';
import { SyncBody } from './sync.schemas';
import type { SyncService } from './sync.service';

export function syncRoutes(sync: SyncService): Router {
  const router = Router();
  router.use(requireAuth);

  /** POST /v1/sync { cursor, push } → { cursor, changes } */
  router.post(
    '/',
    handle({ body: SyncBody }, async (req, res) => {
      ok(res, await sync.sync(currentUserId(req), req.valid.body));
    }),
  );

  return router;
}
