import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/error_messages.dart';
import '../data/social_sign_in.dart';
import 'auth_controller.dart';

/// "Continue with Google / Apple" under the email form. Hidden until a provider is set up.
class SocialButtons extends ConsumerStatefulWidget {
  const SocialButtons({super.key});

  @override
  ConsumerState<SocialButtons> createState() => _SocialButtonsState();
}

class _SocialButtonsState extends ConsumerState<SocialButtons> {
  SocialProvider? _busy;

  Future<void> _signIn(SocialProvider provider) async {
    setState(() => _busy = provider);
    try {
      final credential = await (provider == SocialProvider.google ? SocialSignIn.google() : SocialSignIn.apple());
      if (credential == null || !mounted) return;
      await ref
          .read(authControllerProvider.notifier)
          .socialLogin(credential, locale: Localizations.localeOf(context).languageCode);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(localizedError(context.l10n, e))));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final providers = ref.watch(socialProvidersProvider).valueOrNull ?? const [];
    if (providers.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    final c = context.colors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Space.gapLg,
        Row(
          children: [
            Expanded(child: Divider(color: c.glassBorder)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.md),
              child: Text(l10n.authOr, style: context.text.bodySmall),
            ),
            Expanded(child: Divider(color: c.glassBorder)),
          ],
        ),
        Space.gapLg,
        for (final p in providers) ...[
          _ProviderButton(
            label: p == SocialProvider.google ? l10n.authContinueGoogle : l10n.authContinueApple,
            icon: p == SocialProvider.google
                ? const Text('G', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Color(0xFF4285F4)))
                : const Icon(Icons.apple, color: Colors.white),
            // Apple's guidelines ask for a black button; Google's for a white one
            background: p == SocialProvider.google ? Colors.white : Colors.black,
            foreground: p == SocialProvider.google ? const Color(0xFF172530) : Colors.white,
            loading: _busy == p,
            onPressed: _busy == null ? () => _signIn(p) : null,
          ),
          Space.gapSm,
        ],
      ],
    );
  }
}

class _ProviderButton extends StatelessWidget {
  const _ProviderButton({
    required this.label,
    required this.icon,
    required this.background,
    required this.foreground,
    required this.loading,
    required this.onPressed,
  });

  final String label;
  final Widget icon;
  final Color background;
  final Color foreground;
  final bool loading;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: background,
          foregroundColor: foreground,
          disabledBackgroundColor: background.withValues(alpha: 0.6),
          minimumSize: const Size.fromHeight(52),
          shape: const StadiumBorder(),
        ),
        child: loading
            ? SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2, color: foreground))
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  icon,
                  Space.gapMd,
                  Text(label, style: context.text.labelLarge?.copyWith(color: foreground)),
                ],
              ),
      ),
    );
  }
}
