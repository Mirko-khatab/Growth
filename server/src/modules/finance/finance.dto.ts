import type { ExchangeRate, FinanceCategory, Prisma, Transaction, Wallet } from '@prisma/client';
import { dbDateToLocal } from '../../core/dates';
import { translate, type Locale, type Translations } from '../../core/locale';
import type { Currency, FxPair } from '../../core/money';

/** Money on the wire: minor units as a string (BigInt → JSON) + currency. */
export const money = (amountMinor: bigint, currency: string) => ({ amountMinor, currency });

/** Prisma Decimal → plain decimal string without exponent or trailing zeros ("1480", "1485.5"). */
export function decimalString(d: Prisma.Decimal): string {
  const fixed = d.toFixed();
  return fixed.includes('.') ? fixed.replace(/\.?0+$/, '') : fixed;
}

export function pairOf(r: Pick<ExchangeRate, 'base' | 'quote' | 'rate'> | null): FxPair | null {
  return r ? { base: r.base as Currency, quote: r.quote as Currency, rate: decimalString(r.rate) } : null;
}

/** The snapshot columns stored on each transaction. */
export function snapshotColumns(pair: FxPair | null) {
  return { fxBase: pair?.base ?? null, fxQuote: pair?.quote ?? null, fxRate: pair?.rate ?? null };
}

export function snapshotOf(t: Pick<Transaction, 'fxBase' | 'fxQuote' | 'fxRate'>): FxPair | null {
  return t.fxBase && t.fxQuote && t.fxRate
    ? { base: t.fxBase as Currency, quote: t.fxQuote as Currency, rate: decimalString(t.fxRate) }
    : null;
}

export const toRateDto = (r: ExchangeRate) => ({
  id: r.id,
  base: r.base,
  quote: r.quote,
  rate: decimalString(r.rate),
  effectiveAt: r.effectiveAt.toISOString(),
  source: r.source,
});

export const categoryLabel = (c: FinanceCategory, locale: Locale) =>
  c.name ?? translate((c.labels as Translations | null) ?? {}, locale);

export const toCategoryDto = (c: FinanceCategory, locale: Locale) => ({
  id: c.id,
  key: c.key,
  kind: c.kind,
  label: categoryLabel(c, locale),
  icon: c.icon,
  custom: c.userId !== null,
});

export const toWalletDto = (w: Wallet, balanceMinor: bigint) => ({
  id: w.id,
  name: w.name,
  currency: w.currency,
  type: w.type,
  icon: w.icon,
  color: w.color,
  sortOrder: w.sortOrder,
  archived: w.archivedAt !== null,
  initialBalance: money(w.initialBalanceMinor, w.currency),
  balance: money(balanceMinor, w.currency),
});

export const toTransactionDto = (t: Transaction & { category: FinanceCategory | null }, locale: Locale) => ({
  id: t.id,
  walletId: t.walletId,
  type: t.type,
  amount: money(t.amountMinor, t.currency),
  category: t.category && !t.category.deletedAt ? toCategoryDto(t.category, locale) : null,
  note: t.note,
  occurredAt: t.occurredAt.toISOString(),
  date: dbDateToLocal(t.date),
  transferId: t.transferId,
});

export type TransactionDto = ReturnType<typeof toTransactionDto>;
