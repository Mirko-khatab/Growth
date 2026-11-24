import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/design_system/icon_sets.dart';
import '../../../../core/l10n/error_messages.dart';
import '../../../../core/utils/money.dart';
import '../../domain/finance_models.dart';
import '../finance_labels.dart';
import '../finance_providers.dart';

/// Create a wallet, or edit one (rename, correct its balance, delete). Currency is fixed once created.
Future<void> showWalletSheet(BuildContext context, {Wallet? wallet}) =>
    showFrostedSheet(context, _WalletSheet(wallet: wallet));

class _WalletSheet extends ConsumerStatefulWidget {
  const _WalletSheet({this.wallet});

  final Wallet? wallet;

  @override
  ConsumerState<_WalletSheet> createState() => _WalletSheetState();
}

class _WalletSheetState extends ConsumerState<_WalletSheet> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.wallet?.name ?? '');
  late final _balance = TextEditingController(text: widget.wallet?.balance.decimal ?? '');
  late Currency _currency = widget.wallet?.currency ?? Currency.iqd;
  late WalletType _type = widget.wallet?.type ?? WalletType.cash;
  late String _color = widget.wallet?.color ?? HabitColors.toHex(HabitColors.all.first);
  bool _saving = false;

  bool get _isEdit => widget.wallet != null;

  /// Untouched balances (possibly negative after overspending) pass through as-is.
  bool get _balanceChanged => !_isEdit || _balance.text.trim() != widget.wallet!.balance.decimal;

  @override
  void dispose() {
    _name.dispose();
    _balance.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final actions = ref.read(financeActionsProvider);
    final balance =
        _balanceChanged ? Money.tryParse(_balance.text.isEmpty ? '0' : _balance.text, _currency)!.decimal : null;
    try {
      if (_isEdit) {
        final w = widget.wallet!;
        await actions.updateWallet(w.id, {'name': _name.text.trim(), 'type': _type.name, 'color': _color});
        // a changed balance is recorded as an adjustment, so history stays truthful
        if (balance != null) await actions.adjustBalance(w.id, balance);
      } else {
        await actions.createWallet(
            name: _name.text.trim(), currency: _currency, type: _type, initialBalance: balance!, color: _color);
      }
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
        content: Text(l10n.finWalletDeleteConfirm),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.commonCancel)),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.commonDelete)),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(financeActionsProvider).deleteWallet(widget.wallet!.id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;

    return Form(
      key: _form,
      child: FrostedSheet(
        title: _isEdit ? l10n.finWalletEdit : l10n.finWalletNew,
        actions: [if (_isEdit) IconButton(onPressed: _delete, icon: Icon(Icons.delete_outline, color: c.danger))],
        children: [
          TextFormField(
            controller: _name,
            maxLength: 80,
            autofocus: !_isEdit,
            decoration:
                InputDecoration(labelText: l10n.finWalletName, hintText: l10n.finWalletNameHint, counterText: ''),
            validator: (v) => (v == null || v.trim().isEmpty) ? l10n.validationRequired : null,
          ),
          Space.gapLg,
          if (!_isEdit) ...[
            Text(l10n.finCurrency, style: context.text.titleSmall),
            Space.gapSm,
            SegmentedButton<Currency>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: Currency.iqd, label: Text('IQD')),
                ButtonSegment(value: Currency.usd, label: Text('USD')),
              ],
              selected: {_currency},
              onSelectionChanged: (s) => setState(() => _currency = s.first),
            ),
            Space.gapLg,
          ],
          Text(l10n.finWalletType, style: context.text.titleSmall),
          Space.gapSm,
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: [
              for (final t in WalletType.values)
                ChoiceChip(
                  avatar: Icon(FinanceIcons.wallet(t.name), size: 18),
                  label: Text(l10n.walletType(t)),
                  selected: _type == t,
                  onSelected: (_) => setState(() => _type = t),
                ),
            ],
          ),
          Space.gapLg,
          AmountField(
            controller: _balance,
            label: _isEdit ? l10n.finAdjustBalance : l10n.finInitialBalance,
            currencyLabel: _currency.code,
            validator: (v) => !_balanceChanged || v == null || v.isEmpty || Money.tryParse(v, _currency) != null
                ? null
                : l10n.validationNumber,
          ),
          Space.gapLg,
          Wrap(
            spacing: Space.md,
            children: [
              for (final swatch in HabitColors.all)
                GestureDetector(
                  onTap: () => setState(() => _color = HabitColors.toHex(swatch)),
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: swatch,
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: HabitColors.toHex(swatch) == _color.toUpperCase() ? c.onBg : Colors.transparent,
                          width: 3),
                    ),
                  ),
                ),
            ],
          ),
          Space.gapXl,
          GradientButton(label: l10n.commonSave, icon: Icons.check_rounded, loading: _saving, onPressed: _save),
        ],
      ),
    );
  }
}
