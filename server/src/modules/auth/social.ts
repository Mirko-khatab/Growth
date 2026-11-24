import { createRemoteJWKSet, jwtVerify, type JWTPayload } from 'jose';
import { env } from '../../config/env';
import { AppError, ErrorCode } from '../../core/errors';

export const SOCIAL_PROVIDERS = ['google', 'apple'] as const;
export type SocialProvider = (typeof SOCIAL_PROVIDERS)[number];

/** Who the provider says signed in. `email` is only set when the provider verified it. */
export interface SocialIdentity {
  provider: SocialProvider;
  subject: string;
  email: string | null;
  name: string | null;
}

/** Checks an ID token from the app's Google / Apple sign-in. Injected so tests don't call the providers. */
export interface SocialVerifier {
  verify(provider: SocialProvider, idToken: string): Promise<SocialIdentity>;
}

const PROVIDERS = {
  google: {
    jwks: 'https://www.googleapis.com/oauth2/v3/certs',
    issuer: ['https://accounts.google.com', 'accounts.google.com'],
    audiences: () => env.GOOGLE_CLIENT_IDS,
  },
  apple: {
    jwks: 'https://appleid.apple.com/auth/keys',
    issuer: ['https://appleid.apple.com'],
    audiences: () => env.APPLE_CLIENT_IDS,
  },
} as const;

const list = (csv: string | undefined) => csv?.split(',').map((s) => s.trim()).filter(Boolean) ?? [];

/** true when the server has client ids for this provider (otherwise the app hides its button). */
export const isSocialEnabled = (p: SocialProvider) => list(PROVIDERS[p].audiences()).length > 0;

// Apple sends email_verified as a string, Google as a boolean
const verified = (v: unknown) => v === true || v === 'true';

export function createSocialVerifier(): SocialVerifier {
  // fetched lazily, cached and rotated by jose
  const keySets = {
    google: createRemoteJWKSet(new URL(PROVIDERS.google.jwks)),
    apple: createRemoteJWKSet(new URL(PROVIDERS.apple.jwks)),
  };

  return {
    async verify(provider, idToken) {
      const audience = list(PROVIDERS[provider].audiences());
      if (audience.length === 0) throw new AppError(ErrorCode.FORBIDDEN, 503, `${provider} sign-in is not configured`);

      let payload: JWTPayload;
      try {
        ({ payload } = await jwtVerify(idToken, keySets[provider], {
          issuer: [...PROVIDERS[provider].issuer],
          audience,
        }));
      } catch {
        throw new AppError(ErrorCode.INVALID_CREDENTIALS, 401);
      }
      if (!payload.sub) throw new AppError(ErrorCode.INVALID_CREDENTIALS, 401);

      const email = typeof payload.email === 'string' && verified(payload.email_verified) ? payload.email.toLowerCase() : null;
      return { provider, subject: payload.sub, email, name: typeof payload.name === 'string' ? payload.name : null };
    },
  };
}
