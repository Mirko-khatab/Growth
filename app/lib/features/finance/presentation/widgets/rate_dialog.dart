import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/l10n/error_messages.dart';
import '../finance_providers.dart';

/// "1 USD = ? IQD" — today's market rate as the user sees it.
Future<void> showRateDialog(BuildContext context, WidgetRef ref, {String? current}) async {
  final l10n = context.l10n;
  final controller = TextEditingController(text: current ?? '');
  final rate = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l10n.finSetRate),
      content: TextField(
        controller: controller,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
        textDirection: TextDirection.ltr,
        decoration: InputDecoration(labelText: l10n.finRateHint, prefixText: '1 USD = ', suffixText: 'IQD'),
        onSubmitted: (v) => Navigator.pop(ctx, v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l10n.commonCancel)),
        TextButton(onPressed: () => Navigator.pop(ctx, controller.text), child: Text(l10n.commonSave)),
      ],
    ),
  );
  controller.dispose();
  final value = rate?.trim();
  if (value == null || value.isEmpty || (double.tryParse(value) ?? 0) <= 0) return;
  try {
    await ref.read(financeActionsProvider).addRate(value);
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.finRateSaved)));
  } catch (e) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(localizedError(l10n, e))));
  }
}
