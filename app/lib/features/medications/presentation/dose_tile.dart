import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design_system/design_system.dart';
import '../../../core/utils/formatters.dart';
import '../data/medications_repository.dart';
import '../domain/medication.dart';

/// One dose on Today: time, medicine, and one big button. Long-press (or the menu) to skip or undo.
class DoseTile extends ConsumerWidget {
  const DoseTile({super.key, required this.dose});

  final Dose dose;

  Future<void> _set(WidgetRef ref, DoseStatus status) async {
    HapticFeedback.mediumImpact();
    await ref.read(medicationsRepositoryProvider).setDose(dose, status);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final m = dose.medication;
    final late = dose.isLate(DateTime.now());
    final done = dose.status != DoseStatus.pending;

    final tone = context.pastels.pink;
    return GlassCard(
      // still to take: the section's pink; done: plain, so what's left stands out
      color: done ? null : tone.bg,
      padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: done ? c.tealGlass : c.glass, shape: BoxShape.circle),
            alignment: Alignment.center,
            child: const Text('💊', style: TextStyle(fontSize: 22)),
          ),
          Space.gapMd,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  m.name,
                  style: context.text.titleMedium?.copyWith(
                    decoration: done ? TextDecoration.lineThrough : null,
                    color: done ? c.onBgMuted : null,
                  ),
                ),
                Text(
                  [
                    fmt.n(dose.time),
                    if (m.dose != null && m.dose!.isNotEmpty) m.dose!,
                    if (dose.status == DoseStatus.skipped) l10n.doseSkipped,
                    if (late) l10n.doseLate,
                  ].join(' · '),
                  style: context.text.bodySmall?.copyWith(color: late ? c.danger : c.onBgMuted),
                ),
              ],
            ),
          ),
          if (dose.status == DoseStatus.pending)
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: tone.fg, foregroundColor: Colors.white),
              onPressed: () => _set(ref, DoseStatus.taken),
              icon: const Icon(Icons.check_rounded),
              label: Text(l10n.doseTake),
            )
          else
            Icon(
              dose.status == DoseStatus.taken ? Icons.check_circle_rounded : Icons.remove_circle_outline_rounded,
              color: dose.status == DoseStatus.taken ? c.primary : c.onBgMuted,
              size: 30,
            ),
          PopupMenuButton<DoseStatus>(
            icon: Icon(Icons.more_vert_rounded, color: c.onBgMuted),
            onSelected: (s) => _set(ref, s),
            itemBuilder: (_) => [
              if (dose.status != DoseStatus.taken) PopupMenuItem(value: DoseStatus.taken, child: Text(l10n.doseTaken)),
              if (dose.status != DoseStatus.skipped) PopupMenuItem(value: DoseStatus.skipped, child: Text(l10n.doseSkip)),
              if (dose.status != DoseStatus.pending)
                PopupMenuItem(value: DoseStatus.pending, child: Text(l10n.doseNotTaken)),
            ],
          ),
        ],
      ),
    );
  }
}
