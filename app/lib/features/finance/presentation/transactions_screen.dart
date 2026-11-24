import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design_system/design_system.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/formatters.dart';
import '../domain/finance_models.dart';
import 'finance_providers.dart';
import 'widgets/txn_tile.dart';

/// Full history, grouped by day, loading more as you scroll. Filter by wallet with the chips.
class TransactionsScreen extends ConsumerStatefulWidget {
  const TransactionsScreen({super.key});

  @override
  ConsumerState<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends ConsumerState<TransactionsScreen> {
  final _scroll = ScrollController();
  String? _walletId;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      // start fetching well before the end so scrolling never hits a wall
      if (_scroll.position.extentAfter < 600) ref.read(transactionsProvider(_walletId).notifier).loadMore();
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final wallets = ref.watch(walletsProvider);
    final names = {for (final w in wallets) w.id: w.name};
    final txns = ref.watch(transactionsProvider(_walletId));
    final hasMore = ref.read(transactionsProvider(_walletId).notifier).hasMore;

    // flatten into day headers + rows once per build; the list itself is lazily built
    final rows = <Object>[];
    String? lastDate;
    for (final t in txns.valueOrNull ?? const <Txn>[]) {
      if (t.date != lastDate) rows.add(lastDate = t.date);
      rows.add(t);
    }

    return Scaffold(
      appBar: AppBar(title: Text(l10n.finTransactions)),
      body: AmbientBackground(
        child: Column(
          children: [
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: Space.page),
                children: [
                  for (final w in [null, ...wallets])
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: Space.sm),
                      child: ChoiceChip(
                        label: Text(w?.name ?? l10n.finWallets),
                        selected: _walletId == w?.id,
                        onSelected: (_) => setState(() => _walletId = w?.id),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: txns.isLoading && rows.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : rows.isEmpty
                      ? EmptyState(
                          icon: Icons.receipt_long_rounded, title: l10n.finTransactions, body: l10n.finNoTransactions)
                      : ListView.builder(
                          controller: _scroll,
                          padding: const EdgeInsets.fromLTRB(Space.page, Space.sm, Space.page, Space.xxxl),
                          itemCount: rows.length + (hasMore ? 1 : 0),
                          itemBuilder: (context, i) {
                            if (i == rows.length) {
                              return const Padding(
                                  padding: EdgeInsets.all(Space.lg), child: Center(child: CircularProgressIndicator()));
                            }
                            final row = rows[i];
                            if (row is String) {
                              final d = Dates.parseYmd(row);
                              return Padding(
                                padding: const EdgeInsets.fromLTRB(Space.xs, Space.lg, Space.xs, Space.xs),
                                child: Text(fmt.n('${l10n.weekdayName(d.weekday)} · ${l10n.dayMonth(d)} ${d.year}'),
                                    style: context.text.labelLarge),
                              );
                            }
                            final t = row as Txn;
                            return TxnTile(key: ValueKey(t.id), txn: t, walletName: names[t.walletId] ?? '');
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}
