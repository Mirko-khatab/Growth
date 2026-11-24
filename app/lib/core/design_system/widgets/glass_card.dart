import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../theme_x.dart';
import '../tokens/spacing.dart';
import 'motion.dart';

/// Frosted, translucent card — the core surface of the app.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(Space.lg),
    this.borderRadius = Radii.brLg,
    this.tinted = false,
    this.blur = 20,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final BorderRadius borderRadius;

  /// teal tint for highlighted / selected cards
  final bool tinted;
  final double blur;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fill = tinted ? c.tealGlass : c.glass;

    final card = ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: borderRadius,
            child: Ink(
              decoration: BoxDecoration(
                borderRadius: borderRadius,
                border: Border.all(color: c.glassBorder),
                // a faint top-start highlight sells the "glass" look
                gradient: LinearGradient(
                  begin: AlignmentDirectional.topStart,
                  end: AlignmentDirectional.bottomEnd,
                  colors: [
                    Color.alphaBlend(c.glassBorder.withValues(alpha: 0.08), fill),
                    fill,
                  ],
                ),
              ),
              child: Padding(padding: padding, child: child),
            ),
          ),
        ),
      ),
    );
    return onTap == null ? card : Pressable(child: card);
  }
}
