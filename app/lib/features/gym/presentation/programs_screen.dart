import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/routes.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/utils/formatters.dart';
import '../domain/gym_models.dart';
import 'gym_providers.dart';

/// All plans; one is active and drives "today's workout".
class ProgramsScreen extends ConsumerWidget {
  const ProgramsScreen({super.key});

  Future<void> _delete(BuildContext context, WidgetRef ref, Program p) async {
    final l10n = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(l10n.gymDeleteProgram),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.commonCancel)),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.commonDelete)),
        ],
      ),
    );
    if (ok == true) await ref.read(gymActionsProvider).deleteProgram(p.id!);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final programs = ref.watch(programsProvider);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.gymPrograms)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(Routes.gymProgramNew),
        icon: const Icon(Icons.add_rounded),
        label: Text(l10n.gymProgramNew),
      ),
      body: AmbientBackground(
        child: programs.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) => const SizedBox.shrink(),
          data: (list) => list.isEmpty
              ? EmptyState(icon: Icons.list_alt_rounded, title: l10n.gymPrograms, body: l10n.gymNoProgram)
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(Space.page, Space.md, Space.page, 120),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => Space.gapMd,
                  itemBuilder: (context, i) {
                    final p = list[i];
                    return GlassCard(
                      tinted: p.active,
                      onTap: () => context.push(Routes.gymProgramEdit(p.id!)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(child: Text(p.name, style: context.text.titleMedium)),
                              if (p.active)
                                Chip(
                                  avatar: Icon(Icons.check_circle_rounded, size: 16, color: c.primary),
                                  label: Text(l10n.gymActive),
                                  side: BorderSide.none,
                                  visualDensity: VisualDensity.compact,
                                )
                              else
                                TextButton(
                                    onPressed: () => ref.read(gymActionsProvider).activateProgram(p.id!),
                                    child: Text(l10n.gymActivate)),
                              IconButton(
                                  onPressed: () => _delete(context, ref, p),
                                  icon: Icon(Icons.delete_outline, color: c.danger)),
                            ],
                          ),
                          for (final d in p.days)
                            Text(
                              '${d.name} · ${fmt.n(l10n.gymExerciseCount(d.exercises.length))}',
                              style: context.text.bodySmall,
                            ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }
}
