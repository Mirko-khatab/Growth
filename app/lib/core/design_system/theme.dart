import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoPageTransitionsBuilder;
import 'package:material_ui/material_ui.dart';

import '../../app/brand.dart';
import 'tokens/growth_colors.dart';
import 'tokens/spacing.dart';
import 'tokens/typography.dart';

abstract final class GrowthTheme {
  static ThemeData get dark => _build(GrowthColors.dark, Brightness.dark);
  static ThemeData get light => _build(GrowthColors.light, Brightness.light);

  static ThemeData _build(GrowthColors c, Brightness brightness) {
    final scheme = ColorScheme.fromSeed(
      seedColor: c.primary,
      brightness: brightness,
    ).copyWith(
      primary: c.primary,
      onPrimary: c.onPrimary,
      secondary: c.primaryMuted,
      surface: c.bg,
      onSurface: c.onBg,
      error: c.danger,
    );
    final text = buildTextTheme(c.onBg, c.onBgMuted);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      fontFamily: Brand.fontFamily,
      textTheme: text,
      scaffoldBackgroundColor: c.bgDeep,
      extensions: [c],
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: text.headlineSmall,
        foregroundColor: c.onBg,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.glass,
        contentPadding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.lg),
        hintStyle: text.bodyMedium?.copyWith(color: c.hint),
        labelStyle: text.bodyMedium?.copyWith(color: c.onBgMuted),
        border: OutlineInputBorder(borderRadius: Radii.brMd, borderSide: BorderSide(color: c.glassBorder)),
        enabledBorder: OutlineInputBorder(borderRadius: Radii.brMd, borderSide: BorderSide(color: c.glassBorder)),
        focusedBorder:
            OutlineInputBorder(borderRadius: Radii.brMd, borderSide: BorderSide(color: c.primary, width: 1.5)),
        errorBorder: OutlineInputBorder(borderRadius: Radii.brMd, borderSide: BorderSide(color: c.danger)),
        focusedErrorBorder:
            OutlineInputBorder(borderRadius: Radii.brMd, borderSide: BorderSide(color: c.danger, width: 1.5)),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: c.primary, textStyle: text.labelLarge),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: c.bg,
        contentTextStyle: text.bodyMedium,
        shape: const RoundedRectangleBorder(borderRadius: Radii.brMd),
      ),
      dividerTheme: DividerThemeData(color: c.glassBorder, thickness: 1, space: 1),
      bottomSheetTheme: const BottomSheetThemeData(backgroundColor: Colors.transparent),
      // smooth fade-and-slide on Android, native swipe-back on iOS
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(backgroundColor: c.bgDeep),
          TargetPlatform.iOS: const CupertinoPageTransitionsBuilder(),
        },
      ),
    );
  }
}
