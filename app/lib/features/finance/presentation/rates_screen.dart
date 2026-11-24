import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design_system/design_system.dart';
import '../../../core/utils/formatters.dart';
import 'finance_labels.dart';
import 'finance_providers.dart';
import 'widgets/rate_dialog.dart';

/// Your USD → IQD rate history: rates you typed in and rates from real exchanges.
class RatesScreen extends ConsumerWidget {
  const RatesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final rates = ref.watch(ratesProvider);
    final latest = rates.valueOrNull?.firstOrNull;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.finRates)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showRateDialog(context, ref, current: latest?.rate),
        icon: const Icon(Icons.add_rounded),
        label: Text(l10n.finSetRate),
      ),
      body: AmbientBackground(
        child: rates.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) => const SizedBox.shrink(),
          data: (list) => list.isEmpty
              ? EmptyState(icon: Icons.currency_exchange_rounded, title: l10n.finRates, body: l10n.finRateMissing)
              : ListView(
                  padding: const EdgeInsets.fromLTRB(Space.page, Space.md, Space.page, 120),
                  children: [
                    GlassCard(
                      tinted: true,
                      padding: const EdgeInsets.all(Space.xl),
                      child: Column(
                        children: [
                          Text(l10n.finRate(fmt.rate(latest!.rate)),
                              style: context.text.headlineMedium, textDirection: TextDirection.ltr),
                          Space.gapXs,
                          Text(
                            fmt.n(MaterialLocalizations.of(context).formatFullDate(latest.effectiveAt)),
                            style: context.text.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    Space.gapLg,
                    GlassCard(
                      padding: const EdgeInsets.symmetric(vertical: Space.xs),
                      child: Column(
                        children: [
                          for (final r in list)
                            ListTile(
                              key: ValueKey(r.id),
                              leading: Icon(r.fromExchange ? Icons.swap_horiz_rounded : Icons.edit_rounded,
                                  color: c.onBgMuted),
                              title: Text(fmt.rate(r.rate),
                                  textDirection: TextDirection.ltr, style: context.text.titleMedium),
                              subtitle: Text(
                                '${r.fromExchange ? l10n.finRateSourceExchange : l10n.finRateSourceManual} · '
                                '${fmt.n(MaterialLocalizations.of(context).formatShortDate(r.effectiveAt))}',
                              ),
                              trailing: IconButton(
                                tooltip: l10n.commonDelete,
                                icon: Icon(Icons.close_rounded, size: 18, color: c.onBgMuted),
                                onPressed: () => ref.read(financeActionsProvider).deleteRate(r.id),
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
