import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/l10n/error_messages.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/money.dart';
import '../../domain/finance_models.dart';
import '../finance_labels.dart';
import '../finance_providers.dart';

/// Move money between wallets. Across USD ⇄ IQD this is a currency exchange: you enter what
/// you gave and what you got, and the real rate is shown live and saved to your rate history.
Future<void> showTransferSheet(BuildContext context) => showFrostedSheet(context, const _TransferSheet());

class _TransferSheet extends ConsumerStatefulWidget {
  const _TransferSheet();

  @override
  ConsumerState<_TransferSheet> createState() => _TransferSheetState();
}

class _TransferSheetState extends ConsumerState<_TransferSheet> {
  final _form = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _received = TextEditingController();
  final _note = TextEditingController();
  String? _from;
  String? _to;
  bool _receivedEdited = false;
  bool _saving = false;

  @override
  void dispose() {
    _amount.dispose();
    _received.dispose();
    _note.dispose();
    super.dispose();
  }

  /// "1 USD = x IQD" implied by the two amounts, or null if either is missing.
  double? _impliedRate(Wallet from, Wallet to) {
    final sent = Money.tryParse(_amount.text, from.currency);
    final got = Money.tryParse(_received.text, to.currency);
    if (sent == null || got == null || sent.amountMinor == BigInt.zero || got.amountMinor == BigInt.zero) return null;
    final s = double.parse(sent.decimal);
    final g = double.parse(got.decimal);
    return from.currency == Currency.usd ? g / s : s / g;
  }

  /// Pre-fill the received amount from the rate on file until the user types their own.
  void _prefillReceived(Wallet from, Wallet to, String? rate) {
    if (_receivedEdited || rate == null) return;
    final sent = Money.tryParse(_amount.text, from.currency);
    final r = double.tryParse(rate);
    if (sent == null || r == null || r == 0) {
      _received.text = '';
      return;
    }
    final value = double.parse(sent.decimal) * (from.currency == Currency.usd ? r : 1 / r);
    _received.text = to.currency == Currency.iqd ? value.round().toString() : value.toStringAsFixed(2);
  }

  Future<void> _save(Wallet from, Wallet to) async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await ref.read(financeActionsProvider).transfer(
            fromWalletId: from.id,
            toWalletId: to.id,
            amount: _amount.text.replaceAll(',', '').trim(),
            receivedAmount: from.currency == to.currency ? null : _received.text.replaceAll(',', '').trim(),
            note: _note.text,
          );
      HapticFeedback.lightImpact();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(localizedError(context.l10n, e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final wallets = ref.watch(walletsProvider);
    final rate = ref.watch(overviewProvider).valueOrNull?.rate?.rate;
    if (wallets.length < 2) return FrostedSheet(title: l10n.finTransfer, children: [Text(l10n.finNoWallets)]);

    _from ??= wallets[0].id;
    _to ??= wallets.firstWhere((w) => w.id != _from).id;
    final from = wallets.firstWhere((w) => w.id == _from);
    final to = wallets.firstWhere((w) => w.id == _to);
    final exchange = from.currency != to.currency;
    final implied = exchange ? _impliedRate(from, to) : null;

    String? validAmount(String? v, Currency c) {
      final m = v == null ? null : Money.tryParse(v, c);
      return m == null || m.amountMinor == BigInt.zero ? l10n.validationNumber : null;
    }

    DropdownButtonFormField<String> picker(String label, String value, ValueChanged<String> onChanged) =>
        DropdownButtonFormField<String>(
          key: ValueKey('$label-$value'),
          initialValue: value,
          decoration: InputDecoration(labelText: label),
          items: [
            for (final w in wallets)
              DropdownMenuItem(
                  value: w.id, child: Text('${w.name} · ${fmt.money(w.balance)}', overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (id) => id == null ? null : onChanged(id),
        );

    return Form(
      key: _form,
      child: FrostedSheet(
        title: exchange ? l10n.finExchange : l10n.finTransfer,
        children: [
          picker(
              l10n.finFrom,
              from.id,
              (id) => setState(() {
                    _from = id;
                    if (_to == id) _to = wallets.firstWhere((w) => w.id != id).id;
                    _receivedEdited = false;
                  })),
          Center(child: Icon(Icons.arrow_downward_rounded, color: context.colors.onBgMuted)),
          picker(
              l10n.finTo,
              to.id,
              (id) => setState(() {
                    _to = id;
                    if (_from == id) _from = wallets.firstWhere((w) => w.id != id).id;
                    _receivedEdited = false;
                  })),
          Space.gapLg,
          AmountField(
            controller: _amount,
            autofocus: true,
            label: l10n.finAmount,
            currencyLabel: from.currency.code,
            validator: (v) => validAmount(v, from.currency),
            onChanged: (_) => setState(() => _prefillReceived(from, to, rate)),
          ),
          if (exchange) ...[
            Space.gapMd,
            AmountField(
              controller: _received,
              label: l10n.finReceived,
              currencyLabel: to.currency.code,
              validator: (v) => validAmount(v, to.currency),
              onChanged: (_) => setState(() => _receivedEdited = true),
            ),
            Space.gapSm,
            AnimatedOpacity(
              duration: Motion.fast,
              opacity: implied == null ? 0 : 1,
              child: Text(
                l10n.finImpliedRate(fmt.rate(implied?.toString() ?? '0')),
                textAlign: TextAlign.center,
                style: context.text.labelLarge?.copyWith(color: context.colors.primary),
              ),
            ),
          ],
          Space.gapMd,
          TextField(
            controller: _note,
            maxLength: 500,
            decoration: InputDecoration(labelText: '${l10n.finNote} (${l10n.commonOptional})', counterText: ''),
          ),
          Space.gapXl,
          GradientButton(
            label: exchange ? l10n.finExchange : l10n.finTransfer,
            icon: Icons.swap_horiz_rounded,
            loading: _saving,
            onPressed: () => _save(from, to),
          ),
        ],
      ),
    );
  }
}
