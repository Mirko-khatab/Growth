import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/routes.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/design_system/icon_sets.dart';
import '../../../core/l10n/error_messages.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/money.dart';
import '../../shell/tab_page.dart';
import '../domain/finance_models.dart';
import 'finance_labels.dart';
import 'finance_providers.dart';
import 'widgets/rate_dialog.dart';
import 'widgets/transaction_sheet.dart';
import 'widgets/transfer_sheet.dart';
import 'widgets/txn_tile.dart';
import 'widgets/wallet_sheet.dart';

class FinanceScreen extends ConsumerWidget {
  const FinanceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final overview = ref.watch(overviewProvider);

    return TabPage(
      title: l10n.navFinance,
      actions: [
        IconButton(
            tooltip: l10n.finReports,
            onPressed: () => context.push(Routes.financeReports),
            icon: const Icon(Icons.insights_rounded)),
      ],
      onRefresh: () async {
        ref.invalidate(transactionsProvider(null));
        ref.invalidate(overviewProvider);
        await ref.read(overviewProvider.future);
      },
      slivers: overview.when<List<Widget>>(
        loading: () =>
            [const SliverFillRemaining(hasScrollBody: false, child: Center(child: CircularProgressIndicator()))],
        error: (e, _) => [
          SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyState(icon: Icons.cloud_off_rounded, title: localizedError(l10n, e), body: ''),
          ),
        ],
        data: (o) => o.wallets.isEmpty
            ? [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyState(
                    icon: Icons.account_balance_wallet_rounded,
                    title: l10n.finWalletNew,
                    body: l10n.finNoWallets,
                    action: GradientButton(
                      label: l10n.finWalletNew,
                      icon: Icons.add_rounded,
                      expand: false,
                      onPressed: () => showWalletSheet(context),
                    ),
                  ),
                ),
              ]
            : [
                SliverToBoxAdapter(child: _NetWorthCard(overview: o)),
                const SliverToBoxAdapter(child: Space.gapLg),
                const SliverToBoxAdapter(child: _QuickActions()),
                const SliverToBoxAdapter(child: Space.gapXl),
                SliverToBoxAdapter(child: SectionHeader(title: l10n.finWallets)),
                SliverToBoxAdapter(child: _WalletStrip(wallets: o.wallets)),
                const SliverToBoxAdapter(child: Space.gapXl),
                SliverToBoxAdapter(child: SectionHeader(title: l10n.finThisMonth)),
                SliverToBoxAdapter(child: _MonthStats(overview: o)),
                if (o.topExpenses.isNotEmpty) ...[
                  const SliverToBoxAdapter(child: Space.gapXl),
                  SliverToBoxAdapter(
                    child: SectionHeader(
                      title: l10n.finSpendingByCategory,
                      trailing: TextButton(
                          onPressed: () => context.push(Routes.financeReports), child: Text(l10n.commonSeeAll)),
                    ),
                  ),
                  SliverToBoxAdapter(child: GlassCard(child: CategoryBars(items: o.topExpenses))),
                ],
                const SliverToBoxAdapter(child: Space.gapXl),
                SliverToBoxAdapter(
                  child: SectionHeader(
                    title: l10n.finRecent,
                    trailing: TextButton(
                        onPressed: () => context.push(Routes.financeTransactions), child: Text(l10n.commonSeeAll)),
                  ),
                ),
                SliverToBoxAdapter(child: _RecentTransactions(wallets: o.wallets)),
              ],
      ),
    );
  }
}

class _NetWorthCard extends ConsumerWidget {
  const _NetWorthCard({required this.overview});

  final Overview overview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final rate = overview.rate;

    return GlassCard(
      tinted: true,
      padding: const EdgeInsets.all(Space.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(l10n.finNetWorth, style: context.text.labelLarge?.copyWith(color: c.onBgMuted))),
              SegmentedButton<Currency>(
                showSelectedIcon: false,
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
                segments: const [
                  ButtonSegment(value: Currency.usd, label: Text('USD')),
                  ButtonSegment(value: Currency.iqd, label: Text('IQD')),
                ],
                selected: {overview.currency},
                onSelectionChanged: (s) => ref.read(displayCurrencyProvider.notifier).set(s.first),
              ),
            ],
          ),
          Space.gapSm,
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              fmt.money(overview.netWorth),
              textDirection: TextDirection.ltr,
              style: context.text.displayMedium,
            ).animate(key: ValueKey(overview.netWorth.amountMinor)).fadeIn(duration: 300.ms),
          ),
          Space.gapMd,
          if (rate != null)
            ActionChip(
              avatar: const Icon(Icons.currency_exchange_rounded, size: 18),
              label: Text(
                '${l10n.finRate(fmt.rate(rate.rate))} · '
                '${l10n.finRateUpdated(fmt.n(MaterialLocalizations.of(context).formatShortMonthDay(rate.effectiveAt)))}',
              ),
              onPressed: () => context.push(Routes.financeRates),
            )
          else
            Container(
              padding: const EdgeInsets.all(Space.md),
              decoration: BoxDecoration(color: c.warning.withValues(alpha: 0.15), borderRadius: Radii.brMd),
              child: Row(
                children: [
                  Icon(Icons.info_outline_rounded, color: c.warning),
                  Space.gapSm,
                  Expanded(child: Text(l10n.finRateMissing, style: context.text.bodySmall?.copyWith(color: c.onBg))),
                  TextButton(onPressed: () => showRateDialog(context, ref), child: Text(l10n.finSetRate)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    Widget action(IconData icon, String label, Color color, VoidCallback onTap) => Expanded(
          child: GlassCard(
            onTap: onTap,
            padding: const EdgeInsets.symmetric(vertical: Space.md),
            child: Column(
              children: [
                Icon(icon, color: color),
                Space.gapXs,
                Text(label,
                    style: context.text.labelMedium?.copyWith(color: c.onBg),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        );
    return Row(
      children: [
        action(Icons.north_east_rounded, l10n.finExpense, c.chartExpense, () => showTransactionSheet(context)),
        Space.gapMd,
        action(Icons.south_west_rounded, l10n.finIncome, c.chartIncome,
            () => showTransactionSheet(context, type: TxType.income)),
        Space.gapMd,
        action(Icons.swap_horiz_rounded, l10n.finTransfer, c.primary, () => showTransferSheet(context)),
      ],
    );
  }
}

class _WalletStrip extends ConsumerWidget {
  const _WalletStrip({required this.wallets});

  final List<Wallet> wallets;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final fmt = ref.fmt(context);
    return SizedBox(
      height: 120,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: wallets.length + 1,
        separatorBuilder: (_, __) => Space.gapMd,
        itemBuilder: (context, i) {
          if (i == wallets.length) {
            return SizedBox(
              width: 72,
              child: GlassCard(
                onTap: () => showWalletSheet(context),
                child: Center(child: Icon(Icons.add_rounded, color: c.primary)),
              ),
            );
          }
          final w = wallets[i];
          final color = HabitColors.parse(w.color);
          return SizedBox(
            width: 170,
            child: GlassCard(
              onTap: () => showWalletSheet(context, wallet: w),
              padding: const EdgeInsets.all(Space.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(FinanceIcons.wallet(w.type.name), color: color, size: 20),
                      Space.gapSm,
                      Expanded(
                          child: Text(w.name,
                              style: context.text.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis)),
                    ],
                  ),
                  const Spacer(),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(fmt.money(w.balance), textDirection: TextDirection.ltr, style: context.text.titleLarge),
                  ),
                  if (w.converted != null && w.converted!.currency != w.currency)
                    Text('≈ ${fmt.money(w.converted!)}',
                        textDirection: TextDirection.ltr, style: context.text.labelSmall),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Three headline numbers — stat tiles, not a chart.
class _MonthStats extends ConsumerWidget {
  const _MonthStats({required this.overview});

  final Overview overview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    Widget tile(String label, Money value, Color marker) => Expanded(
          child: GlassCard(
            padding: const EdgeInsets.all(Space.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(width: 8, height: 8, decoration: BoxDecoration(color: marker, shape: BoxShape.circle)),
                    const SizedBox(width: 6),
                    Text(label, style: context.text.labelMedium),
                  ],
                ),
                Space.gapXs,
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(fmt.money(value), textDirection: TextDirection.ltr, style: context.text.titleMedium),
                ),
              ],
            ),
          ),
        );
    return Row(
      children: [
        tile(l10n.finIncome, overview.income, c.chartIncome),
        Space.gapSm,
        tile(l10n.finExpense, overview.expense, c.chartExpense),
        Space.gapSm,
        tile(l10n.finNet, overview.net, c.primary),
      ],
    );
  }
}

/// Spending by category as ranked, labeled bars (shared with the reports screen).
class CategoryBars extends ConsumerWidget {
  const CategoryBars({super.key, required this.items});

  final List<CategoryAmount> items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fmt = ref.fmt(context);
    final l10n = context.l10n;
    if (items.isEmpty) return const SizedBox.shrink();
    final max = items.first.amount.amountMinor;
    return RankedBars(
      rows: [
        for (final item in items)
          RankedBar(
            label: item.category?.label ?? l10n.catOther,
            value: fmt.money(item.amount),
            ratio: max == BigInt.zero ? 0 : (item.amount.amountMinor * BigInt.from(1000) ~/ max).toInt() / 1000,
            icon: FinanceIcons.category(item.category?.icon),
            trailing: fmt.percent(item.share),
          ),
      ],
    );
  }
}

class _RecentTransactions extends ConsumerWidget {
  const _RecentTransactions({required this.wallets});

  final List<Wallet> wallets;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final txns = ref.watch(transactionsProvider(null)).valueOrNull;
    if (txns == null) return const SizedBox(height: 80, child: Center(child: CircularProgressIndicator()));
    if (txns.isEmpty) return GlassCard(child: Text(l10n.finNoTransactions, style: context.text.bodyMedium));
    final names = {for (final w in wallets) w.id: w.name};
    return GlassCard(
      padding: const EdgeInsets.symmetric(vertical: Space.xs),
      child: Column(
        children: [
          for (final t in txns.take(6)) TxnTile(key: ValueKey(t.id), txn: t, walletName: names[t.walletId] ?? '')
        ],
      ),
    );
  }
}
