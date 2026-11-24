import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../theme_x.dart';

/// The Growth logo: a sprout inside a glowing teal glass circle.
/// The launcher icon and splash are rendered from the same design (tool/icon/render_icon_test.dart).
class GrowthMark extends StatelessWidget {
  const GrowthMark({super.key, this.size = 56, this.breathing = false});

  final double size;

  /// slowly pulsing glow, for splash / sign-in
  final bool breathing;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    Widget mark(double glow) => Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color.lerp(c.bg, c.primary, 0.32)!, Color.lerp(c.bgDeep, c.primary, 0.14)!],
            ),
            border: Border.all(color: c.primary.withValues(alpha: 0.6), width: size * 0.022),
            boxShadow: [BoxShadow(color: c.primary.withValues(alpha: glow), blurRadius: size * 0.5)],
          ),
          child: ShaderMask(
            shaderCallback: (r) => LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [c.primaryLight, c.primary],
            ).createShader(r),
            child: Icon(Icons.spa_rounded, color: Colors.white, size: size * 0.62),
          ),
        );

    if (!breathing || MediaQuery.disableAnimationsOf(context)) return mark(0.35);
    return Animate(onPlay: (ctrl) => ctrl.repeat(reverse: true))
        .custom(duration: 2200.ms, curve: Curves.easeInOut, builder: (_, v, __) => mark(0.2 + 0.3 * v))
        .scaleXY(begin: 0.98, end: 1.02, duration: 2200.ms, curve: Curves.easeInOut);
  }
}
