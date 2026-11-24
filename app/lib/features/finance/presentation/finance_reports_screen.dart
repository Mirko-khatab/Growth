import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/routes.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/money.dart';
import '../domain/finance_models.dart';
import 'finance_providers.dart';
import 'finance_screen.dart';

enum _Range { month, lastMonth, threeMonths, year }

/// Where the money went, over a chosen range, valued at past or today's rate.
class FinanceReportsScreen extends ConsumerStatefulWidget {
  const FinanceReportsScreen({super.key});

  @override
  ConsumerState<FinanceReportsScreen> createState() => _FinanceReportsScreenState();
}

class _FinanceReportsScreenState extends ConsumerState<FinanceReportsScreen> {
  _Range _range = _Range.month;
  Valuation _valuation = Valuation.historical;
  bool _table = false;

  ReportKey get _key {
    final now = DateTime.now();
    final (DateTime from, DateTime to) = switch (_range) {
      _Range.month => (DateTime(now.year, now.month), now),
      _Range.lastMonth => (DateTime(now.year, now.month - 1), DateTime(now.year, now.month, 0)),
      _Range.threeMonths => (DateTime(now.year, now.month - 2), now),
      _Range.year => (DateTime(now.year), now),
    };
    return (from: Dates.ymd(from), to: Dates.ymd(to), valuation: _valuation);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final report = ref.watch(financeReportProvider(_key));

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.finReports),
        actions: [
          IconButton(
              tooltip: l10n.finBudgets,
              onPressed: () => context.push(Routes.financeBudgets),
              icon: const Icon(Icons.savings_outlined)),
        ],
      ),
      body: AmbientBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Space.page, Space.sm, Space.page, Space.xxxl),
          children: [
            // filters live in one row above the charts
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final (r, label) in [
                    (_Range.month, l10n.finRangeMonth),
                    (_Range.lastMonth, l10n.finRangeLastMonth),
                    (_Range.threeMonths, l10n.finRange3Months),
                    (_Range.year, l10n.finRangeYear),
                  ])
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: Space.sm),
                      child: ChoiceChip(
                          label: Text(label), selected: _range == r, onSelected: (_) => setState(() => _range = r)),
                    ),
                ],
              ),
            ),
            Space.gapSm,
            SegmentedButton<Valuation>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: Valuation.historical, label: Text(l10n.finValuationHistorical)),
                ButtonSegment(value: Valuation.current, label: Text(l10n.finValuationCurrent)),
              ],
              selected: {_valuation},
              onSelectionChanged: (s) => setState(() => _valuation = s.first),
            ),
            Space.gapLg,
            ...report.when<List<Widget>>(
              loading: () => [const SizedBox(height: 240, child: Center(child: CircularProgressIndicator()))],
              error: (_, __) => const [SizedBox.shrink()],
              data: (r) => [
                if (r.unconverted > 0) ...[
                  Text(l10n.finUnconverted, style: context.text.bodySmall?.copyWith(color: context.colors.warning)),
                  Space.gapMd,
                ],
                _Totals(report: r),
                Space.gapLg,
                SectionHeader(
                  title: l10n.finIncomeVsExpense,
                  trailing: TextButton.icon(
                    onPressed: () => setState(() => _table = !_table),
                    icon: Icon(_table ? Icons.bar_chart_rounded : Icons.table_rows_rounded, size: 18),
                    label: Text(_table ? l10n.finChartView : l10n.finTableView),
                  ),
                ),
                GlassCard(child: _table ? _SeriesTable(report: r) : _SeriesChart(report: r)),
                Space.gapLg,
                SectionHeader(title: l10n.finSpendingByCategory),
                GlassCard(
                  child: CategoryBars(items: r.byCategory.where((c) => c.kind == TxType.expense).toList()),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Totals extends ConsumerWidget {
  const _Totals({required this.report});

  final FinanceReport report;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    Widget stat(String label, Money m, Color marker) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Container(width: 8, height: 8, decoration: BoxDecoration(color: marker, shape: BoxShape.circle)),
                const SizedBox(width: 6),
                Text(label, style: context.text.labelMedium),
              ]),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(fmt.money(m), textDirection: TextDirection.ltr, style: context.text.titleLarge),
              ),
            ],
          ),
        );
    return GlassCard(
      child: Row(
        children: [
          stat(l10n.finIncome, report.income, c.chartIncome),
          stat(l10n.finExpense, report.expense, c.chartExpense),
          stat(l10n.finNet, report.net, c.primary),
        ],
      ),
    );
  }
}

String _periodLabel(String period, String granularity, BuildContext context) {
  final l10n = context.l10n;
  if (granularity == 'month') return l10n.monthName(int.parse(period.substring(5, 7))).characters.take(3).toString();
  return int.parse(period.substring(8, 10)).toString();
}

double _major(Money m) => m.amountMinor.toDouble() / (m.currency.decimals == 0 ? 1 : 100);

class _SeriesChart extends ConsumerWidget {
  const _SeriesChart({required this.report});

  final FinanceReport report;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final currency = report.income.currency;
    return PairedBarChart(
      labelA: l10n.finIncome,
      labelB: l10n.finExpense,
      colorA: c.chartIncome,
      colorB: c.chartExpense,
      formatValue: (v) => fmt.money(Money(BigInt.from((v * (currency.decimals == 0 ? 1 : 100)).round()), currency)),
      pairs: [
        for (final s in report.series)
          BarPair(
            label: fmt.n(_periodLabel(s.period, report.granularity, context)),
            a: _major(s.income),
            b: _major(s.expense),
          ),
      ],
    );
  }
}

/// The accessible alternative to the chart: the same numbers as rows.
class _SeriesTable extends ConsumerWidget {
  const _SeriesTable({required this.report});

  final FinanceReport report;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final rows =
        report.series.where((s) => s.income.amountMinor != BigInt.zero || s.expense.amountMinor != BigInt.zero);
    final head = context.text.labelMedium;
    return Table(
      columnWidths: const {0: FlexColumnWidth(1.2), 1: FlexColumnWidth(2), 2: FlexColumnWidth(2)},
      children: [
        TableRow(
            children: [Text('', style: head), Text(l10n.finIncome, style: head), Text(l10n.finExpense, style: head)]),
        for (final s in rows)
          TableRow(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: Space.xs),
                child: Text(fmt.n(_periodLabel(s.period, report.granularity, context)), style: context.text.bodySmall),
              ),
              Text(fmt.money(s.income), textDirection: TextDirection.ltr, style: context.text.bodyMedium),
              Text(fmt.money(s.expense), textDirection: TextDirection.ltr, style: context.text.bodyMedium),
            ],
          ),
      ],
    );
  }
}
