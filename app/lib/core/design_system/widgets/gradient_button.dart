import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../theme_x.dart';
import '../tokens/spacing.dart';

/// Primary call-to-action: teal gradient pill with built-in loading state and haptics.
class GradientButton extends StatelessWidget {
  const GradientButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.expand = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final enabled = onPressed != null && !loading;

    final content = AnimatedSwitcher(
      duration: Motion.fast,
      child: loading
          ? SizedBox.square(
              key: const ValueKey('loading'),
              dimension: 22,
              child: CircularProgressIndicator(strokeWidth: 2.4, color: c.onPrimary),
            )
          : Row(
              key: const ValueKey('label'),
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[Icon(icon, color: c.onPrimary, size: 20), Space.gapSm],
                // long translations shrink to fit instead of overflowing the pill
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(label, maxLines: 1, style: context.text.labelLarge?.copyWith(color: c.onPrimary)),
                  ),
                ),
              ],
            ),
    );

    return AnimatedOpacity(
      duration: Motion.fast,
      opacity: enabled || loading ? 1 : 0.5,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: c.primaryGradient,
          borderRadius: Radii.brPill,
          boxShadow: [BoxShadow(color: c.primary.withValues(alpha: 0.25), blurRadius: 14, offset: const Offset(0, 3))],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: Radii.brPill,
            onTap: enabled
                ? () {
                    HapticFeedback.lightImpact();
                    onPressed!();
                  }
                : null,
            child: SizedBox(
              height: 54,
              width: expand ? double.infinity : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.xl),
                child: Center(child: content),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
