import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../design_system/design_system.dart';
import 'entitlements.dart';

/// Shows [child] when the feature is unlocked, otherwise [locked] (default: a Pro teaser).
///
///   EntitlementGate(feature: Feature.reportsAdvanced, child: RelapseReasonsChart())
class EntitlementGate extends ConsumerWidget {
  const EntitlementGate({super.key, required this.feature, required this.child, this.locked});

  final Feature feature;
  final Widget child;
  final Widget? locked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ent = ref.watch(entitlementsProvider).valueOrNull ?? Entitlements.guest;
    return ent.can(feature) ? child : (locked ?? const ProTeaser());
  }
}

class ProTeaser extends StatelessWidget {
  const ProTeaser({super.key, this.onUpgrade});

  /// defaults to opening the paywall
  final VoidCallback? onUpgrade;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final upgrade = onUpgrade ?? () => context.push(Routes.paywall);
    return GlassCard(
      tinted: true,
      onTap: upgrade,
      child: Row(
        children: [
          const ProBadge(),
          Space.gapMd,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.paywallTitle, style: context.text.titleMedium),
                Text(l10n.paywallBody, style: context.text.bodySmall),
              ],
            ),
          ),
          IconButton(onPressed: upgrade, icon: Icon(Icons.arrow_forward_rounded, color: c.primary)),
        ],
      ),
    );
  }
}

class ProBadge extends StatelessWidget {
  const ProBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: Space.xxs),
      decoration: BoxDecoration(gradient: c.fireGradient, borderRadius: Radii.brPill),
      child: Text(
        context.l10n.proBadge,
        style: context.text.labelSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w800),
      ),
    );
  }
}
