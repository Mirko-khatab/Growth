/**
 * Pure finance logic: valuing amounts across currencies and turning pre-aggregated
 * groups (from one SQL GROUP BY) into report numbers. No DB, no HTTP.
 */
import { addDays, daysBetween, type LocalDate } from '../../core/dates';
import { convertWithPair, isCurrency, type Currency, type FxPair } from '../../core/money';

/** Rates are stored canonically as 1 USD = x IQD. */
export const FX_BASE: Currency = 'USD';
export const FX_QUOTE: Currency = 'IQD';

/**
 * historical: each amount at the rate that applied when it happened (what it cost then)
 * current:    everything at today's rate (what it's worth now)
 */
export type Valuation = 'historical' | 'current';

/** Value an amount in `target`; null when currencies differ and no rate is known. */
export function valueIn(amountMinor: bigint, currency: string, target: Currency, pair: FxPair | null): bigint | null {
  if (currency === target) return amountMinor;
  if (!pair || !isCurrency(currency)) return null;
  return convertWithPair({ amountMinor, currency }, target, pair).amountMinor;
}

/** One row of `GROUP BY date, type, category, currency, fx snapshot` with SUM(amount). */
export interface AmountGroup {
  date: LocalDate;
  type: 'income' | 'expense';
  categoryId: string | null;
  currency: string;
  /** signed sum: income > 0, expense < 0 */
  amountMinor: bigint;
  fx: FxPair | null;
}

export interface ReportOptions {
  target: Currency;
  valuation: Valuation;
  current: FxPair | null;
  from: LocalDate;
  to: LocalDate;
}

export interface FinanceReport {
  granularity: 'day' | 'month';
  totals: { incomeMinor: bigint; expenseMinor: bigint; netMinor: bigint };
  byCategory: { categoryId: string | null; kind: 'income' | 'expense'; amountMinor: bigint; share: number }[];
  series: { period: string; incomeMinor: bigint; expenseMinor: bigint }[];
  /** groups that couldn't be converted because no exchange rate exists yet */
  unconverted: number;
}

/** Day buckets up to ~2 months, month buckets beyond — keeps charts readable. */
export function granularityFor(from: LocalDate, to: LocalDate): 'day' | 'month' {
  return daysBetween(from, to) <= 62 ? 'day' : 'month';
}

export function buildReport(groups: readonly AmountGroup[], opts: ReportOptions): FinanceReport {
  const granularity = granularityFor(opts.from, opts.to);
  const periodOf = (d: LocalDate) => (granularity === 'day' ? d : d.slice(0, 7));

  // pre-fill every period so the chart shows empty days/months as zero, not gaps
  const series = new Map<string, { incomeMinor: bigint; expenseMinor: bigint }>();
  for (let d = opts.from; daysBetween(d, opts.to) >= 0; d = addDays(d, 1)) {
    if (!series.has(periodOf(d))) series.set(periodOf(d), { incomeMinor: 0n, expenseMinor: 0n });
  }

  const categories = new Map<string, { categoryId: string | null; kind: 'income' | 'expense'; amountMinor: bigint }>();
  let incomeMinor = 0n;
  let expenseMinor = 0n;
  let unconverted = 0;

  for (const g of groups) {
    const pair = opts.valuation === 'historical' ? (g.fx ?? opts.current) : opts.current;
    const signed = valueIn(g.amountMinor, g.currency, opts.target, pair);
    if (signed === null) {
      unconverted++;
      continue;
    }
    const value = signed < 0n ? -signed : signed;
    const bucket = series.get(periodOf(g.date));
    if (g.type === 'income') {
      incomeMinor += value;
      if (bucket) bucket.incomeMinor += value;
    } else {
      expenseMinor += value;
      if (bucket) bucket.expenseMinor += value;
    }
    const key = `${g.type}:${g.categoryId ?? ''}`;
    const cat = categories.get(key) ?? { categoryId: g.categoryId, kind: g.type, amountMinor: 0n };
    cat.amountMinor += value;
    categories.set(key, cat);
  }

  const shareOf = (amount: bigint, kind: 'income' | 'expense') => {
    const total = kind === 'income' ? incomeMinor : expenseMinor;
    return total === 0n ? 0 : Number((amount * 10000n) / total) / 10000;
  };

  return {
    granularity,
    totals: { incomeMinor, expenseMinor, netMinor: incomeMinor - expenseMinor },
    byCategory: [...categories.values()]
      .map((c) => ({ ...c, share: shareOf(c.amountMinor, c.kind) }))
      // expenses first, then largest first within each kind
      .sort((a, b) => (a.kind !== b.kind ? (a.kind === 'expense' ? -1 : 1) : Math.sign(Number(b.amountMinor - a.amountMinor)))),
    series: [...series.entries()].map(([period, v]) => ({ period, ...v })),
    unconverted,
  };
}

/** Sum of wallet balances in `target` at the current rate. */
export function netWorth(balances: readonly { currency: string; balanceMinor: bigint }[], target: Currency, current: FxPair | null) {
  let totalMinor = 0n;
  let unconverted = 0;
  for (const b of balances) {
    const v = valueIn(b.balanceMinor, b.currency, target, current);
    if (v === null) unconverted++;
    else totalMinor += v;
  }
  return { totalMinor, unconverted };
}
