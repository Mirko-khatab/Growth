import type { NextFunction, Request, Response } from 'express';
import { db, type Db } from '../core/db';
import { AppError } from '../core/errors';
import { DEFAULT_PLAN, type Entitlements, type FeatureKey } from './features';
import { assertFeature, resolveEntitlements } from './resolve';

export function createEntitlementsService(prisma: Db = db) {
  async function activePlanId(userId: string, now = new Date()): Promise<string> {
    const sub = await prisma.subscription.findFirst({
      where: {
        userId,
        startsAt: { lte: now },
        OR: [
          { status: { in: ['active', 'trialing'] }, OR: [{ endsAt: null }, { endsAt: { gt: now } }] },
          // a cancelled subscription keeps working until the paid period ends
          { status: 'canceled', endsAt: { gt: now } },
        ],
      },
      orderBy: { startsAt: 'desc' },
      select: { planId: true },
    });
    if (sub) return sub.planId;
    const fallback = await prisma.plan.findFirst({ where: { isDefault: true }, select: { id: true } });
    return fallback?.id ?? DEFAULT_PLAN;
  }

  return {
    activePlanId,

    async forUser(userId: string): Promise<{ planId: string; entitlements: Entitlements }> {
      const user = await prisma.user.findUnique({ where: { id: userId }, select: { isLifetime: true } });
      if (!user) throw AppError.unauthenticated();
      const planId = user.isLifetime ? 'pro' : await activePlanId(userId);
      const rows = await prisma.planFeature.findMany({ where: { planId } });
      return { planId, entitlements: resolveEntitlements(rows, { isLifetime: user.isLifetime }) };
    },
  };
}

export type EntitlementsService = ReturnType<typeof createEntitlementsService>;

/** Loads entitlements once per request and memoizes them on `req.entitlements`. */
export async function loadEntitlements(req: Request, service: EntitlementsService): Promise<Entitlements> {
  if (!req.entitlements) {
    if (!req.userId) throw AppError.unauthenticated();
    req.entitlements = (await service.forUser(req.userId)).entitlements;
  }
  return req.entitlements;
}

/** Route guard: `router.get('/advanced', requireFeature('reports.advanced'), handler)` */
export function requireFeature(key: FeatureKey, service: EntitlementsService = createEntitlementsService()) {
  return async (req: Request, _res: Response, next: NextFunction) => {
    try {
      assertFeature(await loadEntitlements(req, service), key);
      next();
    } catch (err) {
      next(err);
    }
  };
}
