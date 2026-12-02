import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../theme_x.dart';
import '../tokens/spacing.dart';
import 'motion.dart';

/// The core surface of the app. Light (default): a solid, rounded card with a soft shadow.
/// Dark: frosted, translucent glass.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(Space.lg),
    this.borderRadius = Radii.brLg,
    this.tinted = false,
    this.blur = 20,
    this.onTap,
    this.color,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final BorderRadius borderRadius;

  /// accent tint for highlighted / selected cards
  final bool tinted;
  final double blur;
  final VoidCallback? onTap;

  /// a custom fill, e.g. a section pastel
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fill = color ?? (tinted ? c.tealGlass : c.glass);

    final Widget card;
    if (c.isLight) {
      card = Material(
        color: fill,
        borderRadius: borderRadius,
        shadowColor: const Color(0x331F1B2E),
        elevation: 0,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: borderRadius,
              // a hairline only on plain white cards; colored cards stand on their own
              border: color == null && !tinted ? Border.all(color: c.glassBorder) : null,
            ),
            child: Padding(padding: padding, child: child),
          ),
        ),
      );
    } else {
      card = ClipRRect(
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
                    colors: [Color.alphaBlend(c.glassBorder.withValues(alpha: 0.08), fill), fill],
                  ),
                ),
                child: Padding(padding: padding, child: child),
              ),
            ),
          ),
        ),
      );
    }

    final shadowed = c.isLight
        ? DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: borderRadius,
              // soft and close to the card: reads as depth, never as a ledge
              boxShadow: const [BoxShadow(color: Color(0x0F1F1B2E), blurRadius: 14, offset: Offset(0, 2))],
            ),
            child: card,
          )
        : card;
    return onTap == null ? shadowed : Pressable(child: shadowed);
  }
}
