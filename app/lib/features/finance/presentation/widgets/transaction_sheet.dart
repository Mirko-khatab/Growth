import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/design_system/icon_sets.dart';
import '../../../../core/l10n/error_messages.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/money.dart';
import '../../domain/finance_models.dart';
import '../finance_providers.dart';

/// Add / edit an income or expense. Amount first, then wallet and category — three taps.
Future<void> showTransactionSheet(BuildContext context, {TxType type = TxType.expense, Txn? txn}) =>
    showFrostedSheet(context, _TransactionSheet(type: txn?.type ?? type, txn: txn));

class _TransactionSheet extends ConsumerStatefulWidget {
  const _TransactionSheet({required this.type, this.txn});

  final TxType type;
  final Txn? txn;

  @override
  ConsumerState<_TransactionSheet> createState() => _TransactionSheetState();
}

class _TransactionSheetState extends ConsumerState<_TransactionSheet> {
  final _form = GlobalKey<FormState>();
  late final TxnDraft _draft = widget.txn != null ? TxnDraft.from(widget.txn!) : TxnDraft(type: widget.type);
  late final _amount = TextEditingController(text: _draft.amount);
  late final _note = TextEditingController(text: _draft.note ?? '');
  bool _saving = false;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate() || _draft.walletId == null) return;
    setState(() => _saving = true);
    _draft
      ..amount = _amount.text
      ..note = _note.text;
    try {
      await ref.read(financeActionsProvider).saveTransaction(_draft, id: widget.txn?.id);
      HapticFeedback.lightImpact();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(localizedError(context.l10n, e))));
    }
  }

  Future<void> _delete() async {
    final l10n = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(l10n.finDeleteTransaction),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.commonCancel)),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.commonDelete)),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(financeActionsProvider).deleteTransaction(widget.txn!.id);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _addCategory() async {
    final l10n = context.l10n;
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.finAddCategory),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 60,
          decoration: InputDecoration(labelText: l10n.finCategoryName),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l10n.commonCancel)),
          TextButton(onPressed: () => Navigator.pop(ctx, controller.text), child: Text(l10n.commonSave)),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.trim().isEmpty) return;
    final category = await ref.read(financeActionsProvider).addCategory(_draft.type, name.trim());
    setState(() => _draft.categoryId = category.id);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final wallets = ref.watch(walletsProvider);
    final categories = (ref.watch(financeCategoriesProvider).valueOrNull ?? const <FinCategory>[])
        .where((cat) => cat.kind == _draft.type)
        .toList();
    _draft.walletId ??= wallets.firstOrNull?.id;
    final wallet = wallets.where((w) => w.id == _draft.walletId).firstOrNull;
    final currency = wallet?.currency ?? Currency.usd;

    return Form(
      key: _form,
      child: FrostedSheet(
        title: widget.txn == null
            ? (_draft.type == TxType.expense ? l10n.finAddExpense : l10n.finAddIncome)
            : l10n.commonEdit,
        actions: [
          if (widget.txn != null) IconButton(onPressed: _delete, icon: Icon(Icons.delete_outline, color: c.danger)),
        ],
        children: [
          if (widget.txn == null) ...[
            SegmentedButton<TxType>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                    value: TxType.expense, label: Text(l10n.finExpense), icon: const Icon(Icons.north_east_rounded)),
                ButtonSegment(
                    value: TxType.income, label: Text(l10n.finIncome), icon: const Icon(Icons.south_west_rounded)),
              ],
              selected: {_draft.type},
              onSelectionChanged: (s) => setState(() {
                _draft
                  ..type = s.first
                  ..categoryId = null;
              }),
            ),
            Space.gapLg,
          ],
          AmountField(
            controller: _amount,
            autofocus: widget.txn == null,
            currencyLabel: currency.code,
            validator: (v) {
              final m = v == null ? null : Money.tryParse(v, currency);
              return m == null || m.amountMinor == BigInt.zero ? l10n.validationNumber : null;
            },
          ),
          Space.gapLg,
          Text(l10n.finWallet, style: context.text.titleSmall),
          Space.gapSm,
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: [
              for (final w in wallets)
                ChoiceChip(
                  avatar: Icon(FinanceIcons.wallet(w.type.name), size: 18),
                  label: Text('${w.name} · ${fmt.money(w.balance)}'),
                  selected: _draft.walletId == w.id,
                  onSelected: (_) => setState(() => _draft.walletId = w.id),
                ),
            ],
          ),
          Space.gapLg,
          Text(l10n.finCategory, style: context.text.titleSmall),
          Space.gapSm,
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: [
              for (final cat in categories)
                ChoiceChip(
                  avatar: Icon(FinanceIcons.category(cat.icon), size: 18),
                  label: Text(cat.label),
                  selected: _draft.categoryId == cat.id,
                  onSelected: (sel) => setState(() => _draft.categoryId = sel ? cat.id : null),
                ),
              ActionChip(
                  avatar: const Icon(Icons.add_rounded, size: 18),
                  label: Text(l10n.finAddCategory),
                  onPressed: _addCategory),
            ],
          ),
          Space.gapLg,
          Row(
            children: [
              ActionChip(
                avatar: const Icon(Icons.event_rounded, size: 18),
                label: Text(fmt.n(MaterialLocalizations.of(context).formatShortDate(_draft.occurredAt))),
                onPressed: () async {
                  final now = DateTime.now();
                  final d = await showDatePicker(
                    context: context,
                    initialDate: _draft.occurredAt,
                    firstDate: DateTime(now.year - 5),
                    lastDate: now,
                  );
                  if (d != null) {
                    final t = _draft.occurredAt;
                    setState(() => _draft.occurredAt = DateTime(d.year, d.month, d.day, t.hour, t.minute));
                  }
                },
              ),
            ],
          ),
          Space.gapMd,
          TextField(
            controller: _note,
            maxLength: 500,
            decoration: InputDecoration(labelText: '${l10n.finNote} (${l10n.commonOptional})', counterText: ''),
          ),
          Space.gapXl,
          GradientButton(
              label: l10n.commonSave,
              icon: Icons.check_rounded,
              loading: _saving,
              onPressed: wallet == null ? null : _save),
        ],
      ),
    );
  }
}
