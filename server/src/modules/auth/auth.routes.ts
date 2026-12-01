import { Router } from 'express';
import { z } from 'zod';
import rateLimit from 'express-rate-limit';
import { AppError, ErrorCode } from '../../core/errors';
import { created, handle, ok } from '../../core/http';
import { toUserDto } from '../users/user.dto';
import {
  ForgotPasswordBody,
  LoginBody,
  RefreshBody,
  RegisterBody,
  ResetPasswordBody,
  SocialBody,
  VerifyEmailBody,
} from './auth.schemas';
import { currentUserId, requireAuth } from './auth.middleware';
import type { AuthService } from './auth.service';
import { SOCIAL_PROVIDERS, isSocialEnabled } from './social';

export function authRoutes(auth: AuthService): Router {
  const router = Router();

  router.use(
    rateLimit({
      windowMs: 15 * 60 * 1000,
      limit: 30,
      standardHeaders: 'draft-7',
      legacyHeaders: false,
      handler: (_req, _res, next) => next(new AppError(ErrorCode.RATE_LIMITED, 429)),
    }),
  );

  router.post(
    '/register',
    handle({ body: RegisterBody }, async (req, res) => {
      const { user, tokens } = await auth.register(req.valid.body, req.header('user-agent') ?? null);
      created(res, { user: toUserDto(user), ...tokens });
    }),
  );

  router.post(
    '/login',
    handle({ body: LoginBody }, async (req, res) => {
      const { user, tokens } = await auth.login(req.valid.body, req.header('user-agent') ?? null);
      ok(res, { user: toUserDto(user), ...tokens });
    }),
  );

  router.post(
    '/social',
    handle({ body: SocialBody }, async (req, res) => {
      const { user, tokens, created: isNew } = await auth.socialLogin(req.valid.body, req.header('user-agent') ?? null);
      (isNew ? created : ok)(res, { user: toUserDto(user), ...tokens });
    }),
  );

  /** Which sign-in buttons the app should show. */
  router.get(
    '/providers',
    handle({}, async (_req, res) => {
      ok(res, SOCIAL_PROVIDERS.filter(isSocialEnabled));
    }),
  );

  router.post(
    '/refresh',
    handle({ body: RefreshBody }, async (req, res) => {
      ok(res, await auth.refresh(req.valid.body.refreshToken, req.header('user-agent') ?? null));
    }),
  );

  router.post(
    '/logout',
    handle({ body: RefreshBody }, async (req, res) => {
      await auth.logout(req.valid.body.refreshToken);
      res.status(204).end();
    }),
  );

  /** Emails a new 6-digit code; `sent: false` inside the 1-minute cooldown or when already verified. */
  router.post(
    '/verify-email/send',
    requireAuth,
    handle({}, async (req, res) => {
      ok(res, await auth.sendVerification(currentUserId(req)));
    }),
  );

  router.post(
    '/verify-email',
    requireAuth,
    handle({ body: VerifyEmailBody }, async (req, res) => {
      ok(res, { user: toUserDto(await auth.verifyEmail(currentUserId(req), req.valid.body.code)) });
    }),
  );

  /** Always 204 — never reveals whether the email has an account. */
  router.post(
    '/password/forgot',
    handle({ body: ForgotPasswordBody }, async (req, res) => {
      await auth.requestPasswordReset(req.valid.body.email);
      res.status(204).end();
    }),
  );

  router.post(
    '/password/reset',
    handle({ body: ResetPasswordBody }, async (req, res) => {
      const { user, tokens } = await auth.resetPassword(req.valid.body, req.header('user-agent') ?? null);
      ok(res, { user: toUserDto(user), ...tokens });
    }),
  );

  router.post(
    '/delete-account',
    requireAuth,
    handle({ body: z.object({ password: z.string().min(1).max(200).optional() }) }, async (req, res) => {
      await auth.deleteAccount(currentUserId(req), req.valid.body.password);
      res.status(204).end();
    }),
  );

  return router;
}
