import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../theme_x.dart';
import 'motion.dart';

/// Streak tiers drive size, color and glow so long streaks *feel* bigger.
enum StreakTier {
  none(0, 0.85),
  spark(1, 1.0),
  flame(7, 1.12),
  blaze(30, 1.25),
  inferno(100, 1.4),
  legend(365, 1.55);

  const StreakTier(this.minDays, this.scale);
  final int minDays;
  final double scale;

  static StreakTier forDays(int days) =>
      StreakTier.values.lastWhere((t) => days >= t.minDays, orElse: () => StreakTier.none);
}

/// 🔥 + number. Pulses gently while the streak is alive; grey when broken.
class FireStreak extends StatelessWidget {
  const FireStreak({super.key, required this.days, this.size = 28, this.showCount = true, this.alive = true});

  final int days;
  final double size;
  final bool showCount;

  /// false when today's check-in is still pending — the flame dims to nudge you
  final bool alive;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final tier = StreakTier.forDays(days);
    final iconSize = size * tier.scale;

    final Gradient gradient = switch (tier) {
      StreakTier.none => LinearGradient(colors: [c.onBgMuted, c.onBgMuted]),
      // a cool "legendary" flame for very long streaks
      StreakTier.legend => const LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [Color(0xFF7B5CFF), Color(0xFF46BEBC)],
        ),
      _ => c.fireGradient,
    };

    Widget flame = ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (rect) => gradient.createShader(rect),
      child: Icon(Icons.local_fire_department_rounded, size: iconSize),
    );

    if (tier != StreakTier.none) {
      flame = DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: (tier == StreakTier.legend ? const Color(0xFF7B5CFF) : c.fireEnd)
                  .withValues(alpha: alive ? 0.35 : 0.1),
              blurRadius: iconSize * 0.6,
              spreadRadius: iconSize * 0.02,
            ),
          ],
        ),
        child: flame,
      );
      if (alive && !MediaQuery.of(context).disableAnimations) {
        flame = flame
            .animate(onPlay: (ctl) => ctl.repeat(reverse: true))
            .scaleXY(begin: 0.96, end: 1.04, duration: 1100.ms, curve: Curves.easeInOut);
      }
    }

    return Opacity(
      opacity: alive || tier == StreakTier.none ? 1 : 0.55,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          flame,
          if (showCount) ...[
            SizedBox(width: size * 0.15),
            CountUp(
              value: days,
              style: context.text.titleLarge?.copyWith(
                fontSize: size * 0.72,
                fontWeight: FontWeight.w800,
                color: tier == StreakTier.none ? c.onBgMuted : c.onBg,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
