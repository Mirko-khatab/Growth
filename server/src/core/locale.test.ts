import { describe, expect, it } from 'vitest';
import { pickLocale, translate } from './locale';

describe('pickLocale', () => {
  it('falls back to en', () => {
    expect(pickLocale(undefined)).toBe('en');
    expect(pickLocale('fr-FR,de;q=0.8')).toBe('en');
  });

  it('respects q-values and region tags', () => {
    expect(pickLocale('en;q=0.5,ar-IQ;q=0.9')).toBe('ar');
    expect(pickLocale('ckb-IQ')).toBe('ckb');
  });

  it('maps generic Kurdish to Sorani', () => {
    expect(pickLocale('ku')).toBe('ckb');
  });
});

describe('translate', () => {
  it('uses the locale, then English, then anything', () => {
    expect(translate({ en: 'Hi', ckb: 'سڵاو' }, 'ckb')).toBe('سڵاو');
    expect(translate({ en: 'Hi' }, 'ar')).toBe('Hi');
    expect(translate({ ar: 'مرحبا' }, 'ckb')).toBe('مرحبا');
  });
});
