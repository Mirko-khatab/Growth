import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design_system/design_system.dart';
import '../../core/entitlements/entitlement_gate.dart';
import '../../core/entitlements/entitlements.dart';
import '../../core/l10n/error_messages.dart';
import 'review_models.dart';
import 'reviews_data.dart';

/// Pick what to export (Pro); the CSV opens in the system share sheet.
Future<void> showExportSheet(BuildContext context) => showFrostedSheet(context, const _ExportSheet());

class _ExportSheet extends ConsumerStatefulWidget {
  const _ExportSheet();

  @override
  ConsumerState<_ExportSheet> createState() => _ExportSheetState();
}

class _ExportSheetState extends ConsumerState<_ExportSheet> {
  ExportType? _busy;

  Future<void> _export(ExportType type) async {
    setState(() => _busy = type);
    try {
      await ref.read(reviewsRepositoryProvider).exportAndShare(type);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(localizedError(context.l10n, e))));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final options = [
      (ExportType.transactions, l10n.exportTransactions, Icons.receipt_long_rounded),
      (ExportType.habits, l10n.exportHabits, Icons.local_fire_department_rounded),
      (ExportType.workouts, l10n.exportWorkouts, Icons.fitness_center_rounded),
      (ExportType.food, l10n.exportFood, Icons.restaurant_rounded),
    ];

    return FrostedSheet(
      title: l10n.exportTitle,
      children: [
        Text(l10n.exportBody, style: context.text.bodyMedium?.copyWith(color: c.onBgMuted)),
        Space.gapLg,
        EntitlementGate(
          feature: Feature.exportData,
          child: Column(
            children: [
              for (final (type, label, icon) in options)
                ListTile(
                  leading: Icon(icon, color: c.primary),
                  title: Text(label),
                  trailing: _busy == type
                      ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.ios_share_rounded),
                  onTap: _busy == null ? () => _export(type) : null,
                ),
            ],
          ),
        ),
      ],
    );
  }
}
