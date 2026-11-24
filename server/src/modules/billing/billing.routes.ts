import { timingSafeEqual } from 'node:crypto';
import { Router } from 'express';
import { z } from 'zod';
import { env } from '../../config/env';
import { AppError, ErrorCode } from '../../core/errors';
import { handle, ok, created } from '../../core/http';
import { IdSchema } from '../../core/ids';
import { logger } from '../../core/logger';
import { SUPPORTED_CURRENCIES } from '../../core/money';
import { currentUserId, requireAuth } from '../auth/auth.middleware';
import { LOCAL_METHODS, PRODUCT_IDS, type ProductId } from './billing.domain';
import type { BillingService } from './billing.service';

const LocalRequestBody = z.object({
  productId: z.enum(PRODUCT_IDS as [ProductId, ...ProductId[]]),
  method: z.enum(LOCAL_METHODS),
  currency: z.enum(SUPPORTED_CURRENCIES),
  reference: z.string().trim().min(3).max(100),
});

const RevenueCatBody = z.object({
  event: z
    .object({
      type: z.string(),
      app_user_id: z.string(),
      product_id: z.string().optional(),
      original_transaction_id: z.string().optional(),
      transaction_id: z.string().optional(),
      purchased_at_ms: z.number().optional(),
      expiration_at_ms: z.number().nullable().optional(),
    })
    .passthrough(),
});

/** Constant-time compare so the webhook secret can't be guessed byte by byte. */
function sameSecret(given: string | undefined, expected: string): boolean {
  if (!given) return false;
  const a = Buffer.from(given);
  const b = Buffer.from(expected);
  return a.length === b.length && timingSafeEqual(a, b);
}

/** /v1/billing */
export function billingRoutes(billing: BillingService): Router {
  const router = Router();

  router.get(
    '/catalog',
    requireAuth,
    handle({}, async (req, res) => {
      ok(res, await billing.catalog(currentUserId(req)));
    }),
  );

  router.get(
    '/requests',
    requireAuth,
    handle({}, async (req, res) => {
      ok(res, await billing.myRequests(currentUserId(req)));
    }),
  );

  router.post(
    '/requests',
    requireAuth,
    handle({ body: LocalRequestBody }, async (req, res) => {
      created(res, await billing.requestLocal(currentUserId(req), req.valid.body));
    }),
  );

  // Called by RevenueCat, not by the app: authenticated with a shared secret instead of a user token.
  router.post(
    '/revenuecat/webhook',
    handle({ body: RevenueCatBody }, async (req, res) => {
      const secret = env.REVENUECAT_WEBHOOK_AUTH;
      if (!secret) throw new AppError(ErrorCode.FORBIDDEN, 503, 'Store billing is not configured');
      if (!sameSecret(req.header('authorization'), secret)) throw AppError.unauthenticated();
      const result = await billing.revenueCat(req.valid.body.event);
      logger.info({ type: req.valid.body.event.type, result }, 'revenuecat webhook');
      ok(res, { result });
    }),
  );

  return router;
}

/** /v1/admin — approve local payments. */
export function adminRoutes(billing: BillingService): Router {
  const router = Router();
  router.use(requireAuth, async (req, _res, next) => {
    try {
      await billing.assertAdmin(currentUserId(req));
      next();
    } catch (err) {
      next(err);
    }
  });

  router.get(
    '/payment-requests',
    handle({ query: z.object({ status: z.enum(['pending', 'approved', 'rejected']).default('pending') }) }, async (req, res) => {
      ok(res, await billing.listRequests(req.valid.query.status));
    }),
  );

  router.post(
    '/payment-requests/:id/approve',
    handle({ params: z.object({ id: IdSchema }) }, async (req, res) => {
      ok(res, await billing.approve(currentUserId(req), req.valid.params.id));
    }),
  );

  router.post(
    '/payment-requests/:id/reject',
    handle({ params: z.object({ id: IdSchema }), body: z.object({ note: z.string().trim().max(300).optional() }) }, async (req, res) => {
      await billing.reject(currentUserId(req), req.valid.params.id, req.valid.body.note);
      res.status(204).end();
    }),
  );

  return router;
}
