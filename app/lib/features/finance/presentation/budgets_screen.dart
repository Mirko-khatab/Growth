import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design_system/design_system.dart';
import '../../../core/design_system/icon_sets.dart';
import '../../../core/entitlements/entitlement_gate.dart';
import '../../../core/entitlements/entitlements.dart';
import '../../../core/l10n/error_messages.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/money.dart';
import '../domain/finance_models.dart';
import 'finance_providers.dart';

/// Monthly limits per category (Pro). Bars turn warning at 80% and danger past 100%,
/// always with the "left / over" text so state never relies on color.
class BudgetsScreen extends ConsumerWidget {
  const BudgetsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final month = Dates.today().substring(0, 7);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.finBudgets)),
      floatingActionButton: (ref.watch(entitlementsProvider).valueOrNull ?? Entitlements.guest).can(Feature.budgets)
          ? FloatingActionButton.extended(
              onPressed: () => _setBudget(context, ref),
              icon: const Icon(Icons.add_rounded),
              label: Text(l10n.finBudgetSet),
            )
          : null,
      body: AmbientBackground(
        child: EntitlementGate(
          feature: Feature.budgets,
          locked: const Padding(padding: EdgeInsets.all(Space.page), child: ProTeaser()),
          child: ref.watch(budgetsProvider(month)).when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, __) => const SizedBox.shrink(),
                data: (items) => items.isEmpty
                    ? EmptyState(icon: Icons.savings_rounded, title: l10n.finBudgets, body: l10n.finBudgetsEmpty)
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(Space.page, Space.md, Space.page, 120),
                        itemCount: items.length,
                        separatorBuilder: (_, __) => Space.gapMd,
                        itemBuilder: (_, i) => _BudgetCard(budget: items[i]),
                      ),
              ),
        ),
      ),
    );
  }

  Future<void> _setBudget(BuildContext context, WidgetRef ref, {FinCategory? category}) async {
    final l10n = context.l10n;
    final categories = (ref.read(financeCategoriesProvider).valueOrNull ?? const <FinCategory>[])
        .where((c) => c.kind == TxType.expense)
        .toList();
    final currency = ref.read(displayCurrencyProvider);
    var selected = category ?? categories.firstOrNull;
    final amount = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(l10n.finBudgetSet),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<FinCategory>(
                initialValue: selected,
                isExpanded: true,
                decoration: InputDecoration(labelText: l10n.finCategory),
                items: [for (final c in categories) DropdownMenuItem(value: c, child: Text(c.label))],
                onChanged: (c) => setState(() => selected = c),
              ),
              Space.gapMd,
              TextField(
                controller: amount,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(labelText: l10n.finBudgetLimit, suffixText: currency.code),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.commonCancel)),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.commonSave)),
          ],
        ),
      ),
    );
    final money = Money.tryParse(amount.text, currency);
    amount.dispose();
    if (ok != true || selected == null || money == null) return;
    try {
      await ref.read(financeActionsProvider).setBudget(selected!.id, money);
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(localizedError(l10n, e))));
    }
  }
}

class _BudgetCard extends ConsumerWidget {
  const _BudgetCard({required this.budget});

  final BudgetStatus budget;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final over = budget.ratio > 1;
    final color = over ? c.danger : (budget.ratio >= 0.8 ? c.warning : c.primary);
    final remaining = Money((budget.limit.amountMinor - budget.spent.amountMinor).abs(), budget.limit.currency);

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(FinanceIcons.category(budget.category.icon), color: c.onBgMuted, size: 20),
              Space.gapSm,
              Expanded(child: Text(budget.category.label, style: context.text.titleSmall)),
              IconButton(
                tooltip: l10n.commonDelete,
                icon: Icon(Icons.close_rounded, size: 18, color: c.onBgMuted),
                onPressed: () => ref.read(financeActionsProvider).deleteBudget(budget.category.id),
              ),
            ],
          ),
          Space.gapSm,
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: budget.ratio.clamp(0, 1)),
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeOutCubic,
            builder: (_, v, __) => ClipRRect(
              borderRadius: Radii.brPill,
              child: LinearProgressIndicator(value: v, minHeight: 10, backgroundColor: c.glassBorder, color: color),
            ),
          ),
          Space.gapSm,
          Row(
            children: [
              Expanded(
                child: Text(
                  '${fmt.money(budget.spent)} / ${fmt.money(budget.limit)}',
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.start,
                  style: context.text.bodySmall,
                ),
              ),
              Icon(over ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded, size: 16, color: color),
              const SizedBox(width: 4),
              Text(
                over ? l10n.finBudgetOver(fmt.money(remaining)) : l10n.finBudgetLeft(fmt.money(remaining)),
                style: context.text.labelMedium?.copyWith(color: c.onBg),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
