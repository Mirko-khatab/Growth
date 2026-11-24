import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/error_messages.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/formatters.dart';
import 'nutrition_providers.dart';

/// Weigh-ins with the 7-day smoothed trend (daily water swings hide real progress).
class WeightScreen extends ConsumerWidget {
  const WeightScreen({super.key});

  Future<void> _log(BuildContext context, WidgetRef ref, double? last) async {
    final l10n = context.l10n;
    final controller = TextEditingController(text: last?.toString() ?? '');
    final kg = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.nutLogWeight),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(suffixText: l10n.gymKg),
          onSubmitted: (v) => Navigator.pop(ctx, double.tryParse(v)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l10n.commonCancel)),
          TextButton(
              onPressed: () => Navigator.pop(ctx, double.tryParse(controller.text)), child: Text(l10n.commonSave)),
        ],
      ),
    );
    controller.dispose();
    if (kg == null) return;
    try {
      // 0.05 kg resolution, matching the server
      await ref.read(nutritionActionsProvider).setWeight(Dates.today(), (kg * 20).round() / 20);
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(localizedError(l10n, e))));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final series = ref.watch(weightSeriesProvider);
    final last = series.valueOrNull?.points.lastOrNull?.kg;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.nutWeight)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _log(context, ref, last),
        icon: const Icon(Icons.add_rounded),
        label: Text(l10n.nutLogWeight),
      ),
      body: AmbientBackground(
        child: series.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) => const SizedBox.shrink(),
          data: (s) => s.points.isEmpty
              ? EmptyState(icon: Icons.monitor_weight_rounded, title: l10n.nutWeight, body: l10n.nutNoWeight)
              : ListView(
                  padding: const EdgeInsets.fromLTRB(Space.page, Space.md, Space.page, 120),
                  children: [
                    GlassCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (s.change != null) ...[
                            Text(
                              fmt.n(l10n.nutWeightTrend(fmt.signed(s.change!))),
                              style: context.text.titleSmall,
                            ),
                            Space.gapSm,
                          ],
                          TrendLineChart(
                            color: c.primary,
                            formatValue: (v) => '${fmt.decimal(v)} ${l10n.gymKg}',
                            points: [
                              for (final p in s.average)
                                TrendPoint(label: fmt.n(l10n.dayMonth(Dates.parseYmd(p.date))), value: p.kg),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Space.gapLg,
                    GlassCard(
                      padding: const EdgeInsets.symmetric(vertical: Space.xs),
                      child: Column(
                        children: [
                          for (final p in s.points.reversed)
                            ListTile(
                              title: Text('${fmt.decimal(p.kg)} ${l10n.gymKg}', style: context.text.titleMedium),
                              subtitle: Text(fmt.n(l10n.dayMonth(Dates.parseYmd(p.date)))),
                              trailing: IconButton(
                                tooltip: l10n.commonDelete,
                                icon: Icon(Icons.close_rounded, size: 18, color: c.onBgMuted),
                                onPressed: () => ref.read(nutritionActionsProvider).deleteWeight(p.date),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
