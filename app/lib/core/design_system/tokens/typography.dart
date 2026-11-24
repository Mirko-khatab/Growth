import 'package:material_ui/material_ui.dart';

import '../../../app/brand.dart';

/// Arkan Peyda covers Latin, Arabic and Kurdish, so one family serves all three languages.
/// Arabic-script glyphs need a little more line height than Latin to avoid clipped diacritics.
TextTheme buildTextTheme(Color onBg, Color onBgMuted) {
  TextStyle s(double size, FontWeight weight, {Color? color, double height = 1.45, double spacing = 0}) => TextStyle(
        fontFamily: Brand.fontFamily,
        fontSize: size,
        fontWeight: weight,
        height: height,
        letterSpacing: spacing,
        color: color ?? onBg,
      );

  return TextTheme(
    displayLarge: s(48, FontWeight.w800, height: 1.2),
    displayMedium: s(38, FontWeight.w800, height: 1.2),
    displaySmall: s(30, FontWeight.w700, height: 1.25),
    headlineLarge: s(28, FontWeight.w700, height: 1.3),
    headlineMedium: s(24, FontWeight.w700, height: 1.3),
    headlineSmall: s(20, FontWeight.w700, height: 1.35),
    titleLarge: s(18, FontWeight.w600),
    titleMedium: s(16, FontWeight.w600),
    titleSmall: s(14, FontWeight.w600),
    bodyLarge: s(16, FontWeight.w400),
    bodyMedium: s(14, FontWeight.w400),
    bodySmall: s(12, FontWeight.w400, color: onBgMuted),
    labelLarge: s(15, FontWeight.w600, spacing: 0.2),
    labelMedium: s(13, FontWeight.w500, color: onBgMuted),
    labelSmall: s(11, FontWeight.w500, color: onBgMuted, spacing: 0.3),
  );
}
