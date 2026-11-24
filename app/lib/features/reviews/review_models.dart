import '../../core/utils/money.dart';

double? _d(Object? v) => (v as num?)?.toDouble();

/// One period's numbers across every module (mirrors server ReviewMetrics).
class ReviewMetrics {
  const ReviewMetrics({
    required this.habitAverage,
    required this.habits,
    required this.taskRate,
    required this.tasksDone,
    required this.tasksDue,
    required this.perfectDays,
    required this.income,
    required this.expense,
    required this.sessions,
    required this.workingSets,
    required this.volumeKg,
    required this.loggedDays,
    required this.avgKcal,
    required this.avgWaterMl,
    required this.weightChangeKg,
    required this.journalEntries,
    required this.avgMood,
  });

  final double? habitAverage;
  final List<({String name, double? rate})> habits;
  final double? taskRate;
  final int tasksDone;
  final int tasksDue;
  final int perfectDays;
  final Money income;
  final Money expense;
  final int sessions;
  final int workingSets;
  final double volumeKg;
  final int loggedDays;
  final double? avgKcal;
  final double? avgWaterMl;
  final double? weightChangeKg;
  final int journalEntries;
  final double? avgMood;

  factory ReviewMetrics.fromJson(Map<String, dynamic> json) {
    final habits = json['habits'] as Map<String, dynamic>;
    final tasks = json['tasks'] as Map<String, dynamic>;
    final money = json['money'] as Map<String, dynamic>;
    final gym = json['gym'] as Map<String, dynamic>;
    final food = json['nutrition'] as Map<String, dynamic>;
    final journal = json['journal'] as Map<String, dynamic>;
    final currency = Currency.fromCode(money['currency'] as String);
    return ReviewMetrics(
      habitAverage: _d(habits['averageRate']),
      habits: (habits['items'] as List<dynamic>).map((e) {
        final m = e as Map<String, dynamic>;
        return (name: m['name'] as String, rate: _d(m['rate']));
      }).toList(),
      taskRate: _d(tasks['completionRate']),
      tasksDone: tasks['done'] as int,
      tasksDue: tasks['due'] as int,
      perfectDays: tasks['perfectDays'] as int,
      income: Money(BigInt.parse(money['incomeMinor'].toString()), currency),
      expense: Money(BigInt.parse(money['expenseMinor'].toString()), currency),
      sessions: gym['sessions'] as int,
      workingSets: gym['workingSets'] as int,
      volumeKg: _d(gym['volumeKg']) ?? 0,
      loggedDays: food['loggedDays'] as int,
      avgKcal: _d(food['avgKcal']),
      avgWaterMl: _d(food['avgWaterMl']),
      weightChangeKg: _d(food['weightChangeKg']),
      journalEntries: journal['entries'] as int,
      avgMood: _d(journal['avgMood']),
    );
  }
}

enum InsightTone { good, warn, info }

class Insight {
  const Insight({required this.code, required this.tone, required this.params});

  final String code;
  final InsightTone tone;
  final Map<String, Object?> params;

  factory Insight.fromJson(Map<String, dynamic> json) => Insight(
        code: json['code'] as String,
        tone: InsightTone.values.byName(json['tone'] as String),
        params: (json['params'] as Map<String, dynamic>),
      );
}

class Review {
  const Review({required this.current, required this.previous, required this.insights});

  final ReviewMetrics current;
  final ReviewMetrics previous;
  final List<Insight> insights;

  factory Review.fromJson(Map<String, dynamic> json) => Review(
        current: ReviewMetrics.fromJson(json['current'] as Map<String, dynamic>),
        previous: ReviewMetrics.fromJson(json['previous'] as Map<String, dynamic>),
        insights: (json['insights'] as List<dynamic>).map((e) => Insight.fromJson(e as Map<String, dynamic>)).toList(),
      );
}

/// The Today snapshot (one request).
class Dashboard {
  const Dashboard({
    required this.remainingKcal,
    required this.targetKcal,
    required this.waterMl,
    required this.targetWaterMl,
    required this.spent,
    required this.nextWorkout,
    required this.trainedToday,
  });

  final int remainingKcal;
  final int targetKcal;
  final int waterMl;
  final int targetWaterMl;
  final Money spent;
  final String? nextWorkout;
  final bool trainedToday;

  factory Dashboard.fromJson(Map<String, dynamic> json) {
    final n = json['nutrition'] as Map<String, dynamic>;
    final money = json['money'] as Map<String, dynamic>;
    final gym = json['gym'] as Map<String, dynamic>;
    return Dashboard(
      remainingKcal: n['remainingKcal'] as int,
      targetKcal: n['targetKcal'] as int,
      waterMl: n['waterMl'] as int,
      targetWaterMl: n['targetWaterMl'] as int,
      spent: Money.fromJson(money['spent'] as Map<String, dynamic>),
      nextWorkout: gym['nextDay'] as String?,
      trainedToday: gym['trainedToday'] as bool,
    );
  }
}

enum ExportType { transactions, habits, workouts, food }
