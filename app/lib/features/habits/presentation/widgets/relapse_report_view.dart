import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/design_system/icon_sets.dart';
import '../../../../core/entitlements/entitlement_gate.dart';
import '../../../../core/utils/dates.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/relapse.dart';
import '../habits_providers.dart';

/// "Why do I slip?" — top reasons (free) + time-of-day heatmap, peak & triggers (Pro).
class RelapseReportView extends ConsumerWidget {
  const RelapseReportView({super.key, this.habitId});

  final String? habitId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final report = ref.watch(relapseReportProvider(habitId));

    return report.when(
      loading: () => const SizedBox(height: 120, child: Center(child: CircularProgressIndicator())),
      error: (_, __) => const SizedBox.shrink(),
      data: (r) {
        if (r.total == 0) {
          return GlassCard(
            child: Row(
              children: [
                Icon(Icons.verified_rounded, color: context.colors.success),
                Space.gapMd,
                Expanded(child: Text(l10n.reportEmpty, style: context.text.bodyMedium)),
              ],
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GlassCard(child: _TopReasons(report: r)),
            Space.gapMd,
            if (r.advancedLocked)
              const ProTeaser()
            else ...[
              if (r.heatmap != null) GlassCard(child: _TimeHeatmap(report: r)),
              if (r.topTriggers.isNotEmpty || r.averageMood != null) ...[
                Space.gapMd,
                GlassCard(child: _TriggersAndMood(report: r)),
              ],
            ],
          ],
        );
      },
    );
  }
}

class _TopReasons extends ConsumerWidget {
  const _TopReasons({required this.report});

  final RelapseReport report;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fmt = ref.fmt(context);
    final top = report.topReasons.take(5).toList();
    final max = top.first.count;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(context.l10n.reportTopReasons, style: context.text.titleSmall),
        Space.gapMd,
        RankedBars(
          highlightFirst: true,
          rows: [
            for (final r in top)
              RankedBar(
                label: r.label ?? context.l10n.reasonUnspecified,
                value: fmt.percent(r.share),
                ratio: r.count / max,
                icon: ReasonIcons.of(r.icon),
              ),
          ],
        ),
      ],
    );
  }
}

/// 7 weekdays × 8 three-hour blocks — readable on a phone, still shows "Friday late night".
class _TimeHeatmap extends ConsumerWidget {
  const _TimeHeatmap({required this.report});

  final RelapseReport report;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final grid = report.heatmap!;
    final blocks = [
      for (final row in grid) [for (var b = 0; b < 8; b++) row[b * 3] + row[b * 3 + 1] + row[b * 3 + 2]],
    ];
    final peak = blocks.expand((r) => r).fold<int>(0, (a, b) => a > b ? a : b);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.reportWhen, style: context.text.titleSmall),
        if (report.peakWeekday != null) ...[
          Space.gapXs,
          Text(
            fmt.n(l10n.reportPeak(l10n.weekdayName(report.peakWeekday!), Dates.hhmm(report.peakHour!, 0))),
            style: context.text.bodySmall?.copyWith(color: c.fireStart),
          ),
        ],
        Space.gapMd,
        for (var wd = 0; wd < 7; wd++)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              children: [
                SizedBox(
                  width: 56,
                  child:
                      Text(l10n.weekdayName(wd + 1), style: context.text.labelSmall, overflow: TextOverflow.ellipsis),
                ),
                for (var b = 0; b < 8; b++)
                  Expanded(
                    child: Container(
                      height: 18,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        color: blocks[wd][b] == 0
                            ? c.glassBorder.withValues(alpha: 0.5)
                            : Color.lerp(c.fireStart.withValues(alpha: 0.35), c.fireEnd, blocks[wd][b] / peak),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        Space.gapXs,
        Row(
          children: [
            const SizedBox(width: 56),
            for (final h in ['00', '06', '12', '18'])
              Expanded(flex: 2, child: Text(fmt.n(h), style: context.text.labelSmall)),
          ],
        ),
      ],
    );
  }
}

class _TriggersAndMood extends ConsumerWidget {
  const _TriggersAndMood({required this.report});

  final RelapseReport report;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final fmt = ref.fmt(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (report.topTriggers.isNotEmpty) ...[
          Text(context.l10n.reportTriggers, style: context.text.titleSmall),
          Space.gapSm,
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: [
              for (final (text, count) in report.topTriggers)
                Chip(
                  label: Text('$text  ${fmt.n('×$count')}'),
                  backgroundColor: c.tealGlass,
                  side: BorderSide.none,
                  shape: const StadiumBorder(),
                ),
            ],
          ),
        ],
        if (report.averageMood != null) ...[
          Space.gapMd,
          Row(
            children: [
              Expanded(child: Text(context.l10n.reportAvgMood, style: context.text.titleSmall)),
              Text(
                moodEmojis[(report.averageMood!.round() - 1).clamp(0, 4)],
                style: const TextStyle(fontSize: 24),
              ),
              Space.gapSm,
              Text(fmt.n(report.averageMood!.toStringAsFixed(1)), style: context.text.titleMedium),
            ],
          ),
        ],
      ],
    );
  }
}
