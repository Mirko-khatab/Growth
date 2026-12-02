import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../features/auth/presentation/auth_controller.dart';
import '../design_system/design_system.dart';
import '../entitlements/entitlements.dart';
import '../storage/preferences.dart';
import 'ads_service.dart';

/// Free users unlock reports and exports for this long by watching one rewarded video.
/// One video per day (instead of per tap) keeps people coming back, which earns more over time.
const rewardUnlockDuration = Duration(hours: 24);

class RewardUnlockController extends Notifier<DateTime?> {
  static const _key = 'ads.unlockedUntil';

  @override
  DateTime? build() {
    final raw = ref.watch(sharedPreferencesProvider).getString(_key);
    final until = raw == null ? null : DateTime.tryParse(raw);
    return until != null && until.isAfter(DateTime.now()) ? until : null;
  }

  bool get isUnlocked => state != null && state!.isAfter(DateTime.now());

  Future<void> unlock({DateTime? now}) async {
    final until = (now ?? DateTime.now()).add(rewardUnlockDuration);
    await ref.read(sharedPreferencesProvider).setString(_key, until.toIso8601String());
    state = until;
  }
}

final rewardUnlockProvider = NotifierProvider<RewardUnlockController, DateTime?>(RewardUnlockController.new);

/// true for Premium (no ads at all) or while a watched video's unlock lasts.
final reportsUnlockedProvider = Provider<bool>((ref) {
  final pro = ref.watch(entitlementsProvider).valueOrNull?.isPro ?? false;
  final until = ref.watch(rewardUnlockProvider);
  return pro || (until != null && until.isAfter(DateTime.now()));
});

/// Watched by the app root: for signed-in free users, start ads shortly after launch (consent prompt
/// once, then a video preloaded so unlocking is instant). Premium users never load the ads SDK.
/// Guests can't open reports (they need an account), so ads wait until they sign in.
final adsBootstrapProvider = Provider<void>((ref) {
  final signedIn = ref.watch(authControllerProvider.select((a) => a.valueOrNull != null));
  final ent = ref.watch(entitlementsProvider);
  if (!signedIn || !ent.hasValue || ent.requireValue.isPro) return;
  final timer = Timer(const Duration(seconds: 3), () => ref.read(adsServiceProvider).start());
  ref.onDispose(timer.cancel);
});

/// For one-off actions (export): returns true when the user may go ahead.
Future<bool> ensureReportsUnlocked(BuildContext context, WidgetRef ref) async {
  if (ref.read(reportsUnlockedProvider)) return true;
  final ok = await showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _UnlockSheet(),
  );
  return ok ?? false;
}

/// Wraps a report screen: shows the "watch a video / go Premium" card until unlocked.
class RewardGate extends ConsumerWidget {
  const RewardGate({super.key, required this.child, this.fullScreen = false, this.title});

  final Widget child;

  /// a pushed page (gets its own app bar while locked)
  final bool fullScreen;
  final String? title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(reportsUnlockedProvider)) return child;
    if (!fullScreen) return const _UnlockCard(); // inline, inside a page that already scrolls
    return Scaffold(
      appBar: AppBar(title: title == null ? null : Text(title!)),
      body: const AmbientBackground(
        child: Center(child: SingleChildScrollView(padding: EdgeInsets.all(Space.page), child: _UnlockCard())),
      ),
    );
  }
}

class _UnlockSheet extends StatelessWidget {
  const _UnlockSheet();

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(Space.page),
          child: _UnlockCard(onUnlocked: () => Navigator.pop(context, true)),
        ),
      );
}

class _UnlockCard extends ConsumerStatefulWidget {
  const _UnlockCard({this.onUnlocked});

  final VoidCallback? onUnlocked;

  @override
  ConsumerState<_UnlockCard> createState() => _UnlockCardState();
}

class _UnlockCardState extends ConsumerState<_UnlockCard> {
  bool _busy = false;

  Future<void> _watch() async {
    setState(() => _busy = true);
    final outcome = await ref.read(adsServiceProvider).showRewarded();
    if (!mounted) return;
    setState(() => _busy = false);
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    switch (outcome) {
      case RewardOutcome.earned:
        await ref.read(rewardUnlockProvider.notifier).unlock();
        messenger.showSnackBar(SnackBar(content: Text(l10n.adUnlocked)));
        widget.onUnlocked?.call();
      case RewardOutcome.unavailable:
        // no video to show (offline, no fill): never punish the user for that
        await ref.read(rewardUnlockProvider.notifier).unlock();
        messenger.showSnackBar(SnackBar(content: Text(l10n.adUnavailable)));
        widget.onUnlocked?.call();
      case RewardOutcome.notFinished:
        messenger.showSnackBar(SnackBar(content: Text(l10n.adNotFinished)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    return GlassCard(
      padding: const EdgeInsets.all(Space.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('📊', style: TextStyle(fontSize: 48), textAlign: TextAlign.center),
          Space.gapMd,
          Text(l10n.adUnlockTitle, style: context.text.headlineSmall, textAlign: TextAlign.center),
          Space.gapSm,
          Text(l10n.adUnlockBody, style: context.text.bodyMedium?.copyWith(color: c.onBgMuted), textAlign: TextAlign.center),
          Space.gapXl,
          GradientButton(label: l10n.adWatch, icon: Icons.play_circle_fill_rounded, loading: _busy, onPressed: _watch),
          Space.gapSm,
          OutlinedButton.icon(
            onPressed: _busy ? null : () => context.push(Routes.paywall),
            icon: const Icon(Icons.workspace_premium_rounded),
            label: Text(l10n.adGoPremium),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          ),
        ],
      ),
    );
  }
}
