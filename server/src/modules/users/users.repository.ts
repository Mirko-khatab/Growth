import { db, type Db } from '../../core/db';
import { AppError } from '../../core/errors';

export function createUsersRepository(prisma: Db = db) {
  return {
    /** Per-user settings the business logic needs (timezone for "today", reporting currency). */
    async settings(userId: string): Promise<{ timezone: string; reportingCurrency: string }> {
      const user = await prisma.user.findFirst({
        where: { id: userId, deletedAt: null },
        select: { timezone: true, reportingCurrency: true },
      });
      if (!user) throw AppError.unauthenticated();
      return user;
    },
  };
}

export type UsersRepository = ReturnType<typeof createUsersRepository>;
