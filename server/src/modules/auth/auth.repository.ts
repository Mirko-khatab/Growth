import type { EmailCode, RefreshToken, User } from '@prisma/client';
import { db, type Db } from '../../core/db';

export interface NewUser {
  id: string;
  email: string;
  passwordHash: string | null;
  displayName: string;
  locale: string;
  timezone: string;
  /** set right away when Google / Apple already verified the address */
  emailVerifiedAt?: Date | null;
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
  /** signs the user out everywhere (after a password reset) */
  revokeAllForUser(userId: string, at: Date): Promise<void>;
  markEmailVerified(userId: string, at: Date): Promise<User>;
  setPasswordHash(userId: string, passwordHash: string | null): Promise<void>;

  createEmailCode(data: NewEmailCode): Promise<void>;
  /** the newest code of this purpose that is neither used nor expired */
  findActiveEmailCode(userId: string, purpose: string, at: Date): Promise<EmailCode | null>;
  /** when the last code of this purpose was sent (for the resend cooldown) */
  lastEmailCodeAt(userId: string, purpose: string): Promise<Date | null>;
  incrementCodeAttempts(id: string): Promise<void>;
  /** marks every open code of this purpose used, so only one code is ever live */
  consumeEmailCodes(userId: string, purpose: string, at: Date): Promise<void>;
}

export interface NewEmailCode {
  id: string;
  userId: string;
  purpose: string;
  codeHash: string;
  expiresAt: Date;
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
    revokeAllForUser: async (userId, at) => {
      await prisma.refreshToken.updateMany({ where: { userId, revokedAt: null }, data: { revokedAt: at } });
    },
    markEmailVerified: (userId, at) => prisma.user.update({ where: { id: userId }, data: { emailVerifiedAt: at } }),
    setPasswordHash: async (userId, passwordHash) => {
      await prisma.user.update({ where: { id: userId }, data: { passwordHash } });
    },
    createEmailCode: async (data) => {
      await prisma.emailCode.create({ data });
    },
    findActiveEmailCode: (userId, purpose, at) =>
      prisma.emailCode.findFirst({
        where: { userId, purpose, consumedAt: null, expiresAt: { gt: at } },
        orderBy: { createdAt: 'desc' },
      }),
    lastEmailCodeAt: async (userId, purpose) =>
      (await prisma.emailCode.findFirst({ where: { userId, purpose }, orderBy: { createdAt: 'desc' } }))?.createdAt ?? null,
    incrementCodeAttempts: async (id) => {
      await prisma.emailCode.update({ where: { id }, data: { attempts: { increment: 1 } } });
    },
    consumeEmailCodes: async (userId, purpose, at) => {
      await prisma.emailCode.updateMany({ where: { userId, purpose, consumedAt: null }, data: { consumedAt: at } });
    },
  };
}
