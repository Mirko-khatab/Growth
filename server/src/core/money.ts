/**
 * Money is always an integer amount of the currency's minor unit plus a currency code.
 * Floats are never used for stored amounts.
 *
 *   USD: 2 decimals → $12.34 is 1234
 *   IQD: 0 decimals → 15,000 IQD is 15000 (fils are no longer in circulation)
 */
export const SUPPORTED_CURRENCIES = ['USD', 'IQD'] as const;
export type Currency = (typeof SUPPORTED_CURRENCIES)[number];

export const CURRENCY_DECIMALS: Record<Currency, number> = { USD: 2, IQD: 0 };

export interface Money {
  amountMinor: bigint;
  currency: Currency;
}

export function isCurrency(code: string): code is Currency {
  return (SUPPORTED_CURRENCIES as readonly string[]).includes(code);
}

/** "12.34" + USD → 1234n. Rejects more decimals than the currency allows. */
export function toMinor(decimal: string, currency: Currency): bigint {
  const decimals = CURRENCY_DECIMALS[currency];
  const match = /^(-)?(\d+)(?:\.(\d+))?$/.exec(decimal.trim());
  if (!match) throw new Error(`Invalid amount: ${decimal}`);
  const [, sign, whole, frac = ''] = match;
  if (frac.length > decimals) throw new Error(`${currency} allows at most ${decimals} decimals`);
  const minor = BigInt(whole! + frac.padEnd(decimals, '0'));
  return sign ? -minor : minor;
}

/** 1234n + USD → "12.34" */
export function fromMinor(amountMinor: bigint, currency: Currency): string {
  const decimals = CURRENCY_DECIMALS[currency];
  const negative = amountMinor < 0n;
  const digits = (negative ? -amountMinor : amountMinor).toString().padStart(decimals + 1, '0');
  const whole = decimals ? digits.slice(0, -decimals) : digits;
  const frac = decimals ? `.${digits.slice(-decimals)}` : '';
  return `${negative ? '-' : ''}${whole}${frac}`;
}

/**
 * Converts using a rate expressed as "1 unit of `from` = `rate` units of `to`"
 * (e.g. USD→IQD 1485.5). The rate is a decimal string to keep full precision.
 * Result is rounded half-away-from-zero to the target currency's minor unit.
 */
export function convert(money: Money, to: Currency, rate: string): Money {
  if (money.currency === to) return money;
  const [rateInt, rateScale] = decimalToScaledInt(rate);
  const fromScale = 10n ** BigInt(CURRENCY_DECIMALS[money.currency]);
  const toScale = 10n ** BigInt(CURRENCY_DECIMALS[to]);
  const numerator = money.amountMinor * rateInt * toScale;
  const denominator = rateScale * fromScale;
  return { amountMinor: divRound(numerator, denominator), currency: to };
}

/** 1 `base` = `rate` `quote`, e.g. { base: 'USD', quote: 'IQD', rate: '1480' } */
export interface FxPair {
  base: Currency;
  quote: Currency;
  rate: string;
}

/**
 * Converts in either direction of a pair, exactly: base→quote multiplies, quote→base divides.
 * (Storing a rounded inverse like 1/1480 would drift by cents on large amounts.)
 */
export function convertWithPair(money: Money, to: Currency, pair: FxPair): Money {
  if (money.currency === to) return money;
  if (pair.base === money.currency && pair.quote === to) return convert(money, to, pair.rate);
  if (pair.base !== to || pair.quote !== money.currency) {
    throw new Error(`Pair ${pair.base}/${pair.quote} cannot convert ${money.currency} to ${to}`);
  }
  const [rateInt, rateScale] = decimalToScaledInt(pair.rate);
  const fromScale = 10n ** BigInt(CURRENCY_DECIMALS[money.currency]);
  const toScale = 10n ** BigInt(CURRENCY_DECIMALS[to]);
  return { amountMinor: divRound(money.amountMinor * rateScale * toScale, rateInt * fromScale), currency: to };
}

/**
 * The rate implied by an actual exchange: gave `base`, received `quote` → "1 base = x quote",
 * as a decimal string with 8 fractional digits (matches DECIMAL(20,8)).
 */
export function rateFromAmounts(base: Money, quote: Money): string {
  if (base.amountMinor <= 0n || quote.amountMinor <= 0n) throw new Error('Amounts must be positive');
  const scale = 10n ** 8n;
  const numerator = quote.amountMinor * 10n ** BigInt(CURRENCY_DECIMALS[base.currency]) * scale;
  const denominator = base.amountMinor * 10n ** BigInt(CURRENCY_DECIMALS[quote.currency]);
  const scaled = divRound(numerator, denominator).toString().padStart(9, '0');
  return `${scaled.slice(0, -8)}.${scaled.slice(-8)}`;
}

function decimalToScaledInt(value: string): [bigint, bigint] {
  const match = /^(\d+)(?:\.(\d+))?$/.exec(value.trim());
  if (!match) throw new Error(`Invalid rate: ${value}`);
  const [, whole, frac = ''] = match;
  const scaled = BigInt(whole! + frac);
  if (scaled === 0n) throw new Error('Rate must be positive');
  return [scaled, 10n ** BigInt(frac.length)];
}

function divRound(n: bigint, d: bigint): bigint {
  const q = n / d;
  const r = n % d;
  if (r === 0n) return q;
  const twice = (r < 0n ? -r : r) * 2n;
  if (twice >= d) return n < 0n ? q - 1n : q + 1n;
  return q;
}
