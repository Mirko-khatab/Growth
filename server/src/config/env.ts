import 'dotenv/config';
import { z } from 'zod';

const EnvSchema = z.object({
  NODE_ENV: z.enum(['development', 'test', 'production']).default('development'),
  PORT: z.coerce.number().int().positive().default(4000),
  LOG_LEVEL: z.enum(['fatal', 'error', 'warn', 'info', 'debug', 'trace', 'silent']).default('info'),
  DATABASE_URL: z.string().url(),
  JWT_ACCESS_SECRET: z.string().min(32, 'JWT_ACCESS_SECRET must be at least 32 characters'),
  ACCESS_TOKEN_TTL_SECONDS: z.coerce.number().int().positive().default(900),
  REFRESH_TOKEN_TTL_DAYS: z.coerce.number().int().positive().default(60),
  CORS_ORIGINS: z.string().default('*'),

  // ── Google / Apple sign-in (comma-separated OAuth client ids; unset = button hidden) ──
  /** the Web, Android and iOS client ids from Google Cloud → Credentials */
  GOOGLE_CLIENT_IDS: z.string().optional(),
  /** the iOS bundle id (app.growth), plus a Services ID if web sign-in is added */
  APPLE_CLIENT_IDS: z.string().optional(),

  // ── email (verification / password-reset codes) — unset key = codes are only logged ──
  RESEND_API_KEY: z.string().optional(),
  /** a sender on a domain verified in Resend */
  MAIL_FROM: z.string().default('Growth <no-reply@mirkokawa.dev>'),

  // ── billing (all optional: a method only appears in the app once configured) ──
  /** shared secret RevenueCat sends in the Authorization header of its webhooks */
  REVENUECAT_WEBHOOK_AUTH: z.string().min(16).optional(),
  /** where users send local payments, shown in the app */
  PAY_FIB_ACCOUNT: z.string().optional(),
  PAY_ZAINCASH_NUMBER: z.string().optional(),
  PAY_FASTPAY_NUMBER: z.string().optional(),
  /** e.g. "Pay in person at …" — enables the cash option */
  PAY_CASH_NOTE: z.string().optional(),
});

export type Env = z.infer<typeof EnvSchema>;

function loadEnv(): Env {
  const parsed = EnvSchema.safeParse(process.env);
  if (!parsed.success) {
    const issues = parsed.error.issues.map((i) => `  - ${i.path.join('.')}: ${i.message}`).join('\n');
    throw new Error(`Invalid environment configuration:\n${issues}`);
  }
  return parsed.data;
}

export const env = loadEnv();
export const isProd = env.NODE_ENV === 'production';
