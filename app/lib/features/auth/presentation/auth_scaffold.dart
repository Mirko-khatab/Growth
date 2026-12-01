import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/design_system/design_system.dart';

/// Shared frame for login / register: ambient background, wordmark, glass form card.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      // opened from inside the app (guests choosing to sign in), so there's a way back
      appBar: Navigator.of(context).canPop()
          ? AppBar(backgroundColor: Colors.transparent, elevation: 0, scrolledUnderElevation: 0)
          : null,
      extendBodyBehindAppBar: true,
      body: AmbientBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(Space.page),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  children: [
                    const GrowthMark(size: 72, breathing: true)
                        .animate()
                        .scaleXY(begin: 0.6, end: 1, duration: 700.ms, curve: Curves.easeOutBack),
                    Space.gapLg,
                    Text(context.l10n.appName, style: context.text.displaySmall),
                    Text(context.l10n.tagline, style: context.text.bodyMedium?.copyWith(color: c.onBgMuted)),
                    Space.gapXxl,
                    GlassCard(
                      padding: const EdgeInsets.all(Space.xl),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(title, style: context.text.headlineSmall),
                          Space.gapXl,
                          child,
                        ],
                      ),
                    ),
                  ],
                ).animate().fadeIn(duration: 500.ms).slideY(begin: 0.04, end: 0, curve: Curves.easeOutCubic),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
