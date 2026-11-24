import { describe, expect, it } from 'vitest';
import type { FxPair } from '../../core/money';
import { buildReport, granularityFor, netWorth, valueIn, type AmountGroup } from './finance.domain';

const at = (rate: string): FxPair => ({ base: 'USD', quote: 'IQD', rate });

describe('valueIn', () => {
  it('passes same-currency amounts through and converts otherwise', () => {
    expect(valueIn(-500n, 'USD', 'USD', null)).toBe(-500n);
    expect(valueIn(-14800n, 'IQD', 'USD', at('1480'))).toBe(-1000n);
    expect(valueIn(1000n, 'USD', 'IQD', at('1480'))).toBe(14800n);
  });

  it('returns null when a rate is needed but missing', () => {
    expect(valueIn(1000n, 'USD', 'IQD', null)).toBeNull();
  });
});

describe('buildReport', () => {
  // salary in USD at 1480; groceries in IQD; the dinar weakened to 1500 since
  const groups: AmountGroup[] = [
    { date: '2026-11-01', type: 'income', categoryId: 'salary', currency: 'USD', amountMinor: 100000n, fx: at('1480') },
    { date: '2026-11-02', type: 'expense', categoryId: 'groceries', currency: 'IQD', amountMinor: -148000n, fx: at('1480') },
    { date: '2026-11-02', type: 'expense', categoryId: 'fuel', currency: 'USD', amountMinor: -2500n, fx: at('1480') },
    { date: '2026-11-03', type: 'expense', categoryId: 'groceries', currency: 'IQD', amountMinor: -14800n, fx: null },
  ];

  it('values the past at historical rates', () => {
    const r = buildReport(groups, { target: 'USD', valuation: 'historical', current: at('1500'), from: '2026-11-01', to: '2026-11-03' });
    expect(r.totals.incomeMinor).toBe(100000n);
    // 148,000 IQD @1480 = $100.00; 14,800 IQD has no snapshot → falls back to current 1500 = $9.87
    expect(r.totals.expenseMinor).toBe(10000n + 2500n + 987n);
    expect(r.series).toEqual([
      { period: '2026-11-01', incomeMinor: 100000n, expenseMinor: 0n },
      { period: '2026-11-02', incomeMinor: 0n, expenseMinor: 12500n },
      { period: '2026-11-03', incomeMinor: 0n, expenseMinor: 987n },
    ]);
    expect(r.byCategory[0]).toMatchObject({ categoryId: 'groceries', kind: 'expense', amountMinor: 10987n });
    expect(r.byCategory.at(-1)).toMatchObject({ categoryId: 'salary', kind: 'income', share: 1 });
  });

  it('values everything at the current rate when asked', () => {
    const r = buildReport(groups, { target: 'IQD', valuation: 'current', current: at('1500'), from: '2026-11-01', to: '2026-11-03' });
    expect(r.totals.incomeMinor).toBe(1_500_000n);
    expect(r.totals.expenseMinor).toBe(148000n + 37500n + 14800n);
  });

  it('counts amounts it could not convert instead of guessing', () => {
    const r = buildReport(groups, { target: 'IQD', valuation: 'current', current: null, from: '2026-11-01', to: '2026-11-03' });
    expect(r.unconverted).toBe(2); // the two USD groups
    expect(r.totals.expenseMinor).toBe(148000n + 14800n);
  });

  it('switches to monthly buckets for long ranges', () => {
    expect(granularityFor('2026-01-01', '2026-02-15')).toBe('day');
    expect(granularityFor('2026-01-01', '2026-12-31')).toBe('month');
    const r = buildReport([], { target: 'USD', valuation: 'current', current: null, from: '2026-01-01', to: '2026-12-31' });
    expect(r.series).toHaveLength(12);
    expect(r.series[0]!.period).toBe('2026-01');
  });
});

describe('netWorth', () => {
  it('sums wallets across currencies', () => {
    const r = netWorth(
      [
        { currency: 'USD', balanceMinor: 50000n },
        { currency: 'IQD', balanceMinor: 740000n },
      ],
      'USD',
      at('1480'),
    );
    expect(r).toEqual({ totalMinor: 100000n, unconverted: 0 });
  });
});
