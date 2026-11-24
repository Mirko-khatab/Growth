import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/routes.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/error_messages.dart';
import '../domain/goal.dart';
import 'goals_providers.dart';
import 'widgets/goal_card.dart';

class GoalsScreen extends ConsumerStatefulWidget {
  const GoalsScreen({super.key});

  @override
  ConsumerState<GoalsScreen> createState() => _GoalsScreenState();
}

class _GoalsScreenState extends ConsumerState<GoalsScreen> {
  GoalStatus _status = GoalStatus.active;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final goals = ref.watch(goalsProvider(_status));

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.goalsTitle),
        actions: [
          IconButton.filledTonal(
            tooltip: l10n.goalNew,
            onPressed: () => context.push(Routes.goalNew),
            icon: const Icon(Icons.add_rounded),
          ),
          const SizedBox(width: Space.sm),
        ],
      ),
      body: AmbientBackground(
        child: RefreshIndicator(
          onRefresh: () => ref.refresh(goalsProvider(_status).future),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(Space.page, Space.md, Space.page, Space.xxxl),
            children: [
              SegmentedButton<GoalStatus>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(value: GoalStatus.active, label: Text(l10n.goalsActive)),
                  ButtonSegment(value: GoalStatus.completed, label: Text(l10n.goalsCompleted)),
                ],
                selected: {_status},
                onSelectionChanged: (s) => setState(() => _status = s.first),
              ),
              Space.gapLg,
              ...goals.when<List<Widget>>(
                loading: () => [const Center(child: CircularProgressIndicator())],
                error: (e, _) => [EmptyState(icon: Icons.cloud_off_rounded, title: localizedError(l10n, e), body: '')],
                data: (list) => list.isEmpty
                    ? [
                        EmptyState(
                          icon: Icons.flag_rounded,
                          title: l10n.goalsTitle,
                          body: l10n.goalsEmpty,
                          action: _status == GoalStatus.active
                              ? GradientButton(
                                  label: l10n.goalNew,
                                  icon: Icons.add_rounded,
                                  expand: false,
                                  onPressed: () => context.push(Routes.goalNew),
                                )
                              : null,
                        ),
                      ]
                    : [
                        for (final (i, g) in list.indexed)
                          Padding(
                            padding: const EdgeInsets.only(bottom: Space.md),
                            child: GoalCard(key: ValueKey(g.id), goal: g)
                                .animate(delay: (50 * i).ms)
                                .fadeIn(duration: 300.ms)
                                .slideY(begin: 0.08, end: 0),
                          ),
                      ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
