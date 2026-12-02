import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../core/design_system/design_system.dart';

/// Standard layout for a main tab: large title, scrollable slivers,
/// bottom padding so content clears the floating nav bar, optional pull-to-refresh.
class TabPage extends StatelessWidget {
  const TabPage({super.key, required this.title, required this.slivers, this.actions, this.onRefresh});

  final String title;
  final List<Widget> slivers;
  final List<Widget>? actions;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final scroll = CustomScrollView(
      physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
      slivers: [
        // an empty title means the page brings its own header (Today's greeting)
        if (title.isEmpty && (actions?.isEmpty ?? true))
          SliverToBoxAdapter(child: SizedBox(height: MediaQuery.paddingOf(context).top + Space.lg))
        else
          SliverAppBar(
            pinned: false,
            floating: true,
            backgroundColor: Colors.transparent,
            title: Text(title),
            actions: actions,
          ),
        for (final (i, s) in slivers.indexed)
          SliverPadding(padding: const EdgeInsets.symmetric(horizontal: Space.page), sliver: _entrance(s, i)),
        const SliverToBoxAdapter(child: SizedBox(height: 120)),
      ],
    );
    if (onRefresh == null) return scroll;
    return RefreshIndicator(onRefresh: onRefresh!, color: context.colors.primary, child: scroll);
  }
}

/// The first sections fade and rise in, one after another, the first time a tab is built.
/// Box slivers animate; list slivers are left alone (their items animate themselves).
Widget _entrance(Widget sliver, int index) {
  if (sliver is! SliverToBoxAdapter || sliver.child == null || index > 8) return sliver;
  return SliverToBoxAdapter(
    key: sliver.key,
    child: sliver.child!
        .animate(delay: (45 * index).ms)
        .fadeIn(duration: 380.ms, curve: Curves.easeOut)
        .slideY(begin: 0.06, end: 0, duration: 420.ms, curve: Curves.easeOutCubic),
  );
}

/// Placeholder body for sections that arrive in later phases.
class ComingSoonTab extends StatelessWidget {
  const ComingSoonTab({super.key, required this.title, required this.icon});

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return TabPage(
      title: title,
      slivers: [
        SliverFillRemaining(
          hasScrollBody: false,
          child: EmptyState(icon: icon, title: context.l10n.comingSoon, body: context.l10n.comingSoonBody),
        ),
      ],
    );
  }
}
