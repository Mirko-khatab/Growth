import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:growth/core/local/local_store.dart';
import 'package:growth/core/network/api_client.dart';
import 'package:growth/core/notifications/notification_service.dart';
import 'package:growth/core/notifications/reminder_planner.dart';
import 'package:growth/features/medications/data/medications_repository.dart';
import 'package:growth/features/medications/domain/medication.dart';
import 'package:growth/features/tasks/data/tasks_repository.dart';
import 'package:growth/features/tasks/domain/task.dart';
import 'package:growth/l10n/generated/app_localizations.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

class _NoApi implements ApiClient {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  tzdata.initializeTimeZones();
  final l10n = lookupAppLocalizations(const Locale('en'));
  final utc = tz.getLocation('UTC');

  Future<MedicationsRepository> repo() async =>
      MedicationsRepository(await LocalStore.open(MemoryBackend()), _NoApi(), now: () => DateTime.utc(2026, 12, 1, 8, 5));

  test('a medicine is due on its days, between its start and end', () {
    final m = Medication.fromJson({
      'id': 'm',
      'name': 'Iron',
      'times': ['09:00'],
      'days': [1, 3], // Mon, Wed
      'startDate': '2026-11-30',
      'endDate': '2026-12-09',
    });
    expect(m.isDueOn('2026-11-30'), isTrue); // Monday, first day
    expect(m.isDueOn('2026-12-01'), isFalse); // Tuesday
    expect(m.isDueOn('2026-12-02'), isTrue);
    expect(m.isDueOn('2026-12-14'), isFalse); // after the end
    expect(m.isDueOn('2026-11-23'), isFalse); // before the start
  });

  test('doses of the day in time order; take, skip and undo', () async {
    final r = await repo();
    await r.create(MedicationDraft(name: 'Vitamin D', times: ['20:00'], startDate: '2026-11-01'));
    final aspirin =
        await r.create(MedicationDraft(name: 'Aspirin', dose: '100 mg', times: ['20:00', '08:00'], startDate: '2026-11-01'));
    expect(aspirin.times, ['08:00', '20:00']);

    var doses = r.dosesOn('2026-12-01');
    expect(doses.map((d) => '${d.time} ${d.medication.name}'), ['08:00 Aspirin', '20:00 Aspirin', '20:00 Vitamin D']);
    expect(doses.every((d) => d.status == DoseStatus.pending), isTrue);

    await r.setDose(doses[0], DoseStatus.taken);
    await r.setDose(doses[2], DoseStatus.skipped);
    doses = r.dosesOn('2026-12-01');
    expect(doses.map((d) => d.status), [DoseStatus.taken, DoseStatus.pending, DoseStatus.skipped]);
    expect(doses[0].takenAt, isNotNull);

    await r.setDose(doses[0], DoseStatus.pending);
    expect(r.dosesOn('2026-12-01').first.status, DoseStatus.pending);

    // stopped medicines stop showing up
    await r.archive(aspirin.id);
    expect(r.dosesOn('2026-12-02').map((d) => d.medication.name), ['Vitamin D']);
  });

  test('medicine reminders: only future, not-yet-taken doses, soonest first, capped', () async {
    final r = await repo();
    await r.create(MedicationDraft(name: 'Aspirin', times: ['08:00', '20:00'], startDate: '2026-11-01'));
    final now = tz.TZDateTime(utc, 2026, 12, 1, 12);
    await r.setDose(r.dosesOn('2026-12-01')[1], DoseStatus.taken); // tonight's dose already taken

    final plan = planMedicationReminders(medications: r.list(), dosesOn: r.dosesOn, l10n: l10n, now: now, daysAhead: 3);
    expect(plan.map((p) => p.at.toIso8601String().substring(0, 16)),
        ['2026-12-02T08:00', '2026-12-02T20:00', '2026-12-03T08:00', '2026-12-03T20:00']);
    expect(plan.first.kind, ReminderKind.medication);
    expect(plan.first.title, contains('Aspirin'));
    expect(plan.map((p) => p.id).toSet(), hasLength(4));

    final capped = planMedicationReminders(medications: r.list(), dosesOn: r.dosesOn, l10n: l10n, now: now, max: 2);
    expect(capped, hasLength(2));
  });

  test('task reminders fire the chosen minutes before; done tasks and past times are skipped', () async {
    final store = await LocalStore.open(MemoryBackend());
    final tasks = TasksRepository(store, today: () => '2026-12-01');
    await tasks.create(TaskDraft(title: 'Dentist', dueDate: '2026-12-02', dueTime: '10:00', reminderMinutes: 60));
    await tasks.create(TaskDraft(title: 'No reminder', dueDate: '2026-12-02', dueTime: '11:00'));
    await tasks.create(TaskDraft(title: 'Already past', dueDate: '2026-12-01', dueTime: '09:00', reminderMinutes: 0));
    final done = await tasks.create(TaskDraft(title: 'Done', dueDate: '2026-12-03', dueTime: '09:00', reminderMinutes: 10));
    await tasks.setDone(done.id, '2026-12-03', done: true);
    await tasks.create(TaskDraft(
      title: 'Standup',
      dueDate: '2026-12-01',
      dueTime: '09:30',
      reminderMinutes: 0,
      recurrence: const Recurrence(RecurrenceType.daily),
    ));

    final plan = planTaskReminders(
      upcoming: tasks.withReminders('2026-12-01', '2026-12-03'),
      l10n: l10n,
      now: tz.TZDateTime(utc, 2026, 12, 1, 12),
    );
    expect(plan.map((p) => '${p.title} ${p.at.toIso8601String().substring(5, 16)}'), [
      '📌 Standup 12-02T09:30',
      '📌 Dentist 12-02T09:00',
      '📌 Standup 12-03T09:30',
    ]..sort((a, b) => a.substring(a.length - 11).compareTo(b.substring(b.length - 11))));
    expect(plan.every((p) => p.kind == ReminderKind.task), isTrue);
  });

  test('reminders without a time are dropped from the draft', () {
    expect(TaskDraft(title: 'x', dueDate: '2026-12-01', reminderMinutes: 10).toJson()['reminderMinutes'], isNull);
    expect(TaskDraft(title: 'x', dueDate: '2026-12-01', dueTime: '09:00', reminderMinutes: 10).toJson()['reminderMinutes'], 10);
  });
}
