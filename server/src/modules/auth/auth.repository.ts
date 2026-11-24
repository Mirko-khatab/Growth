import type { RefreshToken, User } from '@prisma/client';
import { db, type Db } from '../../core/db';

export interface NewUser {
  id: string;
  email: string;
  passwordHash: string | null;
  displayName: string;
  locale: string;
  timezone: string;
}

export interface NewRefreshToken {
  id: string;
  userId: string;
  tokenHash: string;
  familyId: string;
  userAgent: string | null;
  expiresAt: Date;
}

/** The only place auth touches Prisma — swap with an in-memory fake in tests. */
export interface AuthRepository {
  findUserByEmail(email: string): Promise<User | null>;
  findUserById(id: string): Promise<User | null>;
  findUserByIdentity(provider: string, subject: string): Promise<User | null>;
  linkIdentity(data: { id: string; userId: string; provider: string; subject: string; email: string | null }): Promise<void>;
  /** Permanently removes the user; every owned row cascades. */
  deleteUser(id: string): Promise<void>;
  createUser(data: NewUser): Promise<User>;
  findRefreshToken(tokenHash: string): Promise<RefreshToken | null>;
  createRefreshToken(data: NewRefreshToken): Promise<void>;
  revokeRefreshToken(id: string, at: Date): Promise<void>;
  revokeFamily(familyId: string, at: Date): Promise<void>;
}

export function createAuthRepository(prisma: Db = db): AuthRepository {
  return {
    findUserByEmail: (email) => prisma.user.findFirst({ where: { email, deletedAt: null } }),
    findUserByIdentity: async (provider, subject) =>
      (
        await prisma.authIdentity.findUnique({
          where: { provider_subject: { provider, subject } },
          include: { user: true },
        })
      )?.user ?? null,
    linkIdentity: async (data) => {
      await prisma.authIdentity.create({ data });
    },
    findUserById: (id) => prisma.user.findFirst({ where: { id, deletedAt: null } }),
    deleteUser: async (id) => {
      await prisma.user.delete({ where: { id } });
    },
    createUser: (data) => prisma.user.create({ data }),
    findRefreshToken: (tokenHash) => prisma.refreshToken.findUnique({ where: { tokenHash } }),
    createRefreshToken: async (data) => {
      await prisma.refreshToken.create({ data });
    },
    revokeRefreshToken: async (id, at) => {
      await prisma.refreshToken.update({ where: { id }, data: { revokedAt: at } });
    },
    revokeFamily: async (familyId, at) => {
      await prisma.refreshToken.updateMany({ where: { familyId, revokedAt: null }, data: { revokedAt: at } });
    },
  };
}
