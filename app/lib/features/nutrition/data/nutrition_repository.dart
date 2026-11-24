import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/network/api_client.dart';
import '../domain/nutrition_models.dart';

class NutritionRepository {
  NutritionRepository(this._api);

  final ApiClient _api;
  static const _uuid = Uuid();
  static const _base = '/nutrition';

  Future<NutritionDay> day(String date) async =>
      NutritionDay.fromJson(await _api.get<Map<String, dynamic>>('$_base/day', query: {'date': date}));

  Future<List<FoodItem>> foods() async =>
      (await _api.get<List<dynamic>>('$_base/foods')).map((e) => FoodItem.fromJson(e as Map<String, dynamic>)).toList();

  Future<FoodItem> createFood({
    required String name,
    required String serving,
    required double kcal,
    double proteinG = 0,
    double carbsG = 0,
    double fatG = 0,
  }) async =>
      FoodItem.fromJson(await _api.post<Map<String, dynamic>>('$_base/foods', body: {
        'id': _uuid.v7(),
        'name': name,
        'serving': serving,
        'kcal': kcal,
        'proteinG': proteinG,
        'carbsG': carbsG,
        'fatG': fatG,
      }));

  Future<void> logFood({required String date, required Meal meal, required String foodId, required double servings}) =>
      _api.post<void>('$_base/log',
          body: {'id': _uuid.v7(), 'date': date, 'meal': meal.name, 'foodId': foodId, 'servings': servings});

  Future<void> logQuick({required String date, required Meal meal, required String name, required double kcal}) =>
      _api.post<void>('$_base/log', body: {
        'id': _uuid.v7(),
        'date': date,
        'meal': meal.name,
        'servings': 1,
        'quick': {'name': name, 'kcal': kcal},
      });

  Future<void> deleteLog(String id) => _api.delete<void>('$_base/log/$id');

  Future<Targets> targets() async => Targets.fromJson(await _api.get<Map<String, dynamic>>('$_base/targets'));

  Future<void> setTargets(Targets t) => _api.put<void>('$_base/targets', body: t.toJson());

  Future<List<PlanItem>> plan() async =>
      (await _api.get<List<dynamic>>('$_base/plan')).map((e) => PlanItem.fromJson(e as Map<String, dynamic>)).toList();

  Future<void> setPlan(List<PlanItem> items) => _api.put<void>('$_base/plan', body: {
        'items': [for (final i in items) i.toJson()]
      });

  Future<NutritionDay> applyPlan(String date) async =>
      NutritionDay.fromJson(await _api.post<Map<String, dynamic>>('$_base/plan/apply', body: {'date': date}));

  Future<Activity> setActivity(String date, {int? steps, int? activeKcal}) async =>
      Activity.fromJson(await _api.put<Map<String, dynamic>>('$_base/activity/$date', body: {
        if (steps != null) 'steps': steps,
        if (activeKcal != null) 'activeKcal': activeKcal,
      }));

  Future<Activity> addWater(String date, int ml) async =>
      Activity.fromJson(await _api.post<Map<String, dynamic>>('$_base/activity/$date/water', body: {'ml': ml}));

  Future<WeightSeries> weights(String from, String to) async =>
      WeightSeries.fromJson(await _api.get<Map<String, dynamic>>('$_base/weight', query: {'from': from, 'to': to}));

  Future<void> setWeight(String date, double kg) => _api.put<void>('$_base/weight/$date', body: {'weightKg': kg});

  Future<void> deleteWeight(String date) => _api.delete<void>('$_base/weight/$date');
}

final nutritionRepositoryProvider =
    Provider<NutritionRepository>((ref) => NutritionRepository(ref.watch(apiClientProvider)));
