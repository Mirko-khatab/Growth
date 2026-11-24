import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design_system/design_system.dart';
import '../../core/l10n/error_messages.dart';
import '../auth/presentation/auth_controller.dart';

/// Shown while the session is restored; offers a retry if that failed (e.g. offline at launch).
class SplashScreen extends ConsumerWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final error = auth.hasError && !auth.isLoading ? auth.error : null;

    return Scaffold(
      body: AmbientBackground(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const GrowthMark(size: 96, breathing: true)
                  .animate()
                  .fadeIn(duration: 400.ms)
                  .scaleXY(begin: 0.5, end: 1, duration: 800.ms, curve: Curves.elasticOut),
              Space.gapXl,
              Text(context.l10n.appName, style: context.text.headlineMedium)
                  .animate(delay: 250.ms)
                  .fadeIn(duration: 500.ms)
                  .slideY(begin: 0.3, end: 0, curve: Curves.easeOutCubic),
              if (error != null) ...[
                Space.gapLg,
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.xxl),
                  child: Text(
                    localizedError(context.l10n, error),
                    textAlign: TextAlign.center,
                    style: context.text.bodyMedium?.copyWith(color: context.colors.onBgMuted),
                  ),
                ),
                Space.gapLg,
                IconButton.filledTonal(
                  onPressed: () => ref.invalidate(authControllerProvider),
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
