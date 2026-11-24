import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/locale_controller.dart';
import '../../../core/utils/dates.dart';
import '../../auth/presentation/auth_controller.dart';
import '../data/nutrition_repository.dart';
import '../domain/nutrition_models.dart';

/// The day shown on the nutrition view.
final nutritionDateProvider = StateProvider<DateTime>((ref) => Dates.dateOnly(DateTime.now()));

/// One day of food + activity. Water taps and deletions apply instantly, then sync.
class NutritionDayController extends AutoDisposeFamilyAsyncNotifier<NutritionDay, String> {
  NutritionRepository get _repo => ref.read(nutritionRepositoryProvider);

  @override
  Future<NutritionDay> build(String date) async {
    await ref.watch(authControllerProvider.future);
    return _repo.day(date);
  }

  Future<void> addWater(int ml) async {
    final before = state.requireValue;
    state = AsyncData(
        before.copyWith(activity: before.activity.copyWith(waterMl: (before.activity.waterMl + ml).clamp(0, 20000))));
    try {
      final activity = await _repo.addWater(arg, ml);
      state = AsyncData(state.requireValue.copyWith(activity: activity));
    } catch (_) {
      state = AsyncData(before);
      rethrow;
    }
  }

  Future<void> setActivity({int? steps, int? activeKcal}) async {
    final activity = await _repo.setActivity(arg, steps: steps, activeKcal: activeKcal);
    state = AsyncData(state.requireValue.copyWith(activity: activity));
  }

  Future<void> deleteEntry(LogEntry entry) async {
    final before = state.requireValue;
    state = AsyncData(before.copyWith(meals: {
      for (final e in before.meals.entries) e.key: e.value.where((x) => x.id != entry.id).toList(),
    }));
    try {
      await _repo.deleteLog(entry.id);
      ref.invalidateSelf(); // refresh macro totals from the server
    } catch (_) {
      state = AsyncData(before);
      rethrow;
    }
  }

  Future<void> applyPlan() async => state = AsyncData(await _repo.applyPlan(arg));
}

final nutritionDayProvider =
    AsyncNotifierProvider.autoDispose.family<NutritionDayController, NutritionDay, String>(NutritionDayController.new);

final foodsProvider = FutureProvider<List<FoodItem>>((ref) async {
  await ref.watch(authControllerProvider.future);
  ref.watch(effectiveLocaleProvider);
  return ref.read(nutritionRepositoryProvider).foods();
});

final mealPlanProvider = FutureProvider.autoDispose<List<PlanItem>>((ref) {
  ref.watch(effectiveLocaleProvider);
  return ref.read(nutritionRepositoryProvider).plan();
});

/// The last 90 days of weigh-ins with the smoothed trend.
final weightSeriesProvider = FutureProvider.autoDispose<WeightSeries>((ref) {
  final today = DateTime.now();
  return ref.read(nutritionRepositoryProvider).weights(Dates.ymd(Dates.addDays(today, -89)), Dates.ymd(today));
});

/// Writes that need more than one view refreshed.
class NutritionActions {
  NutritionActions(this._ref);

  final Ref _ref;

  NutritionRepository get _repo => _ref.read(nutritionRepositoryProvider);

  Future<void> logFood(String date, Meal meal, FoodItem food, double servings) async {
    await _repo.logFood(date: date, meal: meal, foodId: food.id, servings: servings);
    _ref.invalidate(nutritionDayProvider(date));
  }

  Future<void> logQuick(String date, Meal meal, String name, double kcal) async {
    await _repo.logQuick(date: date, meal: meal, name: name, kcal: kcal);
    _ref.invalidate(nutritionDayProvider(date));
  }

  Future<FoodItem> createFood(
      {required String name,
      required String serving,
      required double kcal,
      double proteinG = 0,
      double carbsG = 0,
      double fatG = 0}) async {
    final food = await _repo.createFood(
        name: name, serving: serving, kcal: kcal, proteinG: proteinG, carbsG: carbsG, fatG: fatG);
    _ref.invalidate(foodsProvider);
    return food;
  }

  Future<void> setTargets(Targets t) async {
    await _repo.setTargets(t);
    _ref.invalidate(nutritionDayProvider);
  }

  Future<void> setPlan(List<PlanItem> items) async {
    await _repo.setPlan(items);
    _ref.invalidate(mealPlanProvider);
  }

  Future<void> setWeight(String date, double kg) async {
    await _repo.setWeight(date, kg);
    _ref
      ..invalidate(weightSeriesProvider)
      ..invalidate(nutritionDayProvider);
  }

  Future<void> deleteWeight(String date) async {
    await _repo.deleteWeight(date);
    _ref
      ..invalidate(weightSeriesProvider)
      ..invalidate(nutritionDayProvider);
  }
}

final nutritionActionsProvider = Provider<NutritionActions>(NutritionActions.new);
