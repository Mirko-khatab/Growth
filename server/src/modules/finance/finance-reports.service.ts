import { daysInMonth, dbDateToLocal, localDateOf, localToDbDate, type LocalDate } from '../../core/dates';
import { AppError } from '../../core/errors';
import { newId } from '../../core/ids';
import type { Locale } from '../../core/locale';
import { isCurrency, toMinor, type Currency, type FxPair } from '../../core/money';
import type { EntitlementsService } from '../../entitlements/entitlements.service';
import { assertFeature } from '../../entitlements/resolve';
import type { UsersRepository } from '../users/users.repository';
import { buildReport, netWorth, valueIn, type AmountGroup, type Valuation } from './finance.domain';
import { money, pairOf, snapshotOf, toCategoryDto, toRateDto, toWalletDto } from './finance.dto';
import type { FinanceRepository } from './finance.repository';

/** Overview, reports and budgets — everything that reads money in a display currency. */
export function createFinanceReportsService(deps: {
  repo: FinanceRepository;
  users: UsersRepository;
  entitlements: EntitlementsService;
  now?: () => Date;
}) {
  const { repo, users, entitlements, now = () => new Date() } = deps;

  async function context(userId: string, requested?: Currency) {
    const settings = await users.settings(userId);
    const target = requested ?? (isCurrency(settings.reportingCurrency) ? settings.reportingCurrency : 'USD');
    const rateRow = await repo.rateAt(userId, now());
    return { ...settings, target, rateRow, current: pairOf(rateRow), today: localDateOf(now(), settings.timezone) };
  }

  /** One GROUP BY → report numbers, with category info attached. */
  async function report(
    userId: string,
    opts: { from: LocalDate; to: LocalDate; target: Currency; valuation: Valuation; current: FxPair | null },
    locale: Locale,
  ) {
    const [rows, categories] = await Promise.all([
      repo.amountGroups(userId, localToDbDate(opts.from), localToDbDate(opts.to)),
      repo.listCategories(userId),
    ]);
    const groups: AmountGroup[] = rows.map((r) => ({
      date: dbDateToLocal(r.date),
      type: r.type as 'income' | 'expense',
      categoryId: r.categoryId,
      currency: r.currency,
      amountMinor: r._sum.amountMinor ?? 0n,
      fx: snapshotOf(r),
    }));
    const result = buildReport(groups, opts);
    const byId = new Map(categories.map((c) => [c.id, c]));
    return {
      ...result,
      byCategory: result.byCategory.map((c) => {
        const cat = c.categoryId ? byId.get(c.categoryId) : undefined;
        return {
          category: cat ? toCategoryDto(cat, locale) : null,
          kind: c.kind,
          amount: money(c.amountMinor, opts.target),
          share: c.share,
        };
      }),
    };
  }

  const monthRange = (month: string) => {
    const [y, m] = month.split('-').map(Number) as [number, number];
    return { from: `${month}-01`, to: `${month}-${String(daysInMonth(y, m)).padStart(2, '0')}` };
  };

  return {
    /** Net worth, wallets and this month at a glance — the Money tab's home. */
    async overview(userId: string, currency: Currency | undefined, locale: Locale) {
      const ctx = await context(userId, currency);
      const wallets = await repo.listWallets(userId, false);
      const sums = await repo.sumsByWallet(wallets.map((w) => w.id));
      const balances = wallets.map((w) => ({ wallet: w, balanceMinor: w.initialBalanceMinor + (sums.get(w.id) ?? 0n) }));
      const worth = netWorth(
        balances.map((b) => ({ currency: b.wallet.currency, balanceMinor: b.balanceMinor })),
        ctx.target,
        ctx.current,
      );
      const month = await report(
        userId,
        { from: `${ctx.today.slice(0, 7)}-01`, to: ctx.today, target: ctx.target, valuation: 'historical', current: ctx.current },
        locale,
      );

      return {
        currency: ctx.target,
        rate: ctx.rateRow ? toRateDto(ctx.rateRow) : null,
        netWorth: money(worth.totalMinor, ctx.target),
        wallets: balances.map((b) => {
          const converted = valueIn(b.balanceMinor, b.wallet.currency, ctx.target, ctx.current);
          return { ...toWalletDto(b.wallet, b.balanceMinor), converted: converted === null ? null : money(converted, ctx.target) };
        }),
        month: {
          income: money(month.totals.incomeMinor, ctx.target),
          expense: money(month.totals.expenseMinor, ctx.target),
          net: money(month.totals.netMinor, ctx.target),
          topExpenses: month.byCategory.filter((c) => c.kind === 'expense').slice(0, 5),
        },
        /** > 0 means a rate is needed to show everything in one currency */
        unconverted: worth.unconverted + month.unconverted,
      };
    },

    async report(
      userId: string,
      q: { from: LocalDate; to: LocalDate; currency?: Currency; valuation: Valuation },
      locale: Locale,
    ) {
      const ctx = await context(userId, q.currency);
      const r = await report(userId, { from: q.from, to: q.to, target: ctx.target, valuation: q.valuation, current: ctx.current }, locale);
      return {
        currency: ctx.target,
        valuation: q.valuation,
        from: q.from,
        to: q.to,
        granularity: r.granularity,
        totals: {
          income: money(r.totals.incomeMinor, ctx.target),
          expense: money(r.totals.expenseMinor, ctx.target),
          net: money(r.totals.netMinor, ctx.target),
        },
        byCategory: r.byCategory,
        series: r.series.map((s) => ({ period: s.period, income: money(s.incomeMinor, ctx.target), expense: money(s.expenseMinor, ctx.target) })),
        unconverted: r.unconverted,
      };
    },

    // ─────────── budgets (Pro) ───────────

    async budgets(userId: string, month: string, locale: Locale) {
      assertFeature((await entitlements.forUser(userId)).entitlements, 'finance.budgets');
      const ctx = await context(userId);
      const budgets = await repo.listBudgets(userId);
      if (!budgets.length) return { month, items: [] };

      // spent per category, in each budget's own currency (normally just one)
      const { from, to } = monthRange(month);
      const spentByCurrency = new Map<string, Map<string | null, bigint>>();
      for (const currency of new Set(budgets.map((b) => b.currency))) {
        const r = await report(userId, { from, to, target: currency as Currency, valuation: 'historical', current: ctx.current }, locale);
        spentByCurrency.set(
          currency,
          new Map(r.byCategory.filter((c) => c.kind === 'expense').map((c) => [c.category?.id ?? null, c.amount.amountMinor])),
        );
      }

      return {
        month,
        items: budgets
          .filter((b) => !b.category.deletedAt)
          .map((b) => {
            const spent = spentByCurrency.get(b.currency)?.get(b.categoryId) ?? 0n;
            return {
              category: toCategoryDto(b.category, locale),
              limit: money(b.amountMinor, b.currency),
              spent: money(spent, b.currency),
              ratio: b.amountMinor === 0n ? 0 : Number((spent * 1000n) / b.amountMinor) / 1000,
            };
          })
          .sort((a, b) => b.ratio - a.ratio),
      };
    },

    async setBudget(userId: string, categoryId: string, amount: string, currency: Currency | undefined, locale: Locale) {
      assertFeature((await entitlements.forUser(userId)).entitlements, 'finance.budgets');
      const category = await repo.findCategory(userId, categoryId);
      if (!category) throw AppError.notFound('category');
      if (category.kind !== 'expense') throw AppError.badRequest([{ path: 'categoryId', message: 'Budgets are for expense categories' }]);
      const { target } = await context(userId, currency);
      const row = await repo.upsertBudget({ id: newId(), userId, categoryId, amountMinor: toMinor(amount, target), currency: target });
      return { category: toCategoryDto(row.category, locale), limit: money(row.amountMinor, row.currency) };
    },

    async deleteBudget(userId: string, categoryId: string) {
      await repo.deleteBudget(userId, categoryId);
    },
  };
}

export type FinanceReportsService = ReturnType<typeof createFinanceReportsService>;
