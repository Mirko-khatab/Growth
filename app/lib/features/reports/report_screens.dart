import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design_system/design_system.dart';
import '../../core/design_system/icon_sets.dart';
import '../../core/l10n/error_messages.dart';
import '../../core/network/api_client.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/local_dates.dart';
import '../medications/presentation/medications_providers.dart';
import '../tasks/domain/task.dart';
import '../tasks/presentation/task_labels.dart';

/// Reports are prepared by the server from what has synced, so they need internet and an account
/// (the router wraps these screens in an AccountGate). Free users will unlock them with an ad (Phase 3).

/// "Last N days" ending today, as (from, to).
(String, String) _range(int days) {
  final today = LocalDates.of(DateTime.now());
  return (LocalDates.addDays(today, -(days - 1)), today);
}

class _PeriodToggle extends StatelessWidget {
  const _PeriodToggle({required this.days, required this.onChanged});

  final int days;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => SegmentedButton<int>(
        showSelectedIcon: false,
        segments: [
          ButtonSegment(value: 7, label: Text(context.l10n.reportLast7)),
          ButtonSegment(value: 30, label: Text(context.l10n.reportLast30)),
        ],
        selected: {days},
        onSelectionChanged: (s) => onChanged(s.first),
      );
}

/// Big ring with a percentage and a caption underneath.
class _HeadlineRing extends ConsumerWidget {
  const _HeadlineRing({required this.ratio, required this.caption});

  final double? ratio;
  final String caption;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fmt = ref.fmt(context);
    return Column(
      children: [
        ProgressRing(
          progress: ratio ?? 0,
          size: 140,
          stroke: 12,
          child: Text(ratio == null ? '–' : fmt.n('${(ratio! * 100).round()}%'), style: context.text.headlineMedium),
        ),
        Space.gapSm,
        Text(caption, style: context.text.bodyMedium?.copyWith(color: context.colors.onBgMuted)),
      ],
    );
  }
}

class _Stat extends ConsumerWidget {
  const _Stat({required this.value, required this.label, this.color});

  final int value;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Expanded(
        child: GlassCard(
          child: Column(
            children: [
              Text(ref.fmt(context).n('$value'), style: context.text.headlineSmall?.copyWith(color: color)),
              Text(label, style: context.text.labelMedium, textAlign: TextAlign.center),
            ],
          ),
        ),
      );
}

/// A row of small bars, one per day (done / due).
class _DayBars extends StatelessWidget {
  const _DayBars({required this.days});

  final List<({String date, int total, int done})> days;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SizedBox(
      height: 72,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final d in days)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 1.5),
                child: Tooltip(
                  message: '${d.date}: ${d.done}/${d.total}',
                  child: Container(
                    height: d.total == 0 ? 4 : 8 + 64 * d.done / d.total,
                    decoration: BoxDecoration(
                      color: d.total == 0 ? c.glassBorder : (d.done == d.total ? c.primary : c.primary.withValues(alpha: 0.45)),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

Widget _asyncBody<T>(BuildContext context, AsyncValue<T> value, Widget Function(T) data) => value.when(
      loading: () => const Padding(padding: EdgeInsets.all(Space.xxl), child: Center(child: CircularProgressIndicator())),
      error: (e, _) => Padding(
        padding: const EdgeInsets.all(Space.xl),
        child: Text(localizedError(context.l10n, e), textAlign: TextAlign.center),
      ),
      data: data,
    );

// ─────────── planner ───────────

typedef PlannerSummary = ({
  List<({String date, int total, int done})> days,
  int totalDue,
  int totalDone,
  double? completionRate,
  int perfectDays,
  List<({String category, int due, int done})> byCategory,
});

final plannerReportProvider = FutureProvider.autoDispose.family<PlannerSummary, int>((ref, days) async {
  final (from, to) = _range(days);
  final json = await ref.read(apiClientProvider).get<Map<String, dynamic>>('/tasks/summary', query: {'from': from, 'to': to});
  return (
    days: [
      for (final d in json['days'] as List<dynamic>)
        (date: d['date'] as String, total: d['due'] as int, done: d['done'] as int),
    ],
    totalDue: json['totalDue'] as int,
    totalDone: json['totalDone'] as int,
    completionRate: (json['completionRate'] as num?)?.toDouble(),
    perfectDays: json['perfectDays'] as int,
    byCategory: [
      for (final c in json['byCategory'] as List<dynamic>)
        (category: c['category'] as String, due: c['due'] as int, done: c['done'] as int),
    ],
  );
});

class PlannerReportScreen extends ConsumerStatefulWidget {
  const PlannerReportScreen({super.key});

  @override
  ConsumerState<PlannerReportScreen> createState() => _PlannerReportScreenState();
}

class _PlannerReportScreenState extends ConsumerState<PlannerReportScreen> {
  int _days = 7;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final report = ref.watch(plannerReportProvider(_days));
    return Scaffold(
      appBar: AppBar(title: Text(l10n.plannerReport)),
      body: AmbientBackground(
        child: ListView(
          padding: const EdgeInsets.all(Space.page),
          children: [
            _PeriodToggle(days: _days, onChanged: (d) => setState(() => _days = d)),
            Space.gapXl,
            _asyncBody(context, report, (r) {
              if (r.totalDue == 0) return EmptyState(icon: Icons.insights_rounded, title: l10n.plannerReport, body: l10n.reportNoData);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _HeadlineRing(ratio: r.completionRate, caption: fmt.n(l10n.summaryRate(r.totalDone, r.totalDue))),
                  Space.gapXl,
                  Row(children: [
                    _Stat(value: r.totalDone, label: l10n.reportCompleted),
                    Space.gapMd,
                    _Stat(value: r.perfectDays, label: l10n.reportPerfectDays),
                  ]),
                  Space.gapXl,
                  SectionHeader(title: l10n.reportPerDay),
                  GlassCard(child: _DayBars(days: r.days)),
                  Space.gapXl,
                  SectionHeader(title: l10n.reportByCategory),
                  GlassCard(
                    child: RankedBars(rows: [
                      for (final c in r.byCategory)
                        RankedBar(
                          label: l10n.category(TaskCategory.values.asNameMap()[c.category] ?? TaskCategory.other),
                          value: fmt.n('${c.done}/${c.due}'),
                          ratio: c.due == 0 ? 0 : c.done / c.due,
                          icon: CategoryStyle.icon(c.category),
                        ),
                    ]),
                  ),
                ],
              );
            }),
          ],
        ),
      ),
    );
  }
}

// ─────────── medications ───────────

class MedicationReportScreen extends ConsumerStatefulWidget {
  const MedicationReportScreen({super.key});

  @override
  ConsumerState<MedicationReportScreen> createState() => _MedicationReportScreenState();
}

class _MedicationReportScreenState extends ConsumerState<MedicationReportScreen> {
  int _days = 7;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final fmt = ref.fmt(context);
    final report = ref.watch(medicationReportProvider(_range(_days)));
    return Scaffold(
      appBar: AppBar(title: Text(l10n.medReport)),
      body: AmbientBackground(
        child: ListView(
          padding: const EdgeInsets.all(Space.page),
          children: [
            _PeriodToggle(days: _days, onChanged: (d) => setState(() => _days = d)),
            Space.gapXl,
            _asyncBody(context, report, (r) {
              if (r.scheduled == 0) return EmptyState(icon: Icons.medication_rounded, title: l10n.medReport, body: l10n.reportNoData);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _HeadlineRing(ratio: r.adherence, caption: l10n.medReportTaken),
                  Space.gapXl,
                  Row(children: [
                    _Stat(value: r.taken, label: l10n.doseTaken),
                    Space.gapMd,
                    _Stat(value: r.missed, label: l10n.medReportMissed, color: r.missed > 0 ? c.danger : null),
                    Space.gapMd,
                    _Stat(value: r.skipped, label: l10n.doseSkipped),
                  ]),
                  if (r.mostMissedTime != null) ...[
                    Space.gapMd,
                    GlassCard(
                      tinted: true,
                      child: Row(children: [
                        Icon(Icons.schedule_rounded, color: c.primary),
                        Space.gapMd,
                        Expanded(child: Text(fmt.n(l10n.medReportMostMissed(r.mostMissedTime!)))),
                      ]),
                    ),
                  ],
                  Space.gapXl,
                  SectionHeader(title: l10n.reportPerDay),
                  GlassCard(
                    child: _DayBars(days: [for (final d in r.days) (date: d.date, total: d.scheduled, done: d.taken)]),
                  ),
                  Space.gapXl,
                  SectionHeader(title: l10n.medsTitle),
                  GlassCard(
                    child: RankedBars(rows: [
                      for (final m in r.medications)
                        RankedBar(
                          label: m.dose == null ? m.name : '${m.name} · ${m.dose}',
                          value: fmt.n('${m.taken}/${m.scheduled}'),
                          ratio: m.adherence ?? 0,
                        ),
                    ]),
                  ),
                  Space.gapMd,
                  Text(
                    fmt.n('${l10n.dayMonth(Dates.parseYmd(r.days.first.date))} – ${l10n.dayMonth(Dates.parseYmd(r.days.last.date))}'),
                    style: context.text.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                ],
              );
            }),
          ],
        ),
      ),
    );
  }
}
