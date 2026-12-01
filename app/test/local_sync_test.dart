import 'package:flutter_test/flutter_test.dart';
import 'package:growth/core/local/local_store.dart';
import 'package:growth/core/network/api_client.dart';
import 'package:growth/core/network/api_exception.dart';
import 'package:growth/core/sync/sync_engine.dart';
import 'package:growth/core/utils/local_dates.dart';
import 'package:growth/features/habits/data/habits_repository.dart';
import 'package:growth/features/habits/domain/habit.dart';
import 'package:growth/features/habits/domain/relapse.dart';
import 'package:growth/features/journal/journal.dart';
import 'package:growth/features/tasks/data/tasks_repository.dart';
import 'package:growth/features/tasks/domain/task.dart';

Future<LocalStore> openStore([MemoryBackend? backend]) => LocalStore.open(backend ?? MemoryBackend());

const habitId = '01900000-0000-7000-8000-000000000001';
const taskId = '01900000-0000-7000-8000-000000000002';

void main() {
  group('LocalStore', () {
    test('a row the server never saw just disappears when deleted', () async {
      final store = await openStore();
      await store.put(LocalTables.tasks, {'id': taskId, 'title': 'x'});
      expect(store.pending(LocalTables.tasks), hasLength(1));
      await store.delete(LocalTables.tasks, taskId);
      expect(store.pending(LocalTables.tasks), isEmpty);
      expect(store.hasPending, isFalse);
    });

    test('a known row is deleted by pushing a tombstone, then purged', () async {
      final store = await openStore();
      await store.applyRemote(LocalTables.tasks, {'id': taskId, 'title': 'x', 'deleted': false});
      await store.delete(LocalTables.tasks, taskId);
      final pending = store.pending(LocalTables.tasks);
      expect(pending.single.data['deleted'], isTrue);
      await store.markPushed(LocalTables.tasks, [(key: pending.single.key, rev: pending.single.rev)]);
      expect(store.get(LocalTables.tasks, taskId), isNull);
      expect(store.hasPending, isFalse);
    });

    test('an edit made during a push stays pending; local edits beat incoming rows', () async {
      final store = await openStore();
      await store.put(LocalTables.tasks, {'id': taskId, 'title': 'v1'});
      final snapshot = store.pending(LocalTables.tasks).single;
      await store.put(LocalTables.tasks, {'id': taskId, 'title': 'v2'});
      await store.markPushed(LocalTables.tasks, [(key: snapshot.key, rev: snapshot.rev)]);
      expect(store.hasPending, isTrue);

      await store.applyRemote(LocalTables.tasks, {'id': taskId, 'title': 'from server', 'deleted': false});
      expect(store.get(LocalTables.tasks, taskId)!['title'], 'v2');
    });

    test('day-unique rows are keyed by day and keep the id the server knows', () async {
      final store = await openStore();
      await store.applyRemote(LocalTables.habitLogs,
          {'id': 'server-id', 'habitId': habitId, 'date': '2026-11-30', 'status': 'done', 'deleted': false});
      await store.put(LocalTables.habitLogs, {'id': 'new-id', 'habitId': habitId, 'date': '2026-11-30', 'status': 'skipped'});
      final row = store.get(LocalTables.habitLogs, '$habitId|2026-11-30')!;
      expect(row['id'], 'server-id');
      expect(row['status'], 'skipped');
    });

    test('survives a restart', () async {
      final backend = MemoryBackend();
      final store = await openStore(backend);
      await store.put(LocalTables.journal, {'id': 'j', 'date': '2026-11-30', 'mood': 4});
      final reopened = await openStore(backend);
      expect(reopened.get(LocalTables.journal, '2026-11-30')!['mood'], 4);
      expect(reopened.hasPending, isTrue);
    });

    test('only local edits reach the localChanges stream', () async {
      final store = await openStore();
      final local = <String>[];
      final sub = store.localChanges.listen(local.add);
      await store.applyRemote(LocalTables.tasks, {'id': taskId, 'title': 'x', 'deleted': false});
      await store.put(LocalTables.journal, {'id': 'j', 'date': '2026-11-30'});
      await Future<void>.delayed(Duration.zero);
      expect(local, [LocalTables.journal]);
      await sub.cancel();
    });
  });

  group('SyncEngine', () {
    test('pushes pending rows, applies deletions before rows, stores the cursor', () async {
      final store = await openStore();
      await store.put(LocalTables.tasks, {'id': taskId, 'title': 'mine'});
      await store.applyRemote(LocalTables.taskCompletions, {'id': 'c', 'taskId': taskId, 'date': '2026-11-01', 'deleted': false});
      final sent = <Map<String, dynamic>>[];
      final engine = SyncEngine(store, (body) async {
        sent.add(body);
        return {
          'cursor': 'C1',
          'changes': {
            'deletions': [
              {'table': 'taskCompletions', 'key': '$taskId|2026-11-01'},
            ],
            'journal': [
              {'id': 'j', 'date': '2026-11-29', 'mood': 5, 'deleted': false},
            ],
          },
        };
      });

      await engine.sync();
      expect(sent.single['cursor'], isNull);
      expect((sent.single['push'] as Map)['tasks'], [containsPair('title', 'mine')]);
      expect(store.hasPending, isFalse);
      expect(store.get(LocalTables.taskCompletions, '$taskId|2026-11-01'), isNull);
      expect(store.get(LocalTables.journal, '2026-11-29')!['mood'], 5);
      expect(await store.meta('sync.cursor'), 'C1');
      expect(engine.status.value, SyncStatus.idle);
    });

    test('offline leaves everything pending', () async {
      final store = await openStore();
      await store.put(LocalTables.tasks, {'id': taskId, 'title': 'x'});
      final engine = SyncEngine(store, (_) async => throw const ApiException(ApiErrorCode.network));
      await engine.sync();
      expect(engine.status.value, SyncStatus.offline);
      expect(store.hasPending, isTrue);
    });

    test('a row the server rejects is dropped so the rest can sync', () async {
      final store = await openStore();
      await store.put(LocalTables.tasks, {'id': taskId, 'title': ''});
      var calls = 0;
      final engine = SyncEngine(store, (body) async {
        calls++;
        final tasks = ((body['push'] as Map)['tasks'] as List?) ?? const [];
        if (tasks.isNotEmpty) {
          throw const ApiException(ApiErrorCode.validationFailed, details: [
            {'path': 'push.tasks.0.title'},
          ]);
        }
        return {'cursor': 'C', 'changes': <String, dynamic>{}};
      });
      await engine.sync();
      expect(calls, 2);
      expect(store.hasPending, isFalse);
      expect(engine.status.value, SyncStatus.idle);
    });
  });

  group('local repositories', () {
    test('tasks: day view, overdue one-offs, inbox, completion', () async {
      final store = await openStore();
      final repo = TasksRepository(store, today: () => '2026-12-01');
      final late = await repo.create(TaskDraft(title: 'late', dueDate: '2026-11-28'));
      final daily = await repo.create(TaskDraft(
          title: 'daily', dueDate: '2026-11-01', recurrence: const Recurrence(RecurrenceType.daily)));
      final someday = await repo.create(TaskDraft(title: 'someday'));

      final day = await repo.day('2026-12-01');
      expect(day.map((t) => t.title), containsAll(['late', 'daily']));
      expect(day.firstWhere((t) => t.id == late.id).overdue, isTrue);
      expect((await repo.inbox()).single.id, someday.id);

      await repo.setDone(daily.id, '2026-12-01', done: true);
      expect((await repo.day('2026-12-01')).firstWhere((t) => t.id == daily.id).done, isTrue);
      expect((await repo.day('2026-12-02')).firstWhere((t) => t.id == daily.id).done, isFalse);
      final summary = await repo.summary('2026-12-01', '2026-12-02');
      expect(summary.map((d) => (d.due, d.done)), [(1, 1), (1, 0)]);

      // ticking off from the inbox records it on today and removes it from the inbox
      await repo.setDone(someday.id, '2026-12-01', done: true);
      expect(await repo.inbox(), isEmpty);
    });

    test('habits: check-ins build the streak and celebrate milestones; slips use preset keys', () async {
      final store = await openStore();
      final now = DateTime(2026, 12, 1, 20);
      final repo = HabitsRepository(store, _unusedApi, locale: () => 'ar', now: () => now);
      final read = await repo.create(HabitDraft(kind: HabitKind.build, name: 'Read', startedAt: DateTime(2026, 11, 29, 8)));

      // yesterday first: a 1-day streak; then back-filling the day before makes it 2 (no milestone)
      expect((await repo.setLog(read.id, '2026-11-30', 'done')).celebrate, 1);
      expect((await repo.setLog(read.id, '2026-11-29', 'done')).celebrate, isNull);
      final third = await repo.setLog(read.id, LocalDates.of(now), 'done');
      expect(third.celebrate, 3);
      expect(third.habit.stats.currentStreak, 3);
      expect((await repo.clearLog(read.id, LocalDates.of(now))).stats.currentStreak, 2);

      final quit = await repo.create(HabitDraft(kind: HabitKind.quit, name: 'Quit', startedAt: DateTime(2026, 11, 1, 8)));
      final boredom = (await repo.reasons()).firstWhere((r) => r.key == 'boredom');
      expect(boredom.label, 'الملل');
      final slip = await repo.addRelapse(quit.id, RelapseDraft(occurredAt: DateTime(2026, 11, 20, 22))..reasonId = boredom.id);
      expect(slip.relapse.reason?.key, 'boredom');
      expect(slip.habit.stats.relapseCount, 1);
      final stored = store.all(LocalTables.relapses).single;
      expect((stored['reasonKey'], stored['reasonId']), ('boredom', null));
    });

    test('journal: autosave upserts one entry per day and keeps its id', () async {
      final store = await openStore();
      final repo = JournalRepository(store);
      await repo.save(const JournalEntry(date: '2026-11-30', mood: 3, wins: ' '));
      final id = store.get(LocalTables.journal, '2026-11-30')!['id'];
      await repo.save(const JournalEntry(date: '2026-11-30', mood: 4, wins: 'ran 5k'));
      final row = store.get(LocalTables.journal, '2026-11-30')!;
      expect((row['id'], row['mood'], row['wins']), (id, 4, 'ran 5k'));
      expect((await repo.list('2026-11-01', '2026-11-30')).single.mood, 4);
      expect((await repo.get('2026-11-30'))!.wins, 'ran 5k');
    });
  });
}

/// Habit repository tests never touch the network.
final _unusedApi = _NoApi();

class _NoApi implements ApiClient {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('no network in tests');
}
