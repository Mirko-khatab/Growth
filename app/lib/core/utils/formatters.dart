import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/generated/app_localizations.dart';
import '../l10n/locale_controller.dart';
import 'digits.dart';
import 'money.dart';

/// One object that knows the user's language + digit preference, so widgets never
/// format numbers, money or durations by hand.
class Fmt {
  const Fmt(this.l10n, this.languageCode, this.digits);

  final AppLocalizations l10n;
  final String languageCode;
  final DigitStyle digits;

  String n(Object value) => localizeDigits(value.toString(), digits);

  String percent(double ratio) => n('${(ratio * 100).round()}%');

  /// Keeps "+1" / "−0.6 kg" intact inside right-to-left text (LRI … PDI isolate),
  /// otherwise Arabic / Kurdish layout renders them as "1+".
  String ltr(String s) => '\u2066$s\u2069';

  /// "+5", "-0.6 kg" — signed, decimals trimmed, and direction-safe.
  String signed(num v, [String suffix = '']) =>
      ltr(n('${v > 0 ? '+' : ''}${v is int ? '$v' : decimal(v.toDouble())}$suffix'));

  /// 6 → "6", 72.5 → "72.5", 0.25 → "0.25" (at most two decimals, no trailing zeros)
  String decimal(double v) {
    final fixed = v.toStringAsFixed(2);
    return n(fixed.contains('.') ? fixed.replaceFirst(RegExp(r'\.?0+$'), '') : fixed);
  }

  String money(Money m) => n(m.format(languageCode));

  /// 2d 4h 31m
  String dhm(Duration d) => n(l10n.durationDhm(d.inDays, d.inHours % 24, d.inMinutes % 60));

  /// 41h 20m — for "time won back"
  String hm(int totalMinutes) => n(l10n.durationHm(totalMinutes ~/ 60, totalMinutes % 60));

  String streak(int count, String unit) => n(unit == 'weeks' ? l10n.streakWeeks(count) : l10n.streakDays(count));
}

extension FmtX on WidgetRef {
  Fmt fmt(BuildContext context) => Fmt(
        AppLocalizations.of(context),
        Localizations.localeOf(context).languageCode,
        watch(digitStyleProvider),
      );
}
