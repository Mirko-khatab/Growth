import type { NextFunction, Request, RequestHandler, Response } from 'express';
import { ZodError, type ZodTypeAny, type z } from 'zod';
import { Prisma } from '@prisma/client';
import { AppError, ErrorCode } from './errors';
import { logger } from './logger';

/** Successful responses are always `{ data }` (+ optional `meta` for pagination). */
export function ok<T>(res: Response, data: T, status = 200, meta?: Record<string, unknown>) {
  return res.status(status).json(meta ? { data, meta } : { data });
}

export function created<T>(res: Response, data: T) {
  return ok(res, data, 201);
}

type Schemas = { body?: ZodTypeAny; query?: ZodTypeAny; params?: ZodTypeAny };
type Infer<S, K extends keyof Schemas> = S extends Record<K, infer T extends ZodTypeAny> ? z.infer<T> : unknown;

export type ValidatedRequest<S extends Schemas> = Request & {
  valid: { body: Infer<S, 'body'>; query: Infer<S, 'query'>; params: Infer<S, 'params'> };
};

/**
 * Wraps a handler with Zod validation and async error forwarding.
 *
 *   router.post('/', handle({ body: CreateHabit }, async (req, res) => { req.valid.body … }))
 */
export function handle<S extends Schemas>(
  schemas: S,
  fn: (req: ValidatedRequest<S>, res: Response) => Promise<unknown>,
): RequestHandler {
  return async (req, res, next) => {
    try {
      const valid = {
        body: schemas.body ? schemas.body.parse(req.body) : undefined,
        query: schemas.query ? schemas.query.parse(req.query) : undefined,
        params: schemas.params ? schemas.params.parse(req.params) : undefined,
      };
      (req as ValidatedRequest<S>).valid = valid as ValidatedRequest<S>['valid'];
      await fn(req as ValidatedRequest<S>, res);
    } catch (err) {
      next(err);
    }
  };
}

export function notFoundHandler(req: Request, _res: Response, next: NextFunction) {
  next(AppError.notFound(`route ${req.method} ${req.path}`));
}

export function errorHandler(err: unknown, req: Request, res: Response, _next: NextFunction) {
  const appError = toAppError(err);
  if (appError.status >= 500) {
    logger.error({ err, path: req.path }, 'Unhandled error');
  }
  res.status(appError.status).json({
    error: { code: appError.code, message: appError.message, details: appError.details },
  });
}

function toAppError(err: unknown): AppError {
  if (err instanceof AppError) return err;
  if (err instanceof ZodError) {
    return AppError.badRequest(err.issues.map((i) => ({ path: i.path.join('.'), code: i.code, message: i.message })));
  }
  if (err instanceof Prisma.PrismaClientKnownRequestError) {
    if (err.code === 'P2002') return AppError.conflict(ErrorCode.CONFLICT, { target: err.meta?.target });
    if (err.code === 'P2025') return AppError.notFound();
  }
  // express.json() parse failures
  if (err instanceof SyntaxError && 'body' in err) return AppError.badRequest('Malformed JSON');
  return new AppError(ErrorCode.INTERNAL, 500, 'Internal server error');
}
