import { Router } from 'express';
import { z } from 'zod';
import { db, type Db } from '../../core/db';
import { AppError } from '../../core/errors';
import { handle, ok } from '../../core/http';
import { SUPPORTED_LOCALES } from '../../core/locale';
import { SUPPORTED_CURRENCIES } from '../../core/money';
import type { EntitlementsService } from '../../entitlements/entitlements.service';
import { currentUserId, requireAuth } from '../auth/auth.middleware';
import { toUserDto } from './user.dto';

const UpdateMeBody = z
  .object({
    displayName: z.string().trim().min(1).max(100),
    locale: z.enum(SUPPORTED_LOCALES),
    reportingCurrency: z.enum(SUPPORTED_CURRENCIES),
    timezone: z.string().max(64),
  })
  .partial()
  .refine((v) => Object.keys(v).length > 0, { message: 'Nothing to update' });

export function meRoutes(entitlements: EntitlementsService, prisma: Db = db): Router {
  const router = Router();
  router.use(requireAuth);

  router.get(
    '/',
    handle({}, async (req, res) => {
      const user = await prisma.user.findFirst({ where: { id: currentUserId(req), deletedAt: null } });
      if (!user) throw AppError.unauthenticated();
      ok(res, toUserDto(user));
    }),
  );

  router.patch(
    '/',
    handle({ body: UpdateMeBody }, async (req, res) => {
      const user = await prisma.user.update({ where: { id: currentUserId(req) }, data: req.valid.body });
      ok(res, toUserDto(user));
    }),
  );

  router.get(
    '/entitlements',
    handle({}, async (req, res) => {
      ok(res, await entitlements.forUser(currentUserId(req)));
    }),
  );

  return router;
}
