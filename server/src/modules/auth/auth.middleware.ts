import type { NextFunction, Request, Response } from 'express';
import { AppError } from '../../core/errors';
import { verifyAccessToken } from './tokens';

export async function requireAuth(req: Request, _res: Response, next: NextFunction) {
  try {
    const header = req.header('authorization') ?? '';
    const [scheme, token] = header.split(' ');
    if (scheme?.toLowerCase() !== 'bearer' || !token) throw AppError.unauthenticated();
    req.userId = await verifyAccessToken(token);
    next();
  } catch (err) {
    next(err);
  }
}

/** Use after requireAuth inside handlers to get a non-optional user id. */
export function currentUserId(req: Request): string {
  if (!req.userId) throw AppError.unauthenticated();
  return req.userId;
}
