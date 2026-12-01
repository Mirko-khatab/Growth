import { randomInt } from 'node:crypto';
import { hash, verify } from '@node-rs/argon2';
import { logger } from '../../core/logger';
import { codeMail, createMailer, type CodePurpose, type Mailer } from '../../core/mailer';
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

/** One-time email codes: 6 digits, 15 minutes, 5 guesses, one new code per minute. */
export const EMAIL_CODE_TTL_MS = 15 * 60 * 1000;
export const EMAIL_CODE_COOLDOWN_MS = 60 * 1000;
export const EMAIL_CODE_MAX_ATTEMPTS = 5;

/** Salted with the user and purpose so a code for one account / purpose never matches another. */
export const hashEmailCode = (userId: string, purpose: CodePurpose, code: string) =>
  hashToken(`${userId}:${purpose}:${code}`);

export function createAuthService(deps: {
  repo: AuthRepository;
  social?: SocialVerifier;
  hasher?: PasswordHasher;
  mailer?: Mailer;
  now?: () => Date;
  /** injectable for tests */
  generateCode?: () => string;
}) {
  const {
    repo,
    social,
    hasher = argon2Hasher,
    mailer = createMailer(),
    now = () => new Date(),
    generateCode = () => randomInt(0, 1_000_000).toString().padStart(6, '0'),
  } = deps;

  /**
   * Emails a fresh code, replacing any earlier one. `force` skips the cooldown (used right after register).
   * Returns false when called again inside the cooldown.
   */
  async function sendCode(user: User, purpose: CodePurpose, opts: { force?: boolean } = {}): Promise<boolean> {
    const at = now();
    if (!opts.force) {
      const last = await repo.lastEmailCodeAt(user.id, purpose);
      if (last && at.getTime() - last.getTime() < EMAIL_CODE_COOLDOWN_MS) return false;
    }
    const code = generateCode();
    await repo.consumeEmailCodes(user.id, purpose, at);
    await repo.createEmailCode({
      id: newId(),
      userId: user.id,
      purpose,
      codeHash: hashEmailCode(user.id, purpose, code),
      expiresAt: new Date(at.getTime() + EMAIL_CODE_TTL_MS),
    });
    await mailer.send(codeMail(user.email, code, purpose, user.locale));
    return true;
  }

  /** Checks a code and burns it on success; wrong guesses count towards the attempt limit. */
  async function consumeCode(userId: string, purpose: CodePurpose, code: string): Promise<void> {
    const at = now();
    const stored = await repo.findActiveEmailCode(userId, purpose, at);
    if (!stored || stored.attempts >= EMAIL_CODE_MAX_ATTEMPTS) throw AppError.badRequestCode(ErrorCode.INVALID_CODE);
    if (stored.codeHash !== hashEmailCode(userId, purpose, code)) {
      await repo.incrementCodeAttempts(stored.id);
      throw AppError.badRequestCode(ErrorCode.INVALID_CODE);
    }
    await repo.consumeEmailCodes(userId, purpose, at);
  }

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
      // a mail outage must not block sign-up: the app offers "resend code"
      await sendCode(user, 'verify', { force: true }).catch((err) =>
        logger.error({ err, userId: user.id }, 'verification email failed'),
      );
      return { user, tokens: await issueTokens(user.id, newId(), userAgent) };
    },

    /** Emails a new verification code. Silently does nothing within the 1-minute cooldown or when verified. */
    async sendVerification(userId: string): Promise<{ sent: boolean }> {
      const user = await repo.findUserById(userId);
      if (!user) throw AppError.unauthenticated();
      if (user.emailVerifiedAt) return { sent: false };
      return { sent: await sendCode(user, 'verify') };
    },

    async verifyEmail(userId: string, code: string): Promise<User> {
      const user = await repo.findUserById(userId);
      if (!user) throw AppError.unauthenticated();
      if (user.emailVerifiedAt) return user;
      await consumeCode(user.id, 'verify', code);
      return repo.markEmailVerified(user.id, now());
    },

    /**
     * Starts a password reset. Always succeeds from the caller's point of view, so it can't be used
     * to find out which emails have accounts.
     */
    async requestPasswordReset(email: string): Promise<void> {
      const user = await repo.findUserByEmail(email);
      if (!user) return;
      await sendCode(user, 'reset').catch((err) => logger.error({ err, userId: user.id }, 'reset email failed'));
    },

    /**
     * Sets a new password with an emailed code and signs in. Every other session is signed out.
     * Also works for Google / Apple-only accounts, which then gain a password.
     */
    async resetPassword(
      input: { email: string; code: string; password: string },
      userAgent: string | null,
    ): Promise<{ user: User; tokens: AuthTokens }> {
      const user = await repo.findUserByEmail(input.email);
      if (!user) throw AppError.badRequestCode(ErrorCode.INVALID_CODE);
      await consumeCode(user.id, 'reset', input.code);
      const at = now();
      await repo.setPasswordHash(user.id, await hasher.hash(input.password));
      await repo.revokeAllForUser(user.id, at);
      // receiving the code proves the address works
      const updated = user.emailVerifiedAt ? user : await repo.markEmailVerified(user.id, at);
      return { user: updated, tokens: await issueTokens(user.id, newId(), userAgent) };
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
            emailVerifiedAt: now(),
          });
          created = true;
        } else if (!user.emailVerifiedAt) {
          // Google / Apple prove this person owns the address; the unverified password account may have been
          // created by someone else with their email, so that password is dropped before linking.
          await repo.setPasswordHash(user.id, null);
          await repo.revokeAllForUser(user.id, now());
          user = await repo.markEmailVerified(user.id, now());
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
