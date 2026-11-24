import { describe, expect, it } from 'vitest';
import { convert, convertWithPair, fromMinor, rateFromAmounts, toMinor } from './money';

describe('money', () => {
  it('parses decimals into minor units per currency', () => {
    expect(toMinor('12.34', 'USD')).toBe(1234n);
    expect(toMinor('12', 'USD')).toBe(1200n);
    expect(toMinor('12.5', 'USD')).toBe(1250n);
    expect(toMinor('15000', 'IQD')).toBe(15000n);
    expect(toMinor('-3.10', 'USD')).toBe(-310n);
  });

  it('rejects too many decimals and garbage', () => {
    expect(() => toMinor('1.234', 'USD')).toThrow();
    expect(() => toMinor('1.5', 'IQD')).toThrow();
    expect(() => toMinor('abc', 'USD')).toThrow();
  });

  it('formats minor units back to decimals', () => {
    expect(fromMinor(1234n, 'USD')).toBe('12.34');
    expect(fromMinor(5n, 'USD')).toBe('0.05');
    expect(fromMinor(-310n, 'USD')).toBe('-3.10');
    expect(fromMinor(148500n, 'IQD')).toBe('148500');
  });

  it('converts USD → IQD with a decimal rate', () => {
    // $100.00 at 1485.5 IQD/USD
    expect(convert({ amountMinor: 10000n, currency: 'USD' }, 'IQD', '1485.5')).toEqual({
      amountMinor: 148550n,
      currency: 'IQD',
    });
  });

  it('converts IQD → USD and rounds half away from zero', () => {
    // 1000 IQD at 1/1480 USD per IQD ≈ $0.6757 → 68 cents
    expect(convert({ amountMinor: 1000n, currency: 'IQD' }, 'USD', '0.000675675675')).toEqual({
      amountMinor: 68n,
      currency: 'USD',
    });
    expect(convert({ amountMinor: -1000n, currency: 'IQD' }, 'USD', '0.000675675675').amountMinor).toBe(-68n);
  });

  it('converts both directions of a pair exactly', () => {
    const pair = { base: 'USD' as const, quote: 'IQD' as const, rate: '1480' };
    expect(convertWithPair({ amountMinor: 10000n, currency: 'USD' }, 'IQD', pair).amountMinor).toBe(148000n);
    // 10,000,000 IQD / 1480 = 6756.756… USD → 675676 cents (no drift from a rounded inverse)
    expect(convertWithPair({ amountMinor: 10_000_000n, currency: 'IQD' }, 'USD', pair).amountMinor).toBe(675676n);
    expect(() => convertWithPair({ amountMinor: 1n, currency: 'USD' }, 'IQD', { base: 'IQD', quote: 'IQD', rate: '1' })).toThrow();
  });

  it('derives the rate from an actual exchange', () => {
    // gave $100, received 148,500 IQD
    expect(rateFromAmounts({ amountMinor: 10000n, currency: 'USD' }, { amountMinor: 148500n, currency: 'IQD' })).toBe('1485.00000000');
    expect(rateFromAmounts({ amountMinor: 1n, currency: 'IQD' }, { amountMinor: 1n, currency: 'USD' })).toBe('0.01000000');
  });

  it('is a no-op for same currency', () => {
    const m = { amountMinor: 42n, currency: 'USD' as const };
    expect(convert(m, 'USD', '1')).toBe(m);
  });
});
