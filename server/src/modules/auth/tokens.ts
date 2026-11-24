import { createHash, randomBytes } from 'node:crypto';
import { SignJWT, errors as joseErrors, jwtVerify } from 'jose';
import { env } from '../../config/env';
import { AppError, ErrorCode } from '../../core/errors';

const secret = new TextEncoder().encode(env.JWT_ACCESS_SECRET);
const ISSUER = 'growth-api';

export async function signAccessToken(userId: string): Promise<string> {
  return new SignJWT({})
    .setProtectedHeader({ alg: 'HS256' })
    .setSubject(userId)
    .setIssuer(ISSUER)
    .setIssuedAt()
    .setExpirationTime(`${env.ACCESS_TOKEN_TTL_SECONDS}s`)
    .sign(secret);
}

export async function verifyAccessToken(token: string): Promise<string> {
  try {
    const { payload } = await jwtVerify(token, secret, { issuer: ISSUER, algorithms: ['HS256'] });
    if (!payload.sub) throw AppError.unauthenticated();
    return payload.sub;
  } catch (err) {
    if (err instanceof joseErrors.JWTExpired) throw AppError.unauthenticated(ErrorCode.TOKEN_EXPIRED);
    throw AppError.unauthenticated();
  }
}

/** Opaque refresh token: random, only its hash is persisted. */
export function generateRefreshToken(): { raw: string; hash: string } {
  const raw = randomBytes(48).toString('base64url');
  return { raw, hash: hashToken(raw) };
}

export function hashToken(raw: string): string {
  return createHash('sha256').update(raw).digest('hex');
}

export function refreshExpiry(now = new Date()): Date {
  return new Date(now.getTime() + env.REFRESH_TOKEN_TTL_DAYS * 24 * 60 * 60 * 1000);
}
