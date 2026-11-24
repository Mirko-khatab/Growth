import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design_system/design_system.dart';
import '../../../core/entitlements/entitlement_gate.dart';
import '../../../core/entitlements/entitlements.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/formatters.dart';
import '../domain/gym_models.dart';
import 'gym_labels.dart';
import 'gym_providers.dart';

/// Everything you've ever done on one exercise: records, strength trend (Pro), every session.
class ExerciseHistoryScreen extends ConsumerWidget {
  const ExerciseHistoryScreen({super.key, required this.exerciseId});

  final String exerciseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final history = ref.watch(exerciseHistoryProvider(exerciseId));

    return Scaffold(
      appBar: AppBar(title: Text(history.valueOrNull?.exercise.name ?? '')),
      body: AmbientBackground(
        child: history.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) => const SizedBox.shrink(),
          data: (h) => ListView(
            padding: const EdgeInsets.fromLTRB(Space.page, Space.md, Space.page, Space.xxxl),
            children: [
              _Records(history: h),
              if (h.suggestion != null) ...[Space.gapMd, _Next(suggestion: h.suggestion!)],
              Space.gapXl,
              if (h.exercise.metric == Metric.weight_reps && h.sessions.length >= 2) ...[
                SectionHeader(title: l10n.gymStrengthChart),
                EntitlementGate(feature: Feature.gymProgression, child: _StrengthChart(history: h)),
                Space.gapXl,
              ],
              SectionHeader(title: l10n.gymHistory),
              if (h.sessions.isEmpty) GlassCard(child: Text(l10n.gymNoHistory, style: context.text.bodyMedium)),
              for (final s in h.sessions) _SessionRow(date: s.date, sets: s.sets, volumeKg: s.volumeKg),
            ],
          ),
        ),
      ),
    );
  }
}

class _Records extends ConsumerWidget {
  const _Records({required this.history});

  final ExerciseHistory history;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    Widget tile(String label, double? value, IconData icon) => Expanded(
          child: GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: c.fireStart, size: 20),
                Space.gapSm,
                Text(value == null ? '–' : '${fmt.kg(value)} ${l10n.gymKg}', style: context.text.headlineSmall),
                Text(label, style: context.text.labelSmall),
              ],
            ),
          ),
        );
    if (history.exercise.metric != Metric.weight_reps) return const SizedBox.shrink();
    return Row(
      children: [
        tile(l10n.gymBestE1rm, history.bestE1rmKg, Icons.emoji_events_rounded),
        Space.gapMd,
        tile(l10n.gymHeaviest, history.heaviestKg, Icons.fitness_center_rounded),
      ],
    );
  }
}

class _Next extends ConsumerWidget {
  const _Next({required this.suggestion});

  final Suggestion suggestion;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    return GlassCard(
      tinted: true,
      child: Row(
        children: [
          Icon(suggestionIcon(suggestion.kind), color: c.primary),
          Space.gapMd,
          Expanded(child: Text(ref.fmt(context).suggestion(suggestion), style: context.text.titleSmall)),
        ],
      ),
    );
  }
}

class _StrengthChart extends ConsumerWidget {
  const _StrengthChart({required this.history});

  final ExerciseHistory history;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    // sessions arrive newest first; charts read left → right in time
    final points = [
      for (final s in history.sessions.reversed)
        if (s.bestE1rmKg != null) TrendPoint(label: fmt.n(l10n.dayMonth(Dates.parseYmd(s.date))), value: s.bestE1rmKg!),
    ];
    return GlassCard(
      child: TrendLineChart(
        points: points,
        color: context.colors.primary,
        formatValue: (v) => '${fmt.kg(v)} ${l10n.gymKg}',
      ),
    );
  }
}

class _SessionRow extends ConsumerWidget {
  const _SessionRow({required this.date, required this.sets, required this.volumeKg});

  final String date;
  final List<LoggedSet> sets;
  final double volumeKg;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final day = Dates.parseYmd(date);
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.sm),
      child: GlassCard(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 64,
              child: Text(fmt.n(l10n.dayMonth(day)), style: context.text.labelLarge),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(fmt.setsLine(sets), style: context.text.titleSmall, textDirection: TextDirection.ltr),
                  if (volumeKg > 0)
                    Text('${l10n.gymVolume}: ${fmt.kg(volumeKg)} ${l10n.gymKg}', style: context.text.bodySmall),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
