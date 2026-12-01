import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/formatters.dart';
import '../domain/medication.dart';
import 'medication_editor_sheet.dart';
import 'medications_providers.dart';

/// All medicines: what's active, what's stopped, and a way to add one.
class MedicationsScreen extends ConsumerWidget {
  const MedicationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final active = ref.watch(medicationsProvider);
    final stopped = ref.watch(archivedMedicationsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.medsTitle),
        actions: [
          IconButton(
            tooltip: l10n.medReport,
            onPressed: () => context.push(Routes.medicationReport),
            icon: const Icon(Icons.insights_rounded),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showMedicationEditor(context),
        icon: const Icon(Icons.add_rounded),
        label: Text(l10n.addMedicine),
      ),
      body: AmbientBackground(
        child: active.isEmpty && stopped.isEmpty
            ? EmptyState(
                icon: Icons.medication_rounded,
                title: l10n.medsEmpty,
                body: l10n.medsEmptyBody,
                action: GradientButton(
                  label: l10n.addMedicine,
                  icon: Icons.add_rounded,
                  expand: false,
                  onPressed: () => showMedicationEditor(context),
                ),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(Space.page, Space.md, Space.page, 120),
                children: [
                  for (final m in active) ...[_MedicationCard(medication: m), Space.gapMd],
                  if (stopped.isNotEmpty) ...[
                    SectionHeader(title: l10n.medStopped),
                    for (final m in stopped) ...[_MedicationCard(medication: m), Space.gapMd],
                  ],
                ],
              ),
      ),
    );
  }
}

class _MedicationCard extends ConsumerWidget {
  const _MedicationCard({required this.medication});

  final Medication medication;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.colors;
    final fmt = ref.fmt(context);
    final m = medication;
    final days = m.days.isEmpty ? l10n.medEveryDay : m.days.map(l10n.weekdayName).join(', ');

    return Opacity(
      opacity: m.archived ? 0.6 : 1,
      child: GlassCard(
        onTap: () => showMedicationEditor(context, medication: m),
        child: Row(
          children: [
            const Text('💊', style: TextStyle(fontSize: 28)),
            Space.gapMd,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(m.label, style: context.text.titleMedium),
                  Space.gapXs,
                  Wrap(
                    spacing: Space.xs,
                    runSpacing: Space.xs,
                    children: [
                      for (final t in m.times)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: 2),
                          decoration: BoxDecoration(color: c.tealGlass, borderRadius: Radii.brPill),
                          child: Text(fmt.n(t), style: context.text.labelMedium?.copyWith(color: c.primary)),
                        ),
                    ],
                  ),
                  Space.gapXs,
                  Text(
                    m.endDate == null ? days : '$days · ${l10n.medEnd} ${fmt.n(l10n.dayMonth(Dates.parseYmd(m.endDate!)))}',
                    style: context.text.bodySmall?.copyWith(color: c.onBgMuted),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: c.onBgMuted),
          ],
        ),
      ),
    );
  }
}
