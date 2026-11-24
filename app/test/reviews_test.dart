import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:growth/core/l10n/locale_controller.dart';
import 'package:growth/core/utils/formatters.dart';
import 'package:growth/features/reviews/insight_text.dart';
import 'package:growth/features/reviews/review_models.dart';
import 'package:growth/l10n/generated/app_localizations.dart';

Map<String, dynamic> metrics({String expense = '4250', int sessions = 2}) => {
      'habits': {
        'averageRate': 0.75,
        'items': [
          {'id': 'a', 'name': 'Read', 'rate': 1},
          {'id': 'b', 'name': 'New', 'rate': null},
        ],
      },
      'tasks': {'due': 10, 'done': 8, 'completionRate': 0.8, 'perfectDays': 3},
      'money': {'currency': 'USD', 'incomeMinor': '0', 'expenseMinor': expense, 'topCategory': 'Food'},
      'gym': {'sessions': sessions, 'workingSets': 18, 'volumeKg': 5400.5},
      'nutrition': {'loggedDays': 4, 'avgKcal': 2100.5, 'avgWaterMl': 1800, 'weightChangeKg': -0.6},
      'journal': {'entries': 5, 'avgMood': 3.8},
    };

void main() {
  final en = Fmt(lookupAppLocalizations(const Locale('en')), 'en', DigitStyle.western);
  final ckb = Fmt(lookupAppLocalizations(const Locale('ckb')), 'ckb', DigitStyle.eastern);

  test('every server insight code becomes a sentence', () {
    final cases = <String, Map<String, Object>>{
      'habit_best': {'name': 'Read', 'pct': 100},
      'habit_struggling': {'name': 'No sugar', 'pct': 30},
      'tasks_up': {'pct': 90, 'points': 30},
      'tasks_down': {'pct': 50, 'points': 20},
      'perfect_days': {'count': 4},
      'spending_up': {'pct': 23},
      'spending_down': {'pct': 10},
      'top_category': {'label': 'Food'},
      'gym_more': {'count': 4, 'previous': 2},
      'gym_missed': {'previous': 3},
      'weight_change': {'kg': -0.6},
      'mood_up': {'mood': 4.2},
      'mood_down': {'mood': 2.5},
    };
    for (final MapEntry(key: code, value: params) in cases.entries) {
      final text = insightText(Insight(code: code, tone: InsightTone.info, params: params), en);
      expect(text, isNotNull, reason: code);
      expect(text, isNot(contains('{')), reason: '$code left a placeholder');
    }
    expect(
        insightText(
            const Insight(code: 'habit_best', tone: InsightTone.good, params: {'name': 'Read', 'pct': 100}), en),
        'Read was your best habit: 100% done');
    expect(insightText(const Insight(code: 'weight_change', tone: InsightTone.info, params: {'kg': -0.6}), en),
        'Your weight trend moved \u2066-0.6\u2069 kg');
  });

  test('insights are localized, digits included', () {
    final text =
        insightText(const Insight(code: 'gym_more', tone: InsightTone.good, params: {'count': 4, 'previous': 2}), ckb);
    expect(text, contains('٤'));
    expect(text, contains('ڕاهێنان'));
  });

  test('signed numbers stay intact inside right-to-left text', () {
    expect(en.signed(5), '\u2066+5\u2069');
    expect(en.signed(-0.6, ' kg'), '\u2066-0.6 kg\u2069');
    expect(ckb.signed(12, '%'), '\u2066+١٢%\u2069');
  });

  test('unknown codes from a newer server are skipped, not crashed on', () {
    expect(insightText(const Insight(code: 'brand_new_rule', tone: InsightTone.info, params: {}), en), isNull);
  });

  test('review JSON parses both periods and insights', () {
    final r = Review.fromJson({
      'current': metrics(),
      'previous': metrics(expense: '10000', sessions: 1),
      'insights': [
        {
          'code': 'gym_more',
          'tone': 'good',
          'params': {'count': 2, 'previous': 1}
        },
      ],
    });
    expect(r.current.habits.first.rate, 1);
    expect(r.current.habits.last.rate, isNull);
    expect(r.previous.expense.amountMinor, BigInt.from(10000));
    expect(r.current.weightChangeKg, -0.6);
    expect(r.insights.single.tone, InsightTone.good);
  });

  test('dashboard JSON parses the Today snapshot', () {
    final d = Dashboard.fromJson({
      'date': '2026-11-24',
      'nutrition': {'kcal': 270, 'targetKcal': 2200, 'remainingKcal': 1930, 'waterMl': 750, 'targetWaterMl': 2500},
      'money': {
        'spent': {'amountMinor': '4250', 'currency': 'USD'},
        'income': {'amountMinor': '0', 'currency': 'USD'},
      },
      'gym': {'nextDay': 'Push', 'trainedToday': false, 'sessionId': null},
    });
    expect(d.remainingKcal, 1930);
    expect(d.spent.amountMinor, BigInt.from(4250));
    expect(d.nextWorkout, 'Push');
  });
}
