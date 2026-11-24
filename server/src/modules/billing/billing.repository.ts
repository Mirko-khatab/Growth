import type { PaymentRequestStatus, Prisma } from '@prisma/client';
import { db, type Db } from '../../core/db';

export function createBillingRepository(prisma: Db = db) {
  return {
    userExists: async (id: string) => (await prisma.user.count({ where: { id, deletedAt: null } })) > 0,

    isAdmin: async (id: string) =>
      (await prisma.user.count({ where: { id, deletedAt: null, role: 'admin' } })) > 0,

    /** The latest end date of the user's current paid access (to stack new purchases on). */
    latestPaidEnd: async (userId: string, now: Date): Promise<Date | null> =>
      (
        await prisma.subscription.findFirst({
          where: { userId, planId: 'pro', status: { in: ['active', 'trialing', 'canceled'] }, endsAt: { gt: now } },
          orderBy: { endsAt: 'desc' },
          select: { endsAt: true },
        })
      )?.endsAt ?? null,

    currentSubscription: (userId: string, now: Date) =>
      prisma.subscription.findFirst({
        where: {
          userId,
          startsAt: { lte: now },
          OR: [
            { status: { in: ['active', 'trialing'] }, OR: [{ endsAt: null }, { endsAt: { gt: now } }] },
            { status: 'canceled', endsAt: { gt: now } },
          ],
        },
        orderBy: { endsAt: 'desc' },
      }),

    /** Idempotent by (provider, providerRef): replayed webhooks / double approvals change nothing. */
    upsertSubscription: (data: {
      id: string;
      userId: string;
      planId: string;
      provider: string;
      providerRef: string;
      status: 'active' | 'canceled' | 'expired';
      startsAt: Date;
      endsAt: Date | null;
    }) =>
      prisma.subscription.upsert({
        where: { provider_providerRef: { provider: data.provider, providerRef: data.providerRef } },
        create: data,
        update: { status: data.status, startsAt: data.startsAt, endsAt: data.endsAt, planId: data.planId },
      }),

    setSubscriptionStatus: async (provider: string, providerRef: string, status: 'canceled' | 'expired'): Promise<number> =>
      (await prisma.subscription.updateMany({ where: { provider, providerRef }, data: { status } })).count,

    // ─────────── local payment requests ───────────
    createRequest: (data: Prisma.PaymentRequestUncheckedCreateInput) => prisma.paymentRequest.create({ data }),

    pendingRequestOf: (userId: string) => prisma.paymentRequest.findFirst({ where: { userId, status: 'pending' } }),

    requestsOf: (userId: string) =>
      prisma.paymentRequest.findMany({ where: { userId }, orderBy: { createdAt: 'desc' }, take: 20 }),

    requestsByStatus: (status: PaymentRequestStatus, limit: number) =>
      prisma.paymentRequest.findMany({
        where: { status },
        orderBy: { createdAt: status === 'pending' ? 'asc' : 'desc' },
        take: limit,
        include: { user: { select: { email: true, displayName: true } } },
      }),

    findRequest: (id: string) => prisma.paymentRequest.findUnique({ where: { id } }),

    /** Only moves a request out of `pending` once (guards against double approval). */
    reviewRequest: async (id: string, data: { status: 'approved' | 'rejected'; reviewedBy: string; reviewNote: string | null }) =>
      (
        await prisma.paymentRequest.updateMany({
          where: { id, status: 'pending' },
          data: { ...data, reviewedAt: new Date() },
        })
      ).count,
  };
}

export type BillingRepository = ReturnType<typeof createBillingRepository>;
