enum Meal { breakfast, lunch, dinner, snack }

double? _d(Object? v) => (v as num?)?.toDouble();

class FoodItem {
  const FoodItem({
    required this.id,
    required this.name,
    required this.serving,
    required this.kcal,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
    required this.custom,
  });

  final String id;
  final String name;

  /// "1 samoon", "100 g"
  final String serving;
  final double kcal;
  final double proteinG;
  final double carbsG;
  final double fatG;
  final bool custom;

  factory FoodItem.fromJson(Map<String, dynamic> json) => FoodItem(
        id: json['id'] as String,
        name: json['name'] as String,
        serving: json['serving'] as String,
        kcal: _d(json['kcal'])!,
        proteinG: _d(json['proteinG']) ?? 0,
        carbsG: _d(json['carbsG']) ?? 0,
        fatG: _d(json['fatG']) ?? 0,
        custom: json['custom'] as bool,
      );
}

class LogEntry {
  const LogEntry({
    required this.id,
    required this.meal,
    required this.name,
    required this.servings,
    required this.kcal,
    this.proteinG,
    this.carbsG,
    this.fatG,
  });

  final String id;
  final Meal meal;
  final String name;
  final double servings;
  final double kcal;

  /// null on the free plan
  final double? proteinG;
  final double? carbsG;
  final double? fatG;

  factory LogEntry.fromJson(Map<String, dynamic> json) => LogEntry(
        id: json['id'] as String,
        meal: Meal.values.byName(json['meal'] as String),
        name: json['name'] as String,
        servings: _d(json['servings'])!,
        kcal: _d(json['kcal'])!,
        proteinG: _d(json['proteinG']),
        carbsG: _d(json['carbsG']),
        fatG: _d(json['fatG']),
      );
}

class Targets {
  const Targets(
      {required this.kcal, this.proteinG, this.carbsG, this.fatG, required this.waterMl, required this.steps});

  final int kcal;
  final int? proteinG;
  final int? carbsG;
  final int? fatG;
  final int waterMl;
  final int steps;

  factory Targets.fromJson(Map<String, dynamic> json) => Targets(
        kcal: json['kcal'] as int,
        proteinG: json['proteinG'] as int?,
        carbsG: json['carbsG'] as int?,
        fatG: json['fatG'] as int?,
        waterMl: json['waterMl'] as int,
        steps: json['steps'] as int,
      );

  Map<String, dynamic> toJson() =>
      {'kcal': kcal, 'proteinG': proteinG, 'carbsG': carbsG, 'fatG': fatG, 'waterMl': waterMl, 'steps': steps};
}

class Activity {
  const Activity({this.steps = 0, this.activeKcal = 0, this.waterMl = 0});

  final int steps;
  final int activeKcal;
  final int waterMl;

  Activity copyWith({int? steps, int? activeKcal, int? waterMl}) =>
      Activity(steps: steps ?? this.steps, activeKcal: activeKcal ?? this.activeKcal, waterMl: waterMl ?? this.waterMl);

  factory Activity.fromJson(Map<String, dynamic> json) =>
      Activity(steps: json['steps'] as int, activeKcal: json['activeKcal'] as int, waterMl: json['waterMl'] as int);
}

class NutritionDay {
  const NutritionDay({
    required this.date,
    required this.macrosLocked,
    required this.targets,
    required this.kcal,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
    required this.remainingKcal,
    required this.meals,
    required this.activity,
    required this.weightKg,
  });

  final String date;
  final bool macrosLocked;
  final Targets targets;
  final double kcal;
  final double? proteinG;
  final double? carbsG;
  final double? fatG;
  final int remainingKcal;
  final Map<Meal, List<LogEntry>> meals;
  final Activity activity;

  /// latest weigh-in on or before this day
  final double? weightKg;

  /// Local edits (water taps, deletions) without waiting for a refetch.
  NutritionDay copyWith({Activity? activity, Map<Meal, List<LogEntry>>? meals}) {
    final nextMeals = meals ?? this.meals;
    final eaten = meals == null ? kcal : nextMeals.values.expand((e) => e).fold<double>(0, (s, e) => s + e.kcal);
    final nextActivity = activity ?? this.activity;
    return NutritionDay(
      date: date,
      macrosLocked: macrosLocked,
      targets: targets,
      kcal: eaten,
      proteinG: proteinG,
      carbsG: carbsG,
      fatG: fatG,
      remainingKcal: (targets.kcal - eaten + nextActivity.activeKcal).round(),
      meals: nextMeals,
      activity: nextActivity,
      weightKg: weightKg,
    );
  }

  factory NutritionDay.fromJson(Map<String, dynamic> json) {
    final totals = json['totals'] as Map<String, dynamic>;
    final meals = json['meals'] as Map<String, dynamic>;
    return NutritionDay(
      date: json['date'] as String,
      macrosLocked: json['macrosLocked'] as bool,
      targets: Targets.fromJson(json['targets'] as Map<String, dynamic>),
      kcal: _d(totals['kcal'])!,
      proteinG: _d(totals['proteinG']),
      carbsG: _d(totals['carbsG']),
      fatG: _d(totals['fatG']),
      remainingKcal: json['remainingKcal'] as int,
      meals: {
        for (final m in Meal.values)
          m: ((meals[m.name] as List<dynamic>?) ?? const [])
              .map((e) => LogEntry.fromJson(e as Map<String, dynamic>))
              .toList(),
      },
      activity: Activity.fromJson(json['activity'] as Map<String, dynamic>),
      weightKg: _d((json['weight'] as Map<String, dynamic>?)?['weightKg']),
    );
  }
}

class PlanItem {
  PlanItem({required this.meal, required this.food, required this.servings});

  final Meal meal;
  final FoodItem food;
  double servings;

  double get kcal => food.kcal * servings;

  factory PlanItem.fromJson(Map<String, dynamic> json) => PlanItem(
        meal: Meal.values.byName(json['meal'] as String),
        food: FoodItem.fromJson(json['food'] as Map<String, dynamic>),
        servings: _d(json['servings'])!,
      );

  Map<String, dynamic> toJson() => {'meal': meal.name, 'foodId': food.id, 'servings': servings};
}

typedef WeighIn = ({String date, double kg});

class WeightSeries {
  const WeightSeries({required this.points, required this.average, required this.change});

  final List<WeighIn> points;

  /// 7-entry moving average, same dates as [points]
  final List<WeighIn> average;
  final double? change;

  factory WeightSeries.fromJson(Map<String, dynamic> json) {
    List<WeighIn> parse(Object? list) => (list! as List<dynamic>).map((e) {
          final m = e as Map<String, dynamic>;
          return (date: m['date'] as String, kg: _d(m['weightKg'])!);
        }).toList();
    return WeightSeries(points: parse(json['points']), average: parse(json['average']), change: _d(json['change']));
  }
}
