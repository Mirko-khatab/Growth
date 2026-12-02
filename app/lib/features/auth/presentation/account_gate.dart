import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/routes.dart';
import '../../../core/design_system/design_system.dart';
import 'auth_controller.dart';

/// Shows [child] to signed-in users; guests get a friendly invitation to create a free account instead.
/// Used for the parts of the app that live on the server (money, gym, goals, reports).
class AccountGate extends ConsumerWidget {
  const AccountGate({super.key, required this.child, this.title, this.message, this.fullScreen = false});

  final Widget child;

  /// heading of the invitation (defaults to "Create a free account")
  final String? title;

  /// why an account is needed here (defaults to the general explanation)
  final String? message;

  /// a pushed page (with its own app bar) rather than a tab
  final bool fullScreen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final signedIn = ref.watch(authControllerProvider.select((a) => a.valueOrNull != null));
    if (signedIn) return child;
    final invite = AccountInvite(title: title, message: message);
    return fullScreen ? Scaffold(appBar: AppBar(), body: AmbientBackground(child: invite)) : AmbientBackground(child: invite);
  }
}

/// A compact invitation for inside a scrolling page (e.g. the relapse report on a habit).
class InlineAccountPrompt extends StatelessWidget {
  const InlineAccountPrompt({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => GlassCard(
        tinted: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(message, style: context.text.bodyMedium),
            Space.gapMd,
            GradientButton(label: context.l10n.accountCreateFree, onPressed: () => context.push(Routes.register)),
          ],
        ),
      );
}

/// The invitation card itself, also usable inline (e.g. inside a sheet).
class AccountInvite extends StatelessWidget {
  const AccountInvite({super.key, this.title, this.message});

  final String? title;
  final String? message;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(Space.page),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: GlassCard(
              padding: const EdgeInsets.all(Space.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const GrowthMark(size: 56),
                  Space.gapLg,
                  Text(title ?? l10n.accountCreateFree, style: context.text.headlineSmall, textAlign: TextAlign.center),
                  Space.gapSm,
                  Text(
                    message ?? l10n.accountRequiredBody,
                    style: context.text.bodyMedium?.copyWith(color: c.onBgMuted),
                    textAlign: TextAlign.center,
                  ),
                  Space.gapXl,
                  SizedBox(
                    width: double.infinity,
                    child: GradientButton(label: l10n.accountCreateFree, onPressed: () => context.push(Routes.register)),
                  ),
                  Space.gapSm,
                  TextButton(onPressed: () => context.push(Routes.login), child: Text(l10n.accountHaveOne)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
