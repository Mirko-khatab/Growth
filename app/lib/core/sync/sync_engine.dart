import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../local/local_store.dart';
import '../network/api_client.dart';
import '../network/api_exception.dart';

enum SyncStatus { idle, syncing, offline, error }

/// Exchanges the daily core with `POST /v1/sync`: push what changed on this phone, pull what changed
/// elsewhere. Safe to call any time (calls during a run are folded into one extra round); failures just
/// leave the rows pending for the next attempt.
class SyncEngine {
  SyncEngine(this._store, this._post);

  final LocalStore _store;

  /// POST /v1/sync (a function so tests can stand in for the server)
  final Future<Map<String, dynamic>> Function(Map<String, dynamic> body) _post;

  static const _cursorKey = 'sync.cursor';
  static const _batch = 500;
  static const _maxRounds = 20;

  final status = ValueNotifier(SyncStatus.idle);
  final lastSynced = ValueNotifier<DateTime?>(null);

  Future<void>? _running;
  bool _again = false;

  Future<void> sync() {
    if (_running != null) {
      _again = true;
      return _running!;
    }
    return _running = _run().whenComplete(() => _running = null);
  }

  Future<void> _run() async {
    status.value = SyncStatus.syncing;
    try {
      for (var round = 0; round < _maxRounds; round++) {
        _again = false;
        await _round();
        if (!_store.hasPending && !_again) break;
      }
      status.value = SyncStatus.idle;
      lastSynced.value = DateTime.now();
    } on ApiException catch (e) {
      status.value = e.code == ApiErrorCode.network ? SyncStatus.offline : SyncStatus.error;
    } catch (e, st) {
      debugPrint('sync failed: $e\n$st');
      status.value = SyncStatus.error;
    }
  }

  Future<void> _round() async {
    final pending = {for (final t in LocalTables.all) t: _store.pending(t, limit: _batch)};
    final body = {
      'cursor': await _store.meta(_cursorKey),
      'push': {
        for (final e in pending.entries)
          if (e.value.isNotEmpty) e.key: [for (final r in e.value) r.data],
      },
    };

    final Map<String, dynamic> res;
    try {
      res = await _post(body);
    } on ApiException catch (e) {
      // A row the server refuses would block syncing forever: drop just those local changes.
      if (e.code == ApiErrorCode.validationFailed && await _dropRejected(pending, e.details)) {
        _again = true;
        return;
      }
      rethrow;
    }

    for (final e in pending.entries) {
      await _store.markPushed(e.key, [for (final r in e.value) (key: r.key, rev: r.rev)]);
    }

    final changes = res['changes'] as Map<String, dynamic>;
    // deletions first: a row can be deleted and re-created within one window
    for (final d in (changes['deletions'] as List<dynamic>? ?? const [])) {
      final m = d as Map<String, dynamic>;
      await _store.applyRemoteDeletion(m['table'] as String, m['key'] as String);
    }
    for (final table in LocalTables.all) {
      for (final row in (changes[table] as List<dynamic>? ?? const [])) {
        await _store.applyRemote(table, row as Map<String, dynamic>);
      }
    }
    await _store.setMeta(_cursorKey, res['cursor'] as String);
  }

  /// Validation details look like `{ path: "push.habits.3.name" }`. Returns true if anything was dropped.
  Future<bool> _dropRejected(
      Map<String, List<({String key, int rev, Map<String, dynamic> data})>> pending, Object? details) async {
    if (details is! List) return false;
    final rejected = <String, Set<int>>{};
    for (final d in details) {
      final path = (d is Map ? d['path'] : null)?.toString().split('.') ?? const [];
      if (path.length < 3 || path[0] != 'push') continue;
      final index = int.tryParse(path[2]);
      if (index != null) rejected.putIfAbsent(path[1], () => {}).add(index);
    }
    if (rejected.isEmpty) return false;
    for (final e in rejected.entries) {
      final rows = pending[e.key] ?? const [];
      final drop = [for (final i in e.value) if (i < rows.length) (key: rows[i].key, rev: rows[i].rev)];
      debugPrint('sync: server rejected ${drop.length} ${e.key} row(s); dropping the local change');
      // marking them pushed clears the local change; the next pull restores the server's version
      await _store.markPushed(e.key, drop);
    }
    return true;
  }

  /// Forget the cursor so the next sync downloads everything (after sign-in to a different account).
  Future<void> reset() => _store.setMeta(_cursorKey, null);
}

final syncEngineProvider = Provider<SyncEngine>((ref) {
  final api = ref.watch(apiClientProvider);
  return SyncEngine(ref.watch(localStoreProvider), (body) => api.post<Map<String, dynamic>>('/sync', body: body));
});
