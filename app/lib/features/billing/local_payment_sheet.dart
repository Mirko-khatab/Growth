import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design_system/design_system.dart';
import '../../core/l10n/error_messages.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/money.dart';
import '../../l10n/generated/app_localizations.dart';
import 'billing_data.dart';
import 'billing_models.dart';

/// Pay with FIB / ZainCash / FastPay / cash: send the money, then submit the transaction number.
Future<void> showLocalPaymentSheet(
  BuildContext context, {
  required Product product,
  required Currency currency,
  required Map<LocalMethod, String> methods,
}) =>
    showFrostedSheet(context, _LocalPaymentSheet(product: product, currency: currency, methods: methods));

String localMethodLabel(AppLocalizations l10n, LocalMethod m) => switch (m) {
      LocalMethod.fib => l10n.methodFib,
      LocalMethod.zaincash => l10n.methodZaincash,
      LocalMethod.fastpay => l10n.methodFastpay,
      LocalMethod.cash => l10n.methodCash,
    };

class _LocalPaymentSheet extends ConsumerStatefulWidget {
  const _LocalPaymentSheet({required this.product, required this.currency, required this.methods});

  final Product product;
  final Currency currency;
  final Map<LocalMethod, String> methods;

  @override
  ConsumerState<_LocalPaymentSheet> createState() => _LocalPaymentSheetState();
}

class _LocalPaymentSheetState extends ConsumerState<_LocalPaymentSheet> {
  late LocalMethod _method = widget.methods.keys.first;
  final _reference = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _reference.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    try {
      await ref.read(billingRepositoryProvider).requestLocal(
            productId: widget.product.id,
            method: _method,
            currency: widget.currency,
            reference: _reference.text.trim(),
          );
      refreshBilling(ref);
      if (mounted) Navigator.of(context).pop();
      messenger.showSnackBar(SnackBar(content: Text(l10n.payPending)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(localizedError(l10n, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final fmt = ref.fmt(context);
    final destination = widget.methods[_method]!;
    final amount = fmt.ltr(fmt.money(widget.product.priceIn(widget.currency)));

    return FrostedSheet(
      title: l10n.payLocalTitle,
      children: [
        Wrap(
          spacing: Space.sm,
          children: [
            for (final m in widget.methods.keys)
              ChoiceChip(
                label: Text(localMethodLabel(l10n, m)),
                selected: m == _method,
                onSelected: (_) => setState(() => _method = m),
              ),
          ],
        ),
        Space.gapLg,
        Text(l10n.paySendTo(amount), style: context.text.titleSmall),
        Space.gapSm,
        GlassCard(
          tinted: true,
          child: Row(
            children: [
              Expanded(
                child: SelectableText(
                  destination,
                  // account numbers read left-to-right in every language
                  textDirection: _method == LocalMethod.cash ? null : TextDirection.ltr,
                  style: context.text.titleMedium,
                ),
              ),
              if (_method != LocalMethod.cash)
                TextButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: destination));
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.payCopied)));
                  },
                  icon: Icon(Icons.copy_rounded, size: 18, color: c.primary),
                  label: Text(l10n.payCopy),
                ),
            ],
          ),
        ),
        Space.gapLg,
        Text(l10n.payEnterReference, style: context.text.titleSmall),
        Space.gapSm,
        TextField(
          controller: _reference,
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(labelText: l10n.payReference),
          onChanged: (_) => setState(() {}),
        ),
        Space.gapXl,
        GradientButton(
          label: l10n.paySubmit,
          loading: _busy,
          onPressed: _reference.text.trim().length >= 3 ? _submit : null,
        ),
      ],
    );
  }
}
