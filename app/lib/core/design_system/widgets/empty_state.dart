import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../theme_x.dart';
import '../tokens/spacing.dart';
import 'glass_card.dart';

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, required this.body, this.action});

  final IconData icon;
  final String title;
  final String body;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Space.page),
        child: GlassCard(
          padding: const EdgeInsets.all(Space.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(Space.lg),
                decoration: BoxDecoration(color: c.tealGlass, shape: BoxShape.circle),
                child: Icon(icon, size: 36, color: c.primary),
              ),
              Space.gapLg,
              Text(title, style: context.text.headlineSmall, textAlign: TextAlign.center),
              Space.gapSm,
              Text(body, style: context.text.bodyMedium?.copyWith(color: c.onBgMuted), textAlign: TextAlign.center),
              if (action != null) ...[Space.gapXl, action!],
            ],
          ),
        ),
      ).animate().fadeIn(duration: 400.ms).slideY(begin: 0.06, end: 0, curve: Curves.easeOutCubic),
    );
  }
}
