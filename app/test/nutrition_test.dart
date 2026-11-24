import 'package:flutter_test/flutter_test.dart';
import 'package:growth/features/nutrition/domain/nutrition_models.dart';
import 'package:growth/features/nutrition/presentation/nutrition_labels.dart';

Map<String, dynamic> dayJson() => {
      'date': '2026-11-26',
      'macrosLocked': false,
      'targets': {'kcal': 2000, 'proteinG': 150, 'carbsG': 200, 'fatG': 60, 'waterMl': 3000, 'steps': 10000},
      'totals': {'kcal': 426, 'proteinG': 21.6, 'carbsG': 56.2, 'fatG': 12.1},
      'split': null,
      'remainingKcal': 1874,
      'meals': {
        'breakfast': [
          {
            'id': 'a',
            'meal': 'breakfast',
            'foodId': 's',
            'name': 'Samoon bread',
            'servings': 1,
            'kcal': 270,
            'proteinG': 9,
            'carbsG': 55,
            'fatG': 1.5
          },
          {
            'id': 'b',
            'meal': 'breakfast',
            'foodId': 'e',
            'name': 'Egg',
            'servings': 2,
            'kcal': 156,
            'proteinG': 12.6,
            'carbsG': 1.2,
            'fatG': 10.6
          },
        ],
        'lunch': [],
        'dinner': [],
        'snack': [],
      },
      'activity': {'steps': 4000, 'activeKcal': 300, 'waterMl': 1000},
      'weight': {'date': '2026-11-25', 'weightKg': 88.4},
    };

void main() {
  test('parses a day with meals, activity and the latest weight', () {
    final d = NutritionDay.fromJson(dayJson());
    expect(d.meals[Meal.breakfast], hasLength(2));
    expect(d.meals[Meal.lunch], isEmpty);
    expect(d.weightKg, 88.4);
    expect(d.targets.proteinG, 150);
  });

  test('local edits keep calories remaining consistent', () {
    final d = NutritionDay.fromJson(dayJson());
    final withoutEgg = d.copyWith(meals: {
      for (final e in d.meals.entries) e.key: e.value.where((x) => x.id != 'b').toList(),
    });
    expect(withoutEgg.kcal, 270);
    expect(withoutEgg.remainingKcal, 2000 - 270 + 300);

    final moreActive = d.copyWith(activity: d.activity.copyWith(activeKcal: 500));
    expect(moreActive.remainingKcal, 2000 - 426 + 500);
    expect(moreActive.kcal, 426); // food untouched
  });

  test('picks the likely meal from the time of day', () {
    expect(mealForNow(DateTime(2026, 11, 26, 8)), Meal.breakfast);
    expect(mealForNow(DateTime(2026, 11, 26, 13)), Meal.lunch);
    expect(mealForNow(DateTime(2026, 11, 26, 19)), Meal.dinner);
    expect(mealForNow(DateTime(2026, 11, 26, 23)), Meal.snack);
  });

  test('plan items serialize for the API', () {
    final item = PlanItem(
      meal: Meal.lunch,
      food: const FoodItem(
          id: 'r', name: 'Rice', serving: '1 cup', kcal: 205, proteinG: 4.3, carbsG: 45, fatG: 0.4, custom: false),
      servings: 1.5,
    );
    expect(item.toJson(), {'meal': 'lunch', 'foodId': 'r', 'servings': 1.5});
    expect(item.kcal, 307.5);
  });
}
