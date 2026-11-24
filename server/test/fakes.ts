import type { RefreshToken, User } from '@prisma/client';
import type { AuthRepository } from '../src/modules/auth/auth.repository';
import type { PasswordHasher } from '../src/modules/auth/auth.service';

/** In-memory AuthRepository so auth logic is tested without MySQL. */
export function fakeAuthRepo(): AuthRepository & {
  users: User[];
  tokens: RefreshToken[];
  identities: { userId: string; provider: string; subject: string }[];
} {
  const users: User[] = [];
  const tokens: RefreshToken[] = [];
  const identities: { userId: string; provider: string; subject: string }[] = [];
  return {
    users,
    tokens,
    identities,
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
  };
}

/** Argon2 is deliberately slow; tests use a trivial reversible hasher. */
export const plainHasher: PasswordHasher = {
  hash: async (p) => `plain:${p}`,
  verify: async (h, p) => h === `plain:${p}`,
};
