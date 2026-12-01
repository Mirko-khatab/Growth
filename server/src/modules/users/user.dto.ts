import type { User } from '@prisma/client';

/** Public shape of a user — never leaks the password hash. */
export function toUserDto(user: User) {
  return {
    id: user.id,
    email: user.email,
    displayName: user.displayName,
    locale: user.locale,
    reportingCurrency: user.reportingCurrency,
    timezone: user.timezone,
    isAdmin: user.role === 'admin',
    /** false for Google / Apple-only accounts */
    hasPassword: user.passwordHash !== null,
    emailVerified: user.emailVerifiedAt !== null,
    createdAt: user.createdAt.toISOString(),
  };
}

export type UserDto = ReturnType<typeof toUserDto>;
