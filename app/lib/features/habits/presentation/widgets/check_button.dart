import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../../core/design_system/design_system.dart';

/// Big round check-in button. Fills with the habit color and bursts when tapped.
class CheckButton extends StatelessWidget {
  const CheckButton({super.key, required this.done, required this.color, required this.onTap, this.size = 48});

  final bool done;
  final Color color;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget button = AnimatedContainer(
      duration: Motion.medium,
      curve: Curves.easeOutBack,
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: done ? color : Colors.transparent,
        border: Border.all(color: done ? color : c.glassBorder, width: 2),
        boxShadow: done ? [BoxShadow(color: color.withValues(alpha: 0.45), blurRadius: 16)] : null,
      ),
      child: AnimatedSwitcher(
        duration: Motion.fast,
        transitionBuilder: (child, anim) => ScaleTransition(scale: anim, child: child),
        child: done
            ? Icon(Icons.check_rounded, key: const ValueKey(true), color: c.onPrimary, size: size * 0.55)
            : Icon(Icons.add_rounded, key: const ValueKey(false), color: c.onBgMuted, size: size * 0.5),
      ),
    );

    if (done) {
      button = button
          .animate(key: const ValueKey('burst'))
          .scaleXY(begin: 0.8, end: 1, duration: 450.ms, curve: Curves.elasticOut);
    }

    return Semantics(
      button: true,
      checked: done,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.mediumImpact();
          onTap();
        },
        child: button,
      ),
    );
  }
}
