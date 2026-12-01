import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/l10n/locale_controller.dart';
import '../../../core/local/local_store.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/local_dates.dart';
import '../../../core/utils/money.dart';
import '../domain/habit.dart';
import '../domain/habit_logic.dart';
import '../domain/habit_logic.dart' as logic show calendar;
import '../domain/relapse.dart';

typedef CheckInResult = ({Habit habit, int? celebrate});

/// App-wide relapse reasons, bundled so they work offline and for guests. They sync by `key`
/// (the server resolves it), so locally they get a fixed id with this prefix. Mirrors the server presets.
const presetReasonPrefix = 'preset:';
const presetReasons = <({String key, String icon, Map<String, String> labels})>[
  (key: 'boredom', icon: 'boredom', labels: {'en': 'Boredom', 'ar': 'الملل', 'ckb': 'بێزاری'}),
  (key: 'stress', icon: 'stress', labels: {'en': 'Stress', 'ar': 'التوتر', 'ckb': 'فشاری دەروونی'}),
  (key: 'anxiety', icon: 'anxiety', labels: {'en': 'Anxiety', 'ar': 'القلق', 'ckb': 'دڵەڕاوکێ'}),
  (key: 'loneliness', icon: 'loneliness', labels: {'en': 'Loneliness', 'ar': 'الوحدة', 'ckb': 'تەنیایی'}),
  (key: 'sadness', icon: 'sadness', labels: {'en': 'Sadness', 'ar': 'الحزن', 'ckb': 'خەمباری'}),
  (key: 'tired', icon: 'tired', labels: {'en': 'Tiredness', 'ar': 'التعب', 'ckb': 'ماندوویی'}),
  (key: 'cant_sleep', icon: 'cant_sleep', labels: {'en': "Couldn't sleep", 'ar': 'الأرق', 'ckb': 'بێخەوی'}),
  (key: 'notification', icon: 'notification', labels: {'en': 'A notification', 'ar': 'إشعار', 'ckb': 'ئاگادارکردنەوە'}),
  (key: 'social', icon: 'social', labels: {'en': 'Social pressure', 'ar': 'ضغط الأصدقاء', 'ckb': 'فشاری هاوڕێیان'}),
  (key: 'autopilot', icon: 'autopilot', labels: {'en': 'On autopilot', 'ar': 'عادة تلقائية', 'ckb': 'بێئاگایی'}),
  (key: 'reward', icon: 'reward', labels: {'en': 'Treating myself', 'ar': 'مكافأة نفسي', 'ckb': 'خەڵاتکردنی خۆم'}),
  (key: 'other', icon: 'other', labels: {'en': 'Other', 'ar': 'أخرى', 'ckb': 'هی تر'}),
];

/// Habits, check-ins and slips live on the phone and sync in the background.
/// Only the relapse report (server-side analysis) and the quotes need the internet.
class HabitsRepository {
  HabitsRepository(this._store, this._api, {required String Function() locale, DateTime Function()? now})
      : _locale = locale,
        _now = now ?? DateTime.now;

  final LocalStore _store;
  final ApiClient _api;
  final String Function() _locale;
  final DateTime Function() _now;
  static const _uuid = Uuid();

  // ─────────── reading ───────────

  Map<String, String> _logsOf(String habitId) => {
        for (final l in _store.all(LocalTables.habitLogs))
          if (l['habitId'] == habitId) l['date'] as String: l['status'] as String,
      };

  Iterable<Map<String, dynamic>> _relapseRows(String habitId) =>
      _store.all(LocalTables.relapses).where((r) => r['habitId'] == habitId);

  List<DateTime> _relapseTimes(String habitId) =>
      _relapseRows(habitId).map((r) => DateTime.parse(r['occurredAt'] as String)).toList();

  CalendarInput _calendarInput(Map<String, dynamic> row, String today) {
    final startDate = LocalDates.of(DateTime.parse(row['startedAt'] as String));
    if (row['kind'] == 'build') {
      return BuildCalendarInput(Schedule.fromJson(row['schedule'] as Map<String, dynamic>), startDate, today, _logsOf(row['id'] as String));
    }
    final counts = <String, int>{};
    for (final at in _relapseTimes(row['id'] as String)) {
      final d = LocalDates.of(at);
      counts[d] = (counts[d] ?? 0) + 1;
    }
    return QuitCalendarInput(startDate, today, counts);
  }

  Habit _habit(Map<String, dynamic> row) {
    final now = _now();
    final today = LocalDates.of(now);
    final id = row['id'] as String;
    final startedAt = DateTime.parse(row['startedAt'] as String);
    final schedule = Schedule.fromJson(row['schedule'] as Map<String, dynamic>);
    final rate = successRate(_calendarInput(row, today));
    final cost = row['costPerDay'] == null ? null : Money.fromJson(row['costPerDay'] as Map<String, dynamic>);

    final HabitStats stats;
    if (row['kind'] == 'build') {
      final s = buildStreak(schedule: schedule, startDate: LocalDates.of(startedAt), today: today, logs: _logsOf(id));
      stats = HabitStats(
        currentStreak: s.current,
        bestStreak: s.best,
        streakUnit: s.unit,
        todayStatus: s.todayStatus,
        nextMilestone: nextMilestone(s.current),
        successRate30d: rate,
      );
    } else {
      final q = quitStats(startedAt: startedAt, relapses: _relapseTimes(id), now: now);
      final minutes = row['minutesPerDay'] as int?;
      stats = HabitStats(
        currentStreak: q.currentDays,
        bestStreak: q.bestDays,
        streakUnit: 'days',
        todayStatus: q.todayStatus,
        nextMilestone: nextMilestone(q.currentDays),
        successRate30d: rate,
        cleanSince: q.cleanSince.toLocal(),
        totalCleanDays: q.totalCleanDays,
        relapseCount: q.relapseCount,
        savedMoney: cost == null ? null : Money(cost.amountMinor * BigInt.from(q.totalCleanDays), cost.currency),
        savedMinutes: minutes == null ? null : minutes * q.totalCleanDays,
      );
    }

    return Habit(
      id: id,
      kind: row['kind'] == 'quit' ? HabitKind.quit : HabitKind.build,
      name: row['name'] as String,
      icon: row['icon'] as String? ?? 'spark',
      color: row['color'] as String? ?? '#46BEBC',
      schedule: schedule,
      startedAt: startedAt.toLocal(),
      startDate: LocalDates.of(startedAt),
      costPerDay: cost,
      minutesPerDay: row['minutesPerDay'] as int?,
      why: row['why'] as String?,
      reminderTimes: ((row['reminderTimes'] as List<dynamic>?) ?? const []).cast<String>(),
      archived: row['archived'] == true,
      stats: stats,
    );
  }

  Map<String, dynamic> _requireRow(String id) {
    final row = _store.get(LocalTables.habits, id);
    if (row == null) throw StateError('habit not found');
    return row;
  }

  Future<List<Habit>> list({bool archived = false}) async {
    final rows = _store.all(LocalTables.habits).where((r) => (r['archived'] == true) == archived).toList()
      ..sort((a, b) {
        final byOrder = ((a['sortOrder'] as int?) ?? 0) - ((b['sortOrder'] as int?) ?? 0);
        return byOrder != 0 ? byOrder : (a['id'] as String).compareTo(b['id'] as String);
      });
    return rows.map(_habit).toList();
  }

  // ─────────── writing ───────────

  Map<String, dynamic> _row(String id, HabitDraft d, {required String kind, int sortOrder = 0, bool archived = false}) => {
        'id': id,
        'kind': kind,
        'name': d.name.trim(),
        'icon': d.icon,
        'color': d.color,
        'schedule': d.schedule.toJson(),
        'startedAt': d.startedAt.toUtc().toIso8601String(),
        'costPerDay': d.costPerDay == null
            ? null
            : {'amountMinor': d.costPerDay!.amountMinor.toString(), 'currency': d.costPerDay!.currency.code},
        'minutesPerDay': d.minutesPerDay,
        'why': (d.why?.trim().isEmpty ?? true) ? null : d.why!.trim(),
        'reminderTimes': d.reminderTimes,
        'sortOrder': sortOrder,
        'archived': archived,
      };

  Future<Habit> create(HabitDraft draft) async {
    final order = _store.all(LocalTables.habits).fold<int>(0, (m, r) => ((r['sortOrder'] as int?) ?? 0) > m ? r['sortOrder'] as int : m);
    final row = _row(_uuid.v7(), draft, kind: draft.kind.name, sortOrder: order + 1);
    await _store.put(LocalTables.habits, row);
    return _habit(row);
  }

  /// Saves the editor's changes; the kind of a habit never changes.
  Future<Habit> update(String id, HabitDraft draft) async {
    final existing = _requireRow(id);
    final row = _row(id, draft,
        kind: existing['kind'] as String, sortOrder: (existing['sortOrder'] as int?) ?? 0, archived: existing['archived'] == true);
    await _store.put(LocalTables.habits, row);
    return _habit(row);
  }

  Future<void> archive(String id, {bool archived = true}) async =>
      _store.put(LocalTables.habits, {..._requireRow(id), 'archived': archived});

  Future<void> delete(String id) async {
    _requireRow(id);
    await _store.delete(LocalTables.habits, id);
  }

  /// Check-in. Returns the milestone just reached (for the celebration), or null.
  Future<CheckInResult> setLog(String id, String date, String status) async {
    final row = _requireRow(id);
    if (row['kind'] != 'build') throw ArgumentError('Only build habits have check-ins');
    if (LocalDates.daysBetween(date, LocalDates.of(_now())) < 0) throw ArgumentError('Cannot check in on a future day');
    final before = _habit(row).stats.currentStreak;
    await _store.put(LocalTables.habitLogs, {'id': _uuid.v7(), 'habitId': id, 'date': date, 'status': status, 'note': null});
    final habit = _habit(row);
    final after = habit.stats.currentStreak;
    return (habit: habit, celebrate: status == 'done' && after > before && isMilestone(after) ? after : null);
  }

  Future<Habit> clearLog(String id, String date) async {
    final row = _requireRow(id);
    await _store.delete(LocalTables.habitLogs, '$id|$date');
    return _habit(row);
  }

  Future<List<CalendarDay>> calendar(String id, String from, String to) async => [
        for (final d in logic.calendar(_calendarInput(_requireRow(id), LocalDates.of(_now())), from, to))
          CalendarDay(date: d.date, status: d.status, count: d.count),
      ];

  // ─────────── relapses ───────────

  List<RelapseReason> _allReasons() {
    final locale = _locale();
    return [
      for (final p in presetReasons)
        RelapseReason(id: '$presetReasonPrefix${p.key}', key: p.key, label: p.labels[locale] ?? p.labels['en']!, icon: p.icon, custom: false),
      for (final r in _store.all(LocalTables.relapseReasons).toList()
        ..sort((a, b) => ((a['sortOrder'] as int?) ?? 0) - ((b['sortOrder'] as int?) ?? 0)))
        RelapseReason(id: r['id'] as String, key: null, label: r['name'] as String, icon: r['icon'] as String? ?? 'help', custom: true),
    ];
  }

  Relapse _relapse(Map<String, dynamic> r, List<RelapseReason> reasons) {
    final key = r['reasonKey'] as String?;
    final reasonId = key != null ? '$presetReasonPrefix$key' : r['reasonId'] as String?;
    return Relapse(
      id: r['id'] as String,
      occurredAt: DateTime.parse(r['occurredAt'] as String).toLocal(),
      reason: reasonId == null ? null : reasons.where((x) => x.id == reasonId).firstOrNull,
      trigger: r['trigger'] as String?,
      mood: r['mood'] as int?,
      note: r['note'] as String?,
    );
  }

  Future<List<Relapse>> relapses(String id, {int limit = 30}) async {
    final reasons = _allReasons();
    final rows = _relapseRows(id).toList()
      ..sort((a, b) => (b['occurredAt'] as String).compareTo(a['occurredAt'] as String));
    return rows.take(limit).map((r) => _relapse(r, reasons)).toList();
  }

  Future<({Relapse relapse, Habit habit})> addRelapse(String id, RelapseDraft draft) async {
    final habitRow = _requireRow(id);
    final json = draft.toJson();
    final reasonId = draft.reasonId;
    final row = {
      'id': _uuid.v7(),
      'habitId': id,
      'occurredAt': json['occurredAt'],
      'reasonId': reasonId != null && !reasonId.startsWith(presetReasonPrefix) ? reasonId : null,
      'reasonKey': reasonId != null && reasonId.startsWith(presetReasonPrefix) ? reasonId.substring(presetReasonPrefix.length) : null,
      'trigger': json['trigger'],
      'mood': json['mood'],
      'note': json['note'],
    };
    await _store.put(LocalTables.relapses, row);
    return (relapse: _relapse(row, _allReasons()), habit: _habit(habitRow));
  }

  Future<Habit> removeRelapse(String id, String relapseId) async {
    final row = _requireRow(id);
    await _store.delete(LocalTables.relapses, relapseId);
    return _habit(row);
  }

  Future<List<RelapseReason>> reasons() async => _allReasons();

  Future<RelapseReason> addReason(String name) async {
    final row = {'id': _uuid.v7(), 'name': name.trim(), 'icon': 'help', 'sortOrder': _store.all(LocalTables.relapseReasons).length};
    await _store.put(LocalTables.relapseReasons, row);
    return RelapseReason(id: row['id']! as String, key: null, label: row['name']! as String, icon: 'help', custom: true);
  }

  // ─────────── online only ───────────

  /// Server-side analysis of everything synced (needs internet and an account).
  Future<RelapseReport> relapseReport({String? habitId}) async => RelapseReport.fromJson(
        await _api.get<Map<String, dynamic>>('/reports/relapses', query: {if (habitId != null) 'habitId': habitId}),
      );

  Future<List<({String text, String audience})>> quotes() async {
    final data = await _api.get<List<dynamic>>('/motivation/quotes');
    return data.map((e) {
      final m = e as Map<String, dynamic>;
      return (text: m['text'] as String, audience: m['audience'] as String);
    }).toList();
  }
}

final habitsRepositoryProvider = Provider<HabitsRepository>(
  (ref) => HabitsRepository(
    ref.watch(localStoreProvider),
    ref.watch(apiClientProvider),
    locale: () => ref.read(effectiveLocaleProvider).languageCode,
  ),
);
