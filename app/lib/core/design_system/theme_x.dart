import 'package:material_ui/material_ui.dart';

import '../../l10n/generated/app_localizations.dart';
import 'tokens/growth_colors.dart';
import 'tokens/pastels.dart';

/// Short accessors so widgets read `context.colors.primary`, `context.text.titleLarge`, `context.l10n.appName`.
extension ThemeX on BuildContext {
  GrowthColors get colors => Theme.of(this).extension<GrowthColors>()!;
  TextTheme get text => Theme.of(this).textTheme;
  AppLocalizations get l10n => AppLocalizations.of(this);
  bool get isRtl => Directionality.of(this) == TextDirection.rtl;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;

  /// Section colors (pink medicines, sky tasks, peach habits…) for the current theme.
  Pastels get pastels => isDark ? Pastels.dark : Pastels.light;
}
