import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/design_system/icon_sets.dart';
import '../../../../core/utils/dates.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/finance_models.dart';
import '../finance_labels.dart';
import 'transaction_sheet.dart';

/// One transaction row. Inflows read green-ish via the income token *and* a "+" sign,
/// so the direction never depends on color alone.
class TxnTile extends ConsumerWidget {
  const TxnTile({super.key, required this.txn, required this.walletName});

  final Txn txn;
  final String walletName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final fmt = ref.fmt(context);

    final (IconData icon, String title) = switch (txn.type) {
      TxType.transfer => (Icons.swap_horiz_rounded, l10n.finTransfer),
      TxType.adjustment => (Icons.tune_rounded, l10n.finAdjustment),
      _ => (FinanceIcons.category(txn.category?.icon), txn.category?.label ?? l10n.txType(txn.type)),
    };

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: Space.lg),
      onTap: txn.type == TxType.income || txn.type == TxType.expense
          ? () => showTransactionSheet(context, txn: txn)
          : null,
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(color: c.tealGlass, borderRadius: Radii.brMd),
        child: Icon(icon, color: c.primary, size: 20),
      ),
      title: Text(title, style: context.text.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [walletName, if (txn.note != null) txn.note!, fmt.n(Dates.hhmm(txn.occurredAt.hour, txn.occurredAt.minute))]
            .join(' · '),
        style: context.text.bodySmall,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Text(
        fmt.signedMoney(txn.amount),
        textDirection: TextDirection.ltr,
        style: context.text.titleSmall?.copyWith(color: txn.isInflow ? c.chartIncome : c.onBg),
      ),
    );
  }
}
