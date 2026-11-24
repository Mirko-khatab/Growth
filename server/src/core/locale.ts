import type { NextFunction, Request, Response } from 'express';

export const SUPPORTED_LOCALES = ['en', 'ar', 'ckb'] as const;
export type Locale = (typeof SUPPORTED_LOCALES)[number];

/** Picks the first supported language from an Accept-Language header (q-values respected). */
export function pickLocale(header: string | undefined, fallback: Locale = 'en'): Locale {
  if (!header) return fallback;
  const candidates = header
    .split(',')
    .map((part) => {
      const [tag = '', ...params] = part.trim().split(';');
      const q = params.find((p) => p.trim().startsWith('q='));
      return { tag: tag.toLowerCase(), q: q ? Number(q.split('=')[1]) : 1 };
    })
    .sort((a, b) => b.q - a.q);

  for (const { tag } of candidates) {
    const base = tag.split('-')[0];
    // "ku" is the macro-language; in Iraq that almost always means Sorani (ckb)
    const normalized = base === 'ku' ? 'ckb' : base;
    if ((SUPPORTED_LOCALES as readonly string[]).includes(normalized ?? '')) return normalized as Locale;
  }
  return fallback;
}

export function localeMiddleware(req: Request, _res: Response, next: NextFunction) {
  req.locale = pickLocale(req.header('accept-language'));
  next();
}

/** For server-stored content (quotes, preset reasons, categories): `{ en: '…', ar: '…', ckb: '…' }` */
export type Translations = Partial<Record<Locale, string>>;

export function translate(t: Translations, locale: Locale): string {
  return t[locale] ?? t.en ?? Object.values(t)[0] ?? '';
}
