import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:growth/core/design_system/widgets/fire_streak.dart';
import 'package:growth/core/entitlements/entitlements.dart';
import 'package:growth/core/l10n/locale_controller.dart';
import 'package:growth/core/utils/digits.dart';

void main() {
  group('localizeDigits', () {
    test('keeps western digits untouched', () {
      expect(localizeDigits('12 days', DigitStyle.western), '12 days');
    });
    test('converts to eastern arabic digits', () {
      expect(localizeDigits('2026-11-24', DigitStyle.eastern), '٢٠٢٦-١١-٢٤');
    });
  });

  group('AppLocales.resolve', () {
    test('maps Kurdish variants to Sorani and falls back to English', () {
      expect(AppLocales.resolve(const Locale('ku')), AppLocales.ckb);
      expect(AppLocales.resolve(const Locale('ar', 'IQ')), AppLocales.ar);
      expect(AppLocales.resolve(const Locale('fr')), AppLocales.en);
      expect(AppLocales.resolve(null), AppLocales.en);
    });
  });

  test('StreakTier picks the highest tier reached', () {
    expect(StreakTier.forDays(0), StreakTier.none);
    expect(StreakTier.forDays(6), StreakTier.spark);
    expect(StreakTier.forDays(7), StreakTier.flame);
    expect(StreakTier.forDays(400), StreakTier.legend);
  });

  test('Entitlements parse server JSON and enforce limits', () {
    final ent = Entitlements.fromJson({
      'planId': 'free',
      'entitlements': {
        'habits.max': {'enabled': true, 'limit': 3},
        'reports.advanced': {'enabled': false, 'limit': null},
      },
    });
    expect(ent.isPro, isFalse);
    expect(ent.canAddMore(Feature.habitsMax, 2), isTrue);
    expect(ent.canAddMore(Feature.habitsMax, 3), isFalse);
    expect(ent.can(Feature.reportsAdvanced), isFalse);
    expect(ent.can(Feature.exportData), isFalse); // missing → locked
  });
}
