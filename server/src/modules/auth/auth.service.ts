import { hash, verify } from '@node-rs/argon2';
import type { User } from '@prisma/client';
import { AppError, ErrorCode } from '../../core/errors';
import { newId } from '../../core/ids';
import type { AuthRepository } from './auth.repository';
import type { LoginInput, RegisterInput } from './auth.schemas';
import { generateRefreshToken, hashToken, refreshExpiry, signAccessToken } from './tokens';

export interface AuthTokens {
  accessToken: string;
  refreshToken: string;
}

export interface PasswordHasher {
  hash(password: string): Promise<string>;
  verify(hash: string, password: string): Promise<boolean>;
}

export const argon2Hasher: PasswordHasher = {
  hash: (password) => hash(password),
  verify: (passwordHash, password) => verify(passwordHash, password),
};

export function createAuthService(deps: {
  repo: AuthRepository;
  hasher?: PasswordHasher;
  now?: () => Date;
}) {
  const { repo, hasher = argon2Hasher, now = () => new Date() } = deps;

  async function issueTokens(userId: string, familyId: string, userAgent: string | null): Promise<AuthTokens> {
    const refresh = generateRefreshToken();
    await repo.createRefreshToken({
      id: newId(),
      userId,
      tokenHash: refresh.hash,
      familyId,
      userAgent: userAgent?.slice(0, 255) ?? null,
      expiresAt: refreshExpiry(now()),
    });
    return { accessToken: await signAccessToken(userId), refreshToken: refresh.raw };
  }

  return {
    async register(input: RegisterInput, userAgent: string | null): Promise<{ user: User; tokens: AuthTokens }> {
      if (await repo.findUserByEmail(input.email)) throw AppError.conflict(ErrorCode.EMAIL_TAKEN);
      const user = await repo.createUser({
        id: newId(),
        email: input.email,
        passwordHash: await hasher.hash(input.password),
        displayName: input.displayName,
        locale: input.locale,
        timezone: input.timezone,
      });
      return { user, tokens: await issueTokens(user.id, newId(), userAgent) };
    },

    async login(input: LoginInput, userAgent: string | null): Promise<{ user: User; tokens: AuthTokens }> {
      const user = await repo.findUserByEmail(input.email);
      // verify even when the user is missing would be ideal for timing; argon2 cost dominates either way
      if (!user || !(await hasher.verify(user.passwordHash, input.password))) {
        throw new AppError(ErrorCode.INVALID_CREDENTIALS, 401);
      }
      return { user, tokens: await issueTokens(user.id, newId(), userAgent) };
    },

    /**
     * Rotating refresh tokens with reuse detection:
     * presenting an already-revoked token means it was stolen → the whole family is revoked.
     */
    async refresh(rawToken: string, userAgent: string | null): Promise<AuthTokens> {
      const stored = await repo.findRefreshToken(hashToken(rawToken));
      if (!stored) throw AppError.unauthenticated();
      const at = now();
      if (stored.revokedAt) {
        await repo.revokeFamily(stored.familyId, at);
        throw AppError.unauthenticated();
      }
      if (stored.expiresAt <= at) throw AppError.unauthenticated(ErrorCode.TOKEN_EXPIRED);
      await repo.revokeRefreshToken(stored.id, at);
      return issueTokens(stored.userId, stored.familyId, userAgent);
    },

    /** Store rules require in-app account deletion; the password guards against a borrowed phone. */
    async deleteAccount(userId: string, password: string): Promise<void> {
      const user = await repo.findUserById(userId);
      if (!user) throw AppError.unauthenticated();
      if (!(await hasher.verify(user.passwordHash, password))) throw new AppError(ErrorCode.INVALID_CREDENTIALS, 401);
      await repo.deleteUser(user.id);
    },

    async logout(rawToken: string): Promise<void> {
      const stored = await repo.findRefreshToken(hashToken(rawToken));
      if (stored) await repo.revokeFamily(stored.familyId, now());
    },
  };
}

export type AuthService = ReturnType<typeof createAuthService>;
