import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/ads/reward_gate.dart';
import '../core/design_system/theme.dart';
import '../core/l10n/kurdish_localizations.dart';
import '../core/l10n/locale_controller.dart';
import '../core/sync/sync_coordinator.dart';
import '../core/theme/theme_mode_controller.dart';
import '../l10n/generated/app_localizations.dart';
import 'brand.dart';
import 'router.dart';

class GrowthApp extends ConsumerWidget {
  const GrowthApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // background sync lives as long as the app
    ref
      ..watch(syncCoordinatorProvider)
      ..watch(adsBootstrapProvider);
    return MaterialApp.router(
      title: Brand.appName,
      debugShowCheckedModeBanner: false,
      routerConfig: ref.watch(routerProvider),
      theme: GrowthTheme.light,
      darkTheme: GrowthTheme.dark,
      themeMode: ref.watch(themeModeProvider),
      locale: ref.watch(localeControllerProvider),
      supportedLocales: AppLocales.supported,
      localeResolutionCallback: (device, _) => AppLocales.resolve(device),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...kurdishLocalizationDelegates,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
    );
  }
}
