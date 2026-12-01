import { z } from 'zod';
import { SUPPORTED_LOCALES } from '../../core/locale';
import { SOCIAL_PROVIDERS } from './social';

export const RegisterBody = z.object({
  email: z.string().trim().toLowerCase().email().max(191),
  password: z.string().min(8).max(128),
  displayName: z.string().trim().min(1).max(100),
  locale: z.enum(SUPPORTED_LOCALES).default('en'),
  timezone: z.string().max(64).default('Asia/Baghdad'),
});

export const LoginBody = z.object({
  email: z.string().trim().toLowerCase().email(),
  password: z.string().min(1).max(128),
});

export const RefreshBody = z.object({
  refreshToken: z.string().min(20).max(200),
});

export const SocialBody = z.object({
  provider: z.enum(SOCIAL_PROVIDERS),
  idToken: z.string().min(20).max(4096),
  /** Apple only sends the name on the very first sign-in, to the app, not in the token */
  displayName: z.string().trim().min(1).max(100).optional(),
  locale: z.enum(SUPPORTED_LOCALES).default('en'),
  timezone: z.string().max(64).default('Asia/Baghdad'),
});

const Code = z.string().trim().regex(/^\d{6}$/, 'Must be 6 digits');

export const VerifyEmailBody = z.object({ code: Code });

export const ForgotPasswordBody = z.object({ email: z.string().trim().toLowerCase().email() });

export const ResetPasswordBody = z.object({
  email: z.string().trim().toLowerCase().email(),
  code: Code,
  password: z.string().min(8).max(128),
});

export type SocialInput = z.infer<typeof SocialBody>;
export type RegisterInput = z.infer<typeof RegisterBody>;
export type LoginInput = z.infer<typeof LoginBody>;
