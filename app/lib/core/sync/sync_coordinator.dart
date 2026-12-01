import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/domain/app_user.dart';
import '../../features/auth/presentation/auth_controller.dart';
import '../local/local_store.dart';
import 'sync_engine.dart';

/// Decides when to sync: on sign-in (and email verification), shortly after local edits,
/// when the app comes back to the foreground, and every few minutes while it's open.
/// Also keeps one account's data from leaking into another's on a shared phone.
class SyncCoordinator {
  SyncCoordinator(this._ref) {
    _ref.listen<AsyncValue<AppUser?>>(authControllerProvider, (_, next) => _onUser(next.valueOrNull),
        fireImmediately: true);
    _changes = _store.localChanges.listen((_) => _scheduleSoon());
    _lifecycle = AppLifecycleListener(onResume: _syncIfAllowed);
    _periodic = Timer.periodic(const Duration(minutes: 5), (_) => _syncIfAllowed());
    _ref.onDispose(() {
      _changes.cancel();
      _lifecycle.dispose();
      _periodic.cancel();
      _debounce?.cancel();
    });
  }

  final Ref _ref;
  late final StreamSubscription<String> _changes;
  late final AppLifecycleListener _lifecycle;
  late final Timer _periodic;
  Timer? _debounce;
  AppUser? _user;

  LocalStore get _store => _ref.read(localStoreProvider);
  SyncEngine get _engine => _ref.read(syncEngineProvider);

  bool get _allowed => _user != null && _user!.emailVerified;

  Future<void> _onUser(AppUser? user) async {
    _user = user;
    if (user == null) return;
    final owner = await _store.meta(LocalStore.ownerKey);
    if (owner != user.id) {
      // Data on the phone either belongs to a guest (owner == null: it joins this account)
      // or to a different account (left behind by an expired session: it must not be merged in).
      if (owner != null) await _store.clear();
      await _engine.reset();
      await _store.setMeta(LocalStore.ownerKey, user.id);
    }
    _syncIfAllowed();
  }

  void _scheduleSoon() {
    if (!_allowed) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), _syncIfAllowed);
  }

  void _syncIfAllowed() {
    if (_allowed) unawaited(_engine.sync());
  }
}

/// Watched once by the app root so it lives as long as the app.
final syncCoordinatorProvider = Provider<SyncCoordinator>(SyncCoordinator.new);
