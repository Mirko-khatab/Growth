import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Tables of the "daily core" that live on the phone and sync with `/v1/sync`.
/// The names match the server's wire tables.
abstract final class LocalTables {
  static const habits = 'habits';
  static const habitLogs = 'habitLogs';
  static const relapses = 'relapses';
  static const relapseReasons = 'relapseReasons';
  static const tasks = 'tasks';
  static const taskCompletions = 'taskCompletions';
  static const journal = 'journal';
  static const medications = 'medications';
  static const medicationLogs = 'medicationLogs';

  static const all = [
    relapseReasons,
    habits,
    habitLogs,
    relapses,
    tasks,
    taskCompletions,
    journal,
    medications,
    medicationLogs,
  ];

  /// The key a row is stored under. Day-unique rows use their natural key, so two devices that
  /// log the same day under different ids still land on one row.
  static String keyOf(String table, Map<String, dynamic> row) => switch (table) {
        habitLogs => '${row['habitId']}|${row['date']}',
        taskCompletions => '${row['taskId']}|${row['date']}',
        journal => row['date'] as String,
        medicationLogs => '${row['medicationId']}|${row['date']}|${row['time']}',
        _ => row['id'] as String,
      };
}

/// One stored row plus its sync bookkeeping.
class StoredRow {
  StoredRow({required this.data, this.dirty = 0, this.known = false});

  /// the wire row (JSON-safe), including `deleted`
  Map<String, dynamic> data;

  /// 0 = in sync; otherwise a revision number that grows with each local change
  int dirty;

  /// the server has seen this row (so a delete must be pushed, not just dropped)
  bool known;

  bool get deleted => data['deleted'] == true;
}

/// Where rows are persisted. SQLite on the phone, memory in tests.
abstract class LocalBackend {
  Future<Map<String, Map<String, StoredRow>>> loadAll();
  Future<void> write(String table, String key, StoredRow row);
  Future<void> remove(String table, String key);
  Future<String?> meta(String key);
  Future<void> setMeta(String key, String? value);
  Future<void> clear();
}

/// The phone's copy of the daily core. Everything is held in memory (it's small: a few thousand rows
/// at most) and written through to the backend, so reads are synchronous and screens stay instant.
class LocalStore {
  LocalStore._(this._backend, this._rows, this._rev);

  static Future<LocalStore> open(LocalBackend backend) async {
    final rows = await backend.loadAll();
    var rev = 0;
    for (final table in rows.values) {
      for (final r in table.values) {
        if (r.dirty > rev) rev = r.dirty;
      }
    }
    return LocalStore._(backend, rows, rev);
  }

  /// meta key: the account the rows belong to (null = a guest's data, which joins the next sign-in)
  static const ownerKey = 'sync.owner';

  final LocalBackend _backend;
  final Map<String, Map<String, StoredRow>> _rows;
  int _rev;
  final _changes = StreamController<String>.broadcast();
  final _localChanges = StreamController<String>.broadcast();

  /// Emits the table name after every change (local or from sync).
  Stream<String> get changes => _changes.stream;

  /// Only edits made on this device — what triggers a sync (rows arriving from a sync must not).
  Stream<String> get localChanges => _localChanges.stream;

  void _changedLocally(String table) {
    _changes.add(table);
    _localChanges.add(table);
  }

  Map<String, StoredRow> _table(String table) => _rows.putIfAbsent(table, () => {});

  /// Live (not deleted) rows of a table.
  Iterable<Map<String, dynamic>> all(String table) =>
      _table(table).values.where((r) => !r.deleted).map((r) => r.data);

  Map<String, dynamic>? get(String table, String key) {
    final r = _table(table)[key];
    return r == null || r.deleted ? null : r.data;
  }

  /// Saves a row changed on this device; it will be pushed on the next sync.
  Future<void> put(String table, Map<String, dynamic> row) async {
    final key = LocalTables.keyOf(table, row);
    final existing = _table(table)[key];
    final stored = StoredRow(data: {...row, 'deleted': false}, dirty: ++_rev, known: existing?.known ?? false);
    // a day-unique row keeps the id the server already knows
    if (existing != null && existing.known) stored.data['id'] = existing.data['id'];
    _table(table)[key] = stored;
    await _backend.write(table, key, stored);
    _changedLocally(table);
  }

  /// Deletes a row on this device. Rows the server never saw simply disappear.
  Future<void> delete(String table, String key) async {
    final existing = _table(table)[key];
    if (existing == null) return;
    if (!existing.known) {
      _table(table).remove(key);
      await _backend.remove(table, key);
    } else {
      existing
        ..data = {...existing.data, 'deleted': true}
        ..dirty = ++_rev;
      await _backend.write(table, key, existing);
    }
    _changedLocally(table);
  }

  // ── sync side ──

  /// Rows waiting to be pushed, with the revision each was captured at.
  List<({String key, int rev, Map<String, dynamic> data})> pending(String table, {int limit = 1000}) => [
        for (final e in _table(table).entries)
          if (e.value.dirty > 0) (key: e.key, rev: e.value.dirty, data: e.value.data),
      ].take(limit).toList();

  bool get hasPending => _rows.values.any((t) => t.values.any((r) => r.dirty > 0));

  /// After a successful push: rows not edited again meanwhile are now in sync.
  Future<void> markPushed(String table, List<({String key, int rev})> pushed) async {
    for (final p in pushed) {
      final r = _table(table)[p.key];
      if (r == null || r.dirty != p.rev) continue;
      if (r.deleted) {
        _table(table).remove(p.key);
        await _backend.remove(table, p.key);
      } else {
        r
          ..dirty = 0
          ..known = true;
        await _backend.write(table, p.key, r);
      }
    }
  }

  /// Applies a row from the server unless this device has an unpushed change to it (that one wins).
  Future<void> applyRemote(String table, Map<String, dynamic> row) async {
    final key = LocalTables.keyOf(table, row);
    final local = _table(table)[key];
    if (local != null && local.dirty > 0) return;
    if (row['deleted'] == true) {
      if (local == null) return;
      _table(table).remove(key);
      await _backend.remove(table, key);
    } else {
      final stored = StoredRow(data: Map<String, dynamic>.from(row), known: true);
      _table(table)[key] = stored;
      await _backend.write(table, key, stored);
    }
    _changes.add(table);
  }

  /// A hard delete that happened on another device.
  Future<void> applyRemoteDeletion(String table, String key) async {
    final local = _table(table)[key];
    if (local == null || local.dirty > 0) return;
    _table(table).remove(key);
    await _backend.remove(table, key);
    _changes.add(table);
  }

  Future<String?> meta(String key) => _backend.meta(key);
  Future<void> setMeta(String key, String? value) => _backend.setMeta(key, value);

  /// Forgets everything (sign-out). The next sign-in downloads the account again.
  Future<void> clear() async {
    _rows.clear();
    await _backend.clear();
    for (final t in LocalTables.all) {
      _changes.add(t);
    }
  }

  bool get isEmpty => _rows.values.every((t) => t.isEmpty);
}

/// Memory-only backend for tests.
class MemoryBackend implements LocalBackend {
  final rows = <String, Map<String, StoredRow>>{};
  final metas = <String, String>{};

  @override
  Future<Map<String, Map<String, StoredRow>>> loadAll() async => {
        for (final e in rows.entries)
          e.key: {
            for (final r in e.value.entries)
              r.key: StoredRow(data: Map.of(r.value.data), dirty: r.value.dirty, known: r.value.known),
          },
      };

  @override
  Future<void> write(String table, String key, StoredRow row) async =>
      rows.putIfAbsent(table, () => {})[key] = StoredRow(data: Map.of(row.data), dirty: row.dirty, known: row.known);

  @override
  Future<void> remove(String table, String key) async => rows[table]?.remove(key);

  @override
  Future<String?> meta(String key) async => metas[key];

  @override
  Future<void> setMeta(String key, String? value) async => value == null ? metas.remove(key) : metas[key] = value;

  @override
  Future<void> clear() async {
    rows.clear();
    metas.clear();
  }
}

/// SQLite backend: one generic table of JSON rows + a key/value meta table.
class SqliteBackend implements LocalBackend {
  SqliteBackend._(this._db);

  final Database _db;

  static Future<SqliteBackend> open() async {
    final path = p.join(await getDatabasesPath(), 'growth_local.db');
    final db = await openDatabase(
      path,
      version: 1,
      onCreate: (db, _) async {
        await db.execute('CREATE TABLE rows (tbl TEXT NOT NULL, k TEXT NOT NULL, data TEXT NOT NULL, '
            'dirty INTEGER NOT NULL DEFAULT 0, known INTEGER NOT NULL DEFAULT 0, PRIMARY KEY (tbl, k))');
        await db.execute('CREATE TABLE meta (k TEXT PRIMARY KEY, v TEXT)');
      },
    );
    return SqliteBackend._(db);
  }

  @override
  Future<Map<String, Map<String, StoredRow>>> loadAll() async {
    final result = <String, Map<String, StoredRow>>{};
    for (final r in await _db.query('rows')) {
      result.putIfAbsent(r['tbl']! as String, () => {})[r['k']! as String] = StoredRow(
        data: jsonDecode(r['data']! as String) as Map<String, dynamic>,
        dirty: r['dirty']! as int,
        known: r['known'] == 1,
      );
    }
    return result;
  }

  @override
  Future<void> write(String table, String key, StoredRow row) => _db.insert(
        'rows',
        {'tbl': table, 'k': key, 'data': jsonEncode(row.data), 'dirty': row.dirty, 'known': row.known ? 1 : 0},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

  @override
  Future<void> remove(String table, String key) => _db.delete('rows', where: 'tbl = ? AND k = ?', whereArgs: [table, key]);

  @override
  Future<String?> meta(String key) async =>
      (await _db.query('meta', where: 'k = ?', whereArgs: [key])).firstOrNull?['v'] as String?;

  @override
  Future<void> setMeta(String key, String? value) => value == null
      ? _db.delete('meta', where: 'k = ?', whereArgs: [key])
      : _db.insert('meta', {'k': key, 'v': value}, conflictAlgorithm: ConflictAlgorithm.replace);

  @override
  Future<void> clear() async {
    await _db.delete('rows');
    await _db.delete('meta');
  }
}

/// Opened in main() before the app starts and injected with an override.
final localStoreProvider = Provider<LocalStore>((ref) => throw UnimplementedError('override in main()'));

/// Bumps whenever [table] changes, so providers that read it recompute.
final localTableProvider = StreamProvider.family<String, String>((ref, table) {
  return ref.watch(localStoreProvider).changes.where((t) => t == table);
});
