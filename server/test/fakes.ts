import type { Entitlements } from '../src/entitlements/features';
import type { EmailCode, RefreshToken, User } from '@prisma/client';
import type { AuthRepository } from '../src/modules/auth/auth.repository';
import type { PasswordHasher } from '../src/modules/auth/auth.service';

/** In-memory AuthRepository so auth logic is tested without MySQL. */
export function fakeAuthRepo(opts: { now?: () => Date } = {}): AuthRepository & {
  users: User[];
  tokens: RefreshToken[];
  identities: { userId: string; provider: string; subject: string }[];
  codes: EmailCode[];
} {
  const clock = opts.now ?? (() => new Date());
  const users: User[] = [];
  const tokens: RefreshToken[] = [];
  const identities: { userId: string; provider: string; subject: string }[] = [];
  const codes: EmailCode[] = [];
  const update = (id: string, patch: Partial<User>): User => {
    const u = users.find((x) => x.id === id)!;
    Object.assign(u, patch);
    return u;
  };
  return {
    users,
    tokens,
    identities,
    codes,
    findUserByIdentity: async (provider, subject) => {
      const link = identities.find((i) => i.provider === provider && i.subject === subject);
      return users.find((u) => u.id === link?.userId) ?? null;
    },
    linkIdentity: async (data) => {
      identities.push(data);
    },
    findUserByEmail: async (email) => users.find((u) => u.email === email) ?? null,
    findUserById: async (id) => users.find((u) => u.id === id) ?? null,
    deleteUser: async (id) => {
      users.splice(users.findIndex((u) => u.id === id), 1);
      tokens.splice(0, tokens.length, ...tokens.filter((t) => t.userId !== id));
    },
    createUser: async (data) => {
      const now = new Date();
      const user: User = {
        ...data,
        emailVerifiedAt: data.emailVerifiedAt ?? null,
        reportingCurrency: 'USD',
        isLifetime: false,
        role: 'user',
        createdAt: now,
        updatedAt: now,
        deletedAt: null,
      };
      users.push(user);
      return user;
    },
    findRefreshToken: async (hash) => tokens.find((t) => t.tokenHash === hash) ?? null,
    createRefreshToken: async (data) => {
      tokens.push({ ...data, revokedAt: null, createdAt: new Date() });
    },
    revokeRefreshToken: async (id, at) => {
      const t = tokens.find((x) => x.id === id);
      if (t) t.revokedAt = at;
    },
    revokeFamily: async (familyId, at) => {
      for (const t of tokens) if (t.familyId === familyId && !t.revokedAt) t.revokedAt = at;
    },
    revokeAllForUser: async (userId, at) => {
      for (const t of tokens) if (t.userId === userId && !t.revokedAt) t.revokedAt = at;
    },
    markEmailVerified: async (userId, at) => update(userId, { emailVerifiedAt: at }),
    setPasswordHash: async (userId, passwordHash) => {
      update(userId, { passwordHash });
    },
    createEmailCode: async (data) => {
      codes.push({ ...data, attempts: 0, consumedAt: null, createdAt: clock() });
    },
    findActiveEmailCode: async (userId, purpose, at) =>
      codes.filter((c) => c.userId === userId && c.purpose === purpose && !c.consumedAt && c.expiresAt > at).at(-1) ??
      null,
    lastEmailCodeAt: async (userId, purpose) =>
      codes.filter((c) => c.userId === userId && c.purpose === purpose).at(-1)?.createdAt ?? null,
    incrementCodeAttempts: async (id) => {
      codes.find((c) => c.id === id)!.attempts += 1;
    },
    consumeEmailCodes: async (userId, purpose, at) => {
      for (const c of codes) if (c.userId === userId && c.purpose === purpose && !c.consumedAt) c.consumedAt = at;
    },
  };
}

/** Argon2 is deliberately slow; tests use a trivial reversible hasher. */
export const plainHasher: PasswordHasher = {
  hash: async (p) => `plain:${p}`,
  verify: async (h, p) => h === `plain:${p}`,
};

/** The old limited Free plan - keeps the gating mechanics tested now that Free has every feature. */
export const LIMITED_GRANTS: Entitlements = {
  'habits.max': { enabled: true, limit: 3 },
  'tasks.recurring': { enabled: false, limit: null },
  'goals.max': { enabled: true, limit: 2 },
  'finance.wallets.max': { enabled: true, limit: 2 },
  'finance.multi_currency': { enabled: true, limit: null },
  'finance.budgets': { enabled: false, limit: null },
  'gym.progression': { enabled: false, limit: null },
  'nutrition.macros': { enabled: false, limit: null },
  'reports.advanced': { enabled: false, limit: null },
  'export.data': { enabled: false, limit: null },
};
