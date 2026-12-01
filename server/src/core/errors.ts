/**
 * Errors are identified by a stable machine-readable `code`.
 * The app translates codes into the user's language — the API never sends UI sentences.
 */
export const ErrorCode = {
  VALIDATION_FAILED: 'VALIDATION_FAILED',
  UNAUTHENTICATED: 'UNAUTHENTICATED',
  TOKEN_EXPIRED: 'TOKEN_EXPIRED',
  INVALID_CREDENTIALS: 'INVALID_CREDENTIALS',
  EMAIL_TAKEN: 'EMAIL_TAKEN',
  /** wrong, expired or used-up one-time email code */
  INVALID_CODE: 'INVALID_CODE',
  EMAIL_NOT_VERIFIED: 'EMAIL_NOT_VERIFIED',
  FORBIDDEN: 'FORBIDDEN',
  FEATURE_LOCKED: 'FEATURE_LOCKED',
  LIMIT_REACHED: 'LIMIT_REACHED',
  NOT_FOUND: 'NOT_FOUND',
  CONFLICT: 'CONFLICT',
  RATE_LIMITED: 'RATE_LIMITED',
  INTERNAL: 'INTERNAL',
} as const;

export type ErrorCode = (typeof ErrorCode)[keyof typeof ErrorCode];

export class AppError extends Error {
  constructor(
    readonly code: ErrorCode,
    readonly status: number,
    message?: string,
    readonly details?: unknown,
  ) {
    super(message ?? code);
    this.name = 'AppError';
  }

  static badRequest(details?: unknown) {
    return new AppError(ErrorCode.VALIDATION_FAILED, 400, 'Validation failed', details);
  }
  /** a 400 that carries its own specific code, e.g. INVALID_CODE */
  static badRequestCode(code: ErrorCode) {
    return new AppError(code, 400);
  }
  static unauthenticated(code: ErrorCode = ErrorCode.UNAUTHENTICATED) {
    return new AppError(code, 401);
  }
  static forbidden() {
    return new AppError(ErrorCode.FORBIDDEN, 403);
  }
  static notFound(resource = 'resource') {
    return new AppError(ErrorCode.NOT_FOUND, 404, `${resource} not found`, { resource });
  }
  static conflict(code: ErrorCode = ErrorCode.CONFLICT, details?: unknown) {
    return new AppError(code, 409, code, details);
  }
  static featureLocked(feature: string) {
    return new AppError(ErrorCode.FEATURE_LOCKED, 402, `Feature ${feature} requires an upgrade`, { feature });
  }
  static limitReached(feature: string, limit: number) {
    return new AppError(ErrorCode.LIMIT_REACHED, 402, `Limit of ${limit} reached for ${feature}`, { feature, limit });
  }
}
