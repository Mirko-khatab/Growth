import 'package:material_ui/material_ui.dart';

/// Brand color tokens: ink / navy backgrounds, teal accent, translucent navy glass.
/// Dark mode uses the brand palette as specified; light mode is derived from the same teal and navy.
///
/// Read them in widgets with `context.colors` (see theme_x.dart). Never hard-code colors in features.
@immutable
class GrowthColors extends ThemeExtension<GrowthColors> {
  const GrowthColors({
    required this.bgDeep,
    required this.bg,
    required this.glass,
    required this.glassBorder,
    required this.tealGlass,
    required this.primary,
    required this.primaryLight,
    required this.onPrimary,
    required this.primaryMuted,
    required this.onBg,
    required this.onBgMuted,
    required this.hint,
    required this.fireStart,
    required this.fireEnd,
    required this.success,
    required this.danger,
    required this.warning,
    required this.ambientBar,
    required this.chartIncome,
    required this.chartExpense,
  });

  final Color bgDeep;
  final Color bg;

  /// translucent card fill (used with a backdrop blur)
  final Color glass;
  final Color glassBorder;

  /// teal-tinted glass for selected / highlighted surfaces
  final Color tealGlass;

  final Color primary;

  /// highlights and the bright end of the primary gradient
  final Color primaryLight;
  final Color onPrimary;
  final Color primaryMuted;
  final Color onBg;
  final Color onBgMuted;

  /// placeholder text in inputs
  final Color hint;

  /// streak fire gradient — the only warm color in the palette
  final Color fireStart;
  final Color fireEnd;

  final Color success;
  final Color danger;
  final Color warning;

  /// the soft blurred light bars drifting in the background
  final Color ambientBar;

  /// Chart series for money in / out. Validated as a pair for color-vision deficiency
  /// on both theme surfaces (dataviz validator); always shown with a legend + labels.
  final Color chartIncome;
  final Color chartExpense;

  LinearGradient get fireGradient => LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: [fireEnd, fireStart],
      );

  LinearGradient get primaryGradient => LinearGradient(
        begin: AlignmentDirectional.topStart,
        end: AlignmentDirectional.bottomEnd,
        colors: [primaryLight, primary],
      );

  static const dark = GrowthColors(
    bgDeep: Color(0xFF0E1A22), // ink
    bg: Color(0xFF172530), // navy
    glass: Color(0xD91D3041), // navy-2, 85%
    glassBorder: Color(0x14FFFFFF), // white 8%
    tealGlass: Color(0x2446BEBC), // teal 14%
    primary: Color(0xFF46BEBC), // teal
    primaryLight: Color(0xFF7ED9D6), // light teal
    onPrimary: Color(0xFF172530), // navy
    primaryMuted: Color(0xFF3F8E8C), // dark teal
    onBg: Color(0xFFEAF3F4), // text
    onBgMuted: Color(0xFF93A7B1), // muted
    hint: Color(0xFF61757F), // placeholder
    fireStart: Color(0xFFFFB547),
    fireEnd: Color(0xFFFF6A3D),
    success: Color(0xFF5BD69A),
    danger: Color(0xFFFF6B6B),
    warning: Color(0xFFFFC857),
    ambientBar: Color(0x2946BEBC), // teal glow 16%
    chartIncome: Color(0xFF199E70),
    chartExpense: Color(0xFFD95926),
  );

  /// Bright & friendly (the default): warm cream page, solid white cards with soft shadows,
  /// a cheerful indigo-violet accent. White text on [primary] passes WCAG AA.
  static const light = GrowthColors(
    bgDeep: Color(0xFFFFF7EE), // warm cream page
    bg: Color(0xFFFFFFFF),
    glass: Color(0xFFFFFFFF), // cards are solid white in light mode
    glassBorder: Color(0xFFF0E6DB), // soft beige hairline
    tealGlass: Color(0xFFEEEDFF), // pastel violet for highlighted cards
    primary: Color(0xFF5B4CF0), // indigo-violet
    primaryLight: Color(0xFF8E7DFF),
    onPrimary: Color(0xFFFFFFFF),
    primaryMuted: Color(0xFFA9A0FF),
    onBg: Color(0xFF1F1B2E), // ink
    onBgMuted: Color(0xFF6B6480),
    hint: Color(0xFFA49DB5),
    fireStart: Color(0xFFFFB020),
    fireEnd: Color(0xFFFF5A36),
    success: Color(0xFF12A150),
    danger: Color(0xFFE5484D),
    warning: Color(0xFFE08A00),
    ambientBar: Color(0x33FFC8A8), // peach glow
    chartIncome: Color(0xFF15936A),
    chartExpense: Color(0xFFD4561F),
  );

  /// Light mode uses solid cards with a soft shadow instead of frosted glass.
  bool get isLight => bgDeep.computeLuminance() > 0.5;
  @override
  GrowthColors copyWith({
    Color? bgDeep,
    Color? bg,
    Color? glass,
    Color? glassBorder,
    Color? tealGlass,
    Color? primary,
    Color? primaryLight,
    Color? onPrimary,
    Color? primaryMuted,
    Color? onBg,
    Color? onBgMuted,
    Color? hint,
    Color? fireStart,
    Color? fireEnd,
    Color? success,
    Color? danger,
    Color? warning,
    Color? ambientBar,
    Color? chartIncome,
    Color? chartExpense,
  }) {
    return GrowthColors(
      bgDeep: bgDeep ?? this.bgDeep,
      bg: bg ?? this.bg,
      glass: glass ?? this.glass,
      glassBorder: glassBorder ?? this.glassBorder,
      tealGlass: tealGlass ?? this.tealGlass,
      primary: primary ?? this.primary,
      primaryLight: primaryLight ?? this.primaryLight,
      onPrimary: onPrimary ?? this.onPrimary,
      primaryMuted: primaryMuted ?? this.primaryMuted,
      onBg: onBg ?? this.onBg,
      onBgMuted: onBgMuted ?? this.onBgMuted,
      hint: hint ?? this.hint,
      fireStart: fireStart ?? this.fireStart,
      fireEnd: fireEnd ?? this.fireEnd,
      success: success ?? this.success,
      danger: danger ?? this.danger,
      warning: warning ?? this.warning,
      ambientBar: ambientBar ?? this.ambientBar,
      chartIncome: chartIncome ?? this.chartIncome,
      chartExpense: chartExpense ?? this.chartExpense,
    );
  }

  @override
  GrowthColors lerp(GrowthColors? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return GrowthColors(
      bgDeep: l(bgDeep, other.bgDeep),
      bg: l(bg, other.bg),
      glass: l(glass, other.glass),
      glassBorder: l(glassBorder, other.glassBorder),
      tealGlass: l(tealGlass, other.tealGlass),
      primary: l(primary, other.primary),
      primaryLight: l(primaryLight, other.primaryLight),
      onPrimary: l(onPrimary, other.onPrimary),
      primaryMuted: l(primaryMuted, other.primaryMuted),
      onBg: l(onBg, other.onBg),
      onBgMuted: l(onBgMuted, other.onBgMuted),
      hint: l(hint, other.hint),
      fireStart: l(fireStart, other.fireStart),
      fireEnd: l(fireEnd, other.fireEnd),
      success: l(success, other.success),
      danger: l(danger, other.danger),
      warning: l(warning, other.warning),
      ambientBar: l(ambientBar, other.ambientBar),
      chartIncome: l(chartIncome, other.chartIncome),
      chartExpense: l(chartExpense, other.chartExpense),
    );
  }
}
