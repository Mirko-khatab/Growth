import 'package:material_ui/material_ui.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../domain/nutrition_models.dart';

extension NutritionLabels on AppLocalizations {
  String meal(Meal m) => switch (m) {
        Meal.breakfast => mealBreakfast,
        Meal.lunch => mealLunch,
        Meal.dinner => mealDinner,
        Meal.snack => mealSnack,
      };
}

IconData mealIcon(Meal m) => switch (m) {
      Meal.breakfast => Icons.free_breakfast_rounded,
      Meal.lunch => Icons.lunch_dining_rounded,
      Meal.dinner => Icons.dinner_dining_rounded,
      Meal.snack => Icons.cookie_rounded,
    };

/// The meal you're most likely logging right now — pre-selected in the food picker.
Meal mealForNow([DateTime? now]) {
  final h = (now ?? DateTime.now()).hour;
  if (h < 11) return Meal.breakfast;
  if (h < 16) return Meal.lunch;
  if (h < 21) return Meal.dinner;
  return Meal.snack;
}
