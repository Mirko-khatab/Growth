import { localDateOf, type LocalDate } from '../../core/dates';
import type { Locale } from '../../core/locale';
import type { Currency } from '../../core/money';
import type { FinanceReportsService } from '../finance/finance-reports.service';
import type { GymService } from '../gym/gym.service';
import type { HabitsService } from '../habits/habits.service';
import type { JournalService } from '../journal/journal.module';
import type { NutritionService } from '../nutrition/nutrition.service';
import type { TasksService } from '../tasks/tasks.service';
import type { UsersRepository } from '../users/users.repository';
import { buildInsights, previousRange, type ReviewMetrics, type ReviewPeriod } from './review.domain';

const avg = (xs: number[]) => (xs.length ? Math.round((xs.reduce((a, b) => a + b, 0) / xs.length) * 10) / 10 : null);

/**
 * Cross-module views built *on top of* the module services (no duplicated business rules):
 * the Today snapshot and the weekly / monthly review.
 */
export function createReviewsService(deps: {
  users: UsersRepository;
  habits: HabitsService;
  tasks: TasksService;
  financeReports: FinanceReportsService;
  gym: GymService;
  nutrition: NutritionService;
  journal: JournalService;
  now?: () => Date;
}) {
  const { users, habits, tasks, financeReports, gym, nutrition, journal, now = () => new Date() } = deps;

  /** Every module's numbers for one period, fetched in parallel. */
  async function metrics(userId: string, from: LocalDate, to: LocalDate, currency: Currency | undefined, locale: Locale) {
    const [rates, taskSummary, money, gymStats, food, weights, entries] = await Promise.all([
      habits.periodRates(userId, from, to),
      tasks.summary(userId, from, to),
      financeReports.report(userId, { from, to, currency, valuation: 'historical' }, locale),
      gym.rangeStats(userId, from, to),
      nutrition.summary(userId, from, to),
      nutrition.weights(userId, from, to),
      journal.list(userId, from, to),
    ]);

    const loggedDays = food.days.filter((d) => d.kcal > 0);
    const waterDays = food.days.filter((d) => d.waterMl > 0);
    const rated = rates.filter((r) => r.rate !== null).map((r) => r.rate!);
    const moods = entries.filter((e) => e.mood !== null).map((e) => e.mood!);
    const topExpense = money.byCategory.find((c) => c.kind === 'expense' && c.category);

    const result: ReviewMetrics = {
      habits: { averageRate: rated.length ? rated.reduce((a, b) => a + b, 0) / rated.length : null, items: rates },
      tasks: {
        due: taskSummary.totalDue,
        done: taskSummary.totalDone,
        completionRate: taskSummary.completionRate,
        perfectDays: taskSummary.perfectDays,
      },
      money: {
        currency: money.currency,
        incomeMinor: money.totals.income.amountMinor,
        expenseMinor: money.totals.expense.amountMinor,
        topCategory: topExpense?.category?.label ?? null,
      },
      gym: gymStats,
      nutrition: {
        loggedDays: loggedDays.length,
        avgKcal: avg(loggedDays.map((d) => d.kcal)),
        avgWaterMl: avg(waterDays.map((d) => d.waterMl)),
        weightChangeKg: weights.change,
      },
      journal: { entries: entries.length, avgMood: avg(moods) },
    };
    return result;
  }

  return {
    /** This period vs the one before, plus insights. Range comes from the app (week start is locale-specific). */
    async review(
      userId: string,
      q: { from: LocalDate; to: LocalDate; period: ReviewPeriod; currency?: Currency },
      locale: Locale,
    ) {
      const { from, to, currency } = q;
      const prev = previousRange(from, to, q.period);
      const [current, previous] = await Promise.all([
        metrics(userId, from, to, currency, locale),
        metrics(userId, prev.from, prev.to, currency, locale),
      ]);
      return { from, to, previousFrom: prev.from, previousTo: prev.to, current, previous, insights: buildInsights(current, previous) };
    },

    /** The Today snapshot: calories & water, money this month, training — one round trip. */
    async dashboard(userId: string, date: LocalDate | undefined, locale: Locale) {
      const { timezone } = await users.settings(userId);
      const day = date ?? localDateOf(now(), timezone);
      const [food, month, training] = await Promise.all([
        nutrition.day(userId, day),
        financeReports.report(userId, { from: `${day.slice(0, 7)}-01`, to: day, valuation: 'historical' }, locale),
        gym.status(userId, day),
      ]);
      return {
        date: day,
        nutrition: {
          kcal: food.totals.kcal,
          targetKcal: food.targets.kcal,
          remainingKcal: food.remainingKcal,
          waterMl: food.activity.waterMl,
          targetWaterMl: food.targets.waterMl,
        },
        money: { spent: month.totals.expense, income: month.totals.income },
        gym: training,
      };
    },
  };
}

export type ReviewsService = ReturnType<typeof createReviewsService>;
