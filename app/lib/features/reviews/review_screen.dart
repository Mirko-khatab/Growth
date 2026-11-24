import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design_system/design_system.dart';
import '../../core/l10n/error_messages.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/money.dart';
import 'insight_text.dart';
import 'review_models.dart';
import 'reviews_data.dart';

/// Weekly / monthly review across every module, compared with the same days of the previous period.
class ReviewScreen extends ConsumerStatefulWidget {
  const ReviewScreen({super.key});

  @override
  ConsumerState<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends ConsumerState<ReviewScreen> {
  ReviewPeriod _period = ReviewPeriod.week;

  /// 0 = the current week/month, -1 = the one before, …
  int _offset = 0;

  ({DateTime start, DateTime end}) _bounds(BuildContext context) {
    final today = Dates.dateOnly(DateTime.now());
    if (_period == ReviewPeriod.week) {
      final start = Dates.addDays(
          Dates.weekStart(today, firstWeekdayFor(Localizations.localeOf(context).languageCode)), 7 * _offset);
      return (start: start, end: Dates.addDays(start, 6));
    }
    final start = DateTime(today.year, today.month + _offset);
    return (start: start, end: Dates.lastOfMonth(start));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final today = Dates.dateOnly(DateTime.now());
    final b = _bounds(context);
    // a running period is reviewed "so far" — future days would only drag rates down
    final end = b.end.isAfter(today) ? today : b.end;
    final range = (period: _period, from: Dates.ymd(b.start), to: Dates.ymd(end));
    final review = ref.watch(reviewProvider(range));

    final title =
        _period == ReviewPeriod.month ? l10n.monthYear(b.start) : '${l10n.dayMonth(b.start)} – ${l10n.dayMonth(b.end)}';

    return Scaffold(
      appBar: AppBar(title: Text(l10n.reviewTitle)),
      body: AmbientBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Space.page, Space.sm, Space.page, Space.xxxl),
          children: [
            SegmentedButton<ReviewPeriod>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: ReviewPeriod.week, label: Text(l10n.reviewWeek)),
                ButtonSegment(value: ReviewPeriod.month, label: Text(l10n.reviewMonth)),
              ],
              selected: {_period},
              onSelectionChanged: (s) => setState(() {
                _period = s.first;
                _offset = 0;
              }),
            ),
            Row(
              children: [
                IconButton(
                  onPressed: () => setState(() => _offset--),
                  icon: Icon(context.isRtl ? Icons.chevron_right_rounded : Icons.chevron_left_rounded),
                ),
                Expanded(child: Text(fmt.n(title), textAlign: TextAlign.center, style: context.text.titleMedium)),
                IconButton(
                  onPressed: _offset < 0 ? () => setState(() => _offset++) : null,
                  icon: Icon(context.isRtl ? Icons.chevron_left_rounded : Icons.chevron_right_rounded),
                ),
              ],
            ),
            Space.gapMd,
            ...review.when<List<Widget>>(
              loading: () => [const SizedBox(height: 300, child: Center(child: CircularProgressIndicator()))],
              error: (e, _) => [EmptyState(icon: Icons.cloud_off_rounded, title: localizedError(l10n, e), body: '')],
              data: (r) => [
                _Insights(review: r),
                Space.gapLg,
                ..._sections(context, r, fmt),
              ].animate(interval: 40.ms).fadeIn(duration: 250.ms),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _sections(BuildContext context, Review r, Fmt fmt) {
    final l10n = context.l10n;
    final cur = r.current;
    final prev = r.previous;
    String? pctOf(double? v) => v == null ? null : fmt.percent(v);

    return [
      _Section(
        title: l10n.navHabits,
        icon: Icons.local_fire_department_rounded,
        stats: [
          _Stat(
              l10n.reviewAvgSuccess, pctOf(cur.habitAverage), _Delta.points(cur.habitAverage, prev.habitAverage, fmt)),
        ],
        child: cur.habits.isEmpty
            ? null
            : RankedBars(
                rows: [
                  for (final h in cur.habits.where((h) => h.rate != null))
                    RankedBar(label: h.name, value: fmt.percent(h.rate!), ratio: h.rate!),
                ],
              ),
      ),
      _Section(
        title: l10n.tasksTitle,
        icon: Icons.task_alt_rounded,
        stats: [
          _Stat(l10n.reviewCompletion, pctOf(cur.taskRate), _Delta.points(cur.taskRate, prev.taskRate, fmt)),
          _Stat(l10n.reviewPerfectDays, fmt.n(cur.perfectDays), _Delta.count(cur.perfectDays, prev.perfectDays, fmt)),
        ],
      ),
      _Section(
        title: l10n.navFinance,
        icon: Icons.account_balance_wallet_rounded,
        stats: [
          // spending going DOWN is the good direction
          _Stat(
              l10n.finExpense, fmt.money(cur.expense), _Delta.money(cur.expense, prev.expense, fmt, goodWhenUp: false)),
          _Stat(l10n.finIncome, fmt.money(cur.income), _Delta.money(cur.income, prev.income, fmt)),
        ],
      ),
      _Section(
        title: l10n.gymTabTraining,
        icon: Icons.fitness_center_rounded,
        stats: [
          _Stat(l10n.reviewSessions, fmt.n(cur.sessions), _Delta.count(cur.sessions, prev.sessions, fmt)),
          _Stat(l10n.gymVolume, '${fmt.decimal(cur.volumeKg)} ${l10n.gymKg}',
              _Delta.count(cur.volumeKg.round(), prev.volumeKg.round(), fmt)),
        ],
      ),
      _Section(
        title: l10n.gymTabNutrition,
        icon: Icons.restaurant_rounded,
        stats: [
          _Stat(l10n.reviewAvgKcal, cur.avgKcal == null ? null : fmt.n(cur.avgKcal!.round()), null),
          _Stat(l10n.reviewAvgWater, cur.avgWaterMl == null ? null : fmt.n('${cur.avgWaterMl!.round()} ml'), null),
          _Stat(
            l10n.reviewWeightChange,
            cur.weightChangeKg == null ? null : fmt.signed(cur.weightChangeKg!, ' ${l10n.gymKg}'),
            null,
          ),
        ],
      ),
      _Section(
        title: l10n.journalTitle,
        icon: Icons.menu_book_rounded,
        stats: [
          _Stat(l10n.reviewEntries, fmt.n(cur.journalEntries),
              _Delta.count(cur.journalEntries, prev.journalEntries, fmt)),
          _Stat(l10n.reviewAvgMood, cur.avgMood == null ? null : fmt.decimal(cur.avgMood!), null),
        ],
      ),
    ];
  }
}

class _Insights extends ConsumerWidget {
  const _Insights({required this.review});

  final Review review;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final lines = [
      for (final i in review.insights)
        if (insightText(i, fmt) case final text?) (insightStyle(i.tone, c), text),
    ];
    return GlassCard(
      tinted: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.reviewInsights, style: context.text.titleMedium),
          Space.gapMd,
          if (lines.isEmpty) Text(l10n.reviewNoInsights, style: context.text.bodyMedium),
          for (final ((icon, color), text) in lines)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.sm),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 20, color: color),
                  Space.gapSm,
                  Expanded(child: Text(text, style: context.text.bodyMedium)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Change vs the previous period: an arrow + signed text, colored by whether it's good news.
class _Delta {
  const _Delta(this.text, {required this.up, required this.good});

  final String text;
  final bool up;
  final bool good;

  static _Delta? _of(num diff, String text, {bool goodWhenUp = true}) =>
      diff == 0 ? null : _Delta(text, up: diff > 0, good: (diff > 0) == goodWhenUp);

  /// rates (0..1) change in percentage points
  static _Delta? points(double? cur, double? prev, Fmt fmt) {
    if (cur == null || prev == null) return null;
    final diff = ((cur - prev) * 100).round();
    return _of(diff, fmt.signed(diff));
  }

  static _Delta? count(int cur, int prev, Fmt fmt) {
    final diff = cur - prev;
    return _of(diff, fmt.signed(diff));
  }

  static _Delta? money(Money cur, Money prev, Fmt fmt, {bool goodWhenUp = true}) {
    if (prev.amountMinor == BigInt.zero) return null;
    final pct = ((cur.amountMinor - prev.amountMinor) * BigInt.from(100) ~/ prev.amountMinor).toInt();
    return _of(pct, fmt.signed(pct, '%'), goodWhenUp: goodWhenUp);
  }
}

class _Stat {
  const _Stat(this.label, this.value, this.delta);

  final String label;

  /// null = nothing to show yet ("–")
  final String? value;
  final _Delta? delta;
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.icon, required this.stats, this.child});

  final String title;
  final IconData icon;
  final List<_Stat> stats;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: GlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Icon(icon, size: 20, color: c.primary),
              Space.gapSm,
              Text(title, style: context.text.titleMedium)
            ]),
            Space.gapMd,
            Wrap(
              spacing: Space.lg,
              runSpacing: Space.md,
              children: [
                for (final s in stats)
                  ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 120),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.value ?? '–', style: context.text.headlineSmall, textDirection: TextDirection.ltr),
                        Text(s.label, style: context.text.labelSmall),
                        if (s.delta != null)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                s.delta!.up ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
                                size: 14,
                                color: s.delta!.good ? c.success : c.danger,
                              ),
                              Text(
                                '${s.delta!.text} ${context.l10n.reviewVsPrevious}',
                                style: context.text.labelSmall?.copyWith(color: c.onBg),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
              ],
            ),
            if (child != null) ...[Space.gapLg, child!],
          ],
        ),
      ),
    );
  }
}
