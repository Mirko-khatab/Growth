import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../theme_x.dart';
import '../tokens/spacing.dart';
import 'glass_card.dart';
import 'gradient_button.dart';

/// Full-screen celebration: a hero (flame, trophy…), rising sparks, a title and a short line.
/// Used for streak milestones and completed goals.
Future<void> showCelebration(
  BuildContext context, {
  required String title,
  required String body,
  required Widget hero,
  Color? color,
}) {
  HapticFeedback.heavyImpact();
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'celebration',
    barrierColor: Colors.black.withValues(alpha: 0.55),
    transitionDuration: Motion.medium,
    pageBuilder: (_, __, ___) => _Celebration(title: title, body: body, hero: hero, color: color),
    transitionBuilder: (_, anim, __, child) => FadeTransition(opacity: anim, child: child),
  );
}

class _Celebration extends StatelessWidget {
  const _Celebration({required this.title, required this.body, required this.hero, this.color});

  final String title;
  final String body;
  final Widget hero;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final size = MediaQuery.sizeOf(context);
    final random = math.Random(title.hashCode);

    return Material(
      type: MaterialType.transparency,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // sparks drifting upward
          for (var i = 0; i < 18; i++)
            Positioned(
              left: size.width * random.nextDouble(),
              top: size.height * (0.45 + random.nextDouble() * 0.3),
              child: Icon(Icons.auto_awesome,
                      size: 10 + random.nextDouble() * 14, color: i.isEven ? c.fireStart : (color ?? c.primary))
                  .animate(delay: random.nextInt(600).ms)
                  .moveY(begin: 0, end: -220 - random.nextDouble() * 200, duration: 1600.ms, curve: Curves.easeOut)
                  .fadeOut(begin: 1, duration: 1600.ms),
            ),
          Padding(
            padding: const EdgeInsets.all(Space.xl),
            child: GlassCard(
              padding: const EdgeInsets.all(Space.xxl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  hero.animate().scaleXY(begin: 0.2, end: 1, duration: 700.ms, curve: Curves.elasticOut),
                  Space.gapLg,
                  Text(title, style: context.text.headlineMedium, textAlign: TextAlign.center)
                      .animate()
                      .fadeIn(delay: 250.ms)
                      .slideY(begin: 0.3, end: 0),
                  Space.gapSm,
                  Text(body, style: context.text.bodyLarge?.copyWith(color: c.onBgMuted), textAlign: TextAlign.center),
                  Space.gapXl,
                  GradientButton(label: context.l10n.celebrateCta, onPressed: () => Navigator.of(context).pop()),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Celebration for a completed goal.
Future<void> showGoalCelebration(BuildContext context, Color color) => showCelebration(
      context,
      title: context.l10n.goalCompletedTitle,
      body: context.l10n.goalCompletedBody,
      color: color,
      hero: Icon(Icons.emoji_events_rounded, size: 96, color: context.colors.fireStart),
    );
