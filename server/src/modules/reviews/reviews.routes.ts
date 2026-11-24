import { Router } from 'express';
import { z } from 'zod';
import { LocalDateSchema, rangeQuery } from '../../core/dates';
import { handle, ok } from '../../core/http';
import { SUPPORTED_CURRENCIES } from '../../core/money';
import { currentUserId, requireAuth } from '../auth/auth.middleware';
import type { ReviewsService } from './reviews.service';

const ReviewQuery = rangeQuery(92).and(
  z.object({
    currency: z.enum(SUPPORTED_CURRENCIES).optional(),
    period: z.enum(['week', 'month', 'custom']).default('custom'),
  }),
);
const DashboardQuery = z.object({ date: LocalDateSchema.optional() });

/**
 * /v1/dashboard and /v1/reviews. Mounted at the /v1 root, so auth is applied per route —
 * a router-wide `use(requireAuth)` would also catch every other /v1 path (and turn 404s into 401s).
 */
export function reviewsRoutes(reviews: ReviewsService): Router {
  const router = Router();

  router.get(
    '/dashboard',
    requireAuth,
    handle({ query: DashboardQuery }, async (req, res) => {
      ok(res, await reviews.dashboard(currentUserId(req), req.valid.query.date, req.locale));
    }),
  );

  router.get(
    '/reviews',
    requireAuth,
    handle({ query: ReviewQuery }, async (req, res) => {
      ok(res, await reviews.review(currentUserId(req), req.valid.query, req.locale));
    }),
  );

  return router;
}
