import type { Entitlements } from '../entitlements/features';

declare global {
  namespace Express {
    interface Request {
      /** set by requireAuth */
      userId?: string;
      /** memoized by loadEntitlements / requireFeature */
      entitlements?: Entitlements;
      /** best match from Accept-Language: en | ar | ckb */
      locale: 'en' | 'ar' | 'ckb';
    }
  }
}

export {};
