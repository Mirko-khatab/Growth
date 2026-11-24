import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/preferences.dart';

abstract final class AppLocales {
  static const en = Locale('en');
  static const ar = Locale('ar');
  static const ckb = Locale('ckb');

  static const supported = [en, ar, ckb];

  /// Maps any device locale to one we support. Generic Kurdish ("ku") → Sorani.
  static Locale resolve(Locale? device) {
    final code = device?.languageCode;
    if (code == 'ku' || code == 'ckb') return ckb;
    if (code == 'ar') return ar;
    return en;
  }

  static String nativeName(Locale l) => switch (l.languageCode) {
        'ar' => 'العربية',
        'ckb' => 'کوردی',
        _ => 'English',
      };
}

/// The user's explicit choice; null = follow the device.
class LocaleController extends Notifier<Locale?> {
  static const _key = 'settings.locale';

  @override
  Locale? build() {
    final code = ref.watch(sharedPreferencesProvider).getString(_key);
    return code == null ? null : Locale(code);
  }

  Future<void> set(Locale? locale) async {
    final prefs = ref.read(sharedPreferencesProvider);
    if (locale == null) {
      await prefs.remove(_key);
    } else {
      await prefs.setString(_key, locale.languageCode);
    }
    state = locale;
  }
}

final localeControllerProvider = NotifierProvider<LocaleController, Locale?>(LocaleController.new);

/// The locale actually in use (explicit choice or resolved device locale).
final effectiveLocaleProvider = Provider<Locale>((ref) {
  return ref.watch(localeControllerProvider) ?? AppLocales.resolve(ui.PlatformDispatcher.instance.locale);
});

enum DigitStyle { western, eastern }

class DigitStyleController extends Notifier<DigitStyle> {
  static const _key = 'settings.digits';

  @override
  DigitStyle build() {
    final saved = ref.watch(sharedPreferencesProvider).getString(_key);
    return DigitStyle.values.firstWhere((d) => d.name == saved, orElse: () => DigitStyle.western);
  }

  Future<void> set(DigitStyle style) async {
    await ref.read(sharedPreferencesProvider).setString(_key, style.name);
    state = style;
  }
}

final digitStyleProvider = NotifierProvider<DigitStyleController, DigitStyle>(DigitStyleController.new);
