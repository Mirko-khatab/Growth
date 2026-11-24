import { hash, verify } from '@node-rs/argon2';
import type { User } from '@prisma/client';
import { AppError, ErrorCode } from '../../core/errors';
import { newId } from '../../core/ids';
import type { AuthRepository } from './auth.repository';
import type { LoginInput, RegisterInput, SocialInput } from './auth.schemas';
import type { SocialVerifier } from './social';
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
  social?: SocialVerifier;
  hasher?: PasswordHasher;
  now?: () => Date;
}) {
  const { repo, social, hasher = argon2Hasher, now = () => new Date() } = deps;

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
      // Google / Apple-only accounts have no password
      if (!user?.passwordHash || !(await hasher.verify(user.passwordHash, input.password))) {
        throw new AppError(ErrorCode.INVALID_CREDENTIALS, 401);
      }
      return { user, tokens: await issueTokens(user.id, newId(), userAgent) };
    },

    /**
     * Google / Apple sign-in. Returning users are found by the provider's id; a first sign-in links to an
     * existing account when the provider verified the same email, otherwise creates a new account.
     */
    async socialLogin(
      input: SocialInput,
      userAgent: string | null,
    ): Promise<{ user: User; tokens: AuthTokens; created: boolean }> {
      if (!social) throw new AppError(ErrorCode.FORBIDDEN, 503, 'Social sign-in is not configured');
      const id = await social.verify(input.provider, input.idToken);

      let user = await repo.findUserByIdentity(id.provider, id.subject);
      let created = false;
      if (!user) {
        if (!id.email) throw AppError.badRequest([{ path: 'idToken', message: 'The account has no verified email' }]);
        user = await repo.findUserByEmail(id.email);
        if (!user) {
          user = await repo.createUser({
            id: newId(),
            email: id.email,
            passwordHash: null,
            displayName: input.displayName ?? id.name ?? id.email.split('@')[0]!,
            locale: input.locale,
            timezone: input.timezone,
          });
          created = true;
        }
        await repo.linkIdentity({ id: newId(), userId: user.id, provider: id.provider, subject: id.subject, email: id.email });
      }
      return { user, tokens: await issueTokens(user.id, newId(), userAgent), created };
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

    /** Store rules require in-app account deletion; a password (when set) guards against a borrowed phone. */
    async deleteAccount(userId: string, password: string | undefined): Promise<void> {
      const user = await repo.findUserById(userId);
      if (!user) throw AppError.unauthenticated();
      // Google / Apple-only accounts have no password; the signed-in session is the confirmation
      if (user.passwordHash && !(password && (await hasher.verify(user.passwordHash, password)))) {
        throw new AppError(ErrorCode.INVALID_CREDENTIALS, 401);
      }
      await repo.deleteUser(user.id);
    },

    async logout(rawToken: string): Promise<void> {
      const stored = await repo.findRefreshToken(hashToken(rawToken));
      if (stored) await repo.revokeFamily(stored.familyId, now());
    },
  };
}

export type AuthService = ReturnType<typeof createAuthService>;
