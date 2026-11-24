import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:growth/core/l10n/locale_controller.dart';
import 'package:growth/core/utils/formatters.dart';
import 'package:growth/features/gym/domain/gym_models.dart';
import 'package:growth/features/gym/presentation/gym_labels.dart';
import 'package:growth/l10n/generated/app_localizations.dart';

void main() {
  final fmt = Fmt(lookupAppLocalizations(const Locale('en')), 'en', DigitStyle.western);
  const bench = ExerciseInfo(id: 'b', name: 'Bench press', muscle: 'chest', metric: Metric.weight_reps, custom: false);

  test('sets read the way lifters write them, skipping warm-ups', () {
    final sets = [
      const LoggedSet(id: '1', exerciseId: 'b', setIndex: 0, weightKg: 40, reps: 10, isWarmup: true),
      const LoggedSet(id: '2', exerciseId: 'b', setIndex: 1, weightKg: 62.5, reps: 10),
      const LoggedSet(id: '3', exerciseId: 'b', setIndex: 2, weightKg: 62.5, reps: 8),
    ];
    expect(fmt.setsLine(sets), '62.5×10, 62.5×8');
    expect(fmt.setText(const LoggedSet(id: 'p', exerciseId: 'p', setIndex: 0, durationSec: 45)), '45s');
  });

  test('suggestions become plain instructions', () {
    expect(fmt.suggestion(const Suggestion(kind: SuggestionKind.increase, weightKg: 62.5, reps: 8)),
        'Go up to 62.5 kg × 8');
    expect(fmt.suggestion(const Suggestion(kind: SuggestionKind.repeat, weightKg: 60, reps: 10)),
        'Stay at 60 kg, aim for 10 reps');
    expect(fmt.suggestion(const Suggestion(kind: SuggestionKind.first_time, reps: 0)), contains('First time'));
  });

  test('session JSON parses planned exercises with targets, suggestions and sets', () {
    final s = WorkoutSession.fromJson({
      'id': 's',
      'name': 'Push',
      'date': '2026-11-26',
      'startedAt': '2026-11-26T15:00:00.000Z',
      'endedAt': null,
      'stats': {'volumeKg': 1200, 'workingSets': 2},
      'progressionLocked': false,
      'exercises': [
        {
          'exercise': {
            'id': 'b',
            'key': 'bench_press',
            'name': 'Bench press',
            'muscle': 'chest',
            'metric': 'weight_reps',
            'custom': false
          },
          'target': {
            'sets': 3,
            'repMin': 8,
            'repMax': 12,
            'incrementKg': 2.5,
            'restSeconds': 120,
            'notes': null,
            'planned': true
          },
          'suggestion': {'kind': 'increase', 'weightKg': 62.5, 'reps': 8, 'previousKg': 60},
          'previous': {
            'date': '2026-11-22',
            'sets': [
              {'weightKg': 60, 'reps': 12, 'durationSec': null, 'isWarmup': false}
            ]
          },
          'sets': [
            {
              'id': 'x',
              'exerciseId': 'b',
              'setIndex': 0,
              'weightKg': 62.5,
              'reps': 8,
              'isWarmup': false,
              'e1rmKg': 79.17
            }
          ],
        },
      ],
    });
    final e = s.exercises.single;
    expect(e.target.restSeconds, 120);
    expect(e.suggestion!.kind, SuggestionKind.increase);
    expect(e.previous!.sets.single.reps, 12);
    expect(e.sets.single.e1rmKg, 79.17);
    expect(s.isFinished, isFalse);
  });

  test('editing a program works on a deep copy', () {
    final original = Program(name: 'PPL', days: [
      ProgramDay(name: 'Push', exercises: [PlannedExercise(exercise: bench)])
    ]);
    final copy = original.copy()..days.first.exercises.first.sets = 5;
    expect(original.days.first.exercises.first.sets, 3);
    expect(copy.toJson()['days'][0]['exercises'][0], containsPair('sets', 5));
  });
}
