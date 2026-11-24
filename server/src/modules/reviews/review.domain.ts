/**
 * Pure review logic: period ranges, % changes, and the insight rules that turn
 * two periods of numbers into a few plain-language observations.
 * Insights are codes + params — the app words them in the user's language.
 */
import { addDays, addMonths, daysBetween, type LocalDate } from '../../core/dates';

export interface ReviewMetrics {
  habits: { averageRate: number | null; items: { id: string; name: string; rate: number | null }[] };
  tasks: { due: number; done: number; completionRate: number | null; perfectDays: number };
  money: { currency: string; incomeMinor: bigint; expenseMinor: bigint; topCategory: string | null };
  gym: { sessions: number; workingSets: number; volumeKg: number };
  nutrition: { loggedDays: number; avgKcal: number | null; avgWaterMl: number | null; weightChangeKg: number | null };
  journal: { entries: number; avgMood: number | null };
}

export type InsightTone = 'good' | 'warn' | 'info';

export interface Insight {
  code:
    | 'habit_best'
    | 'habit_struggling'
    | 'tasks_up'
    | 'tasks_down'
    | 'perfect_days'
    | 'spending_up'
    | 'spending_down'
    | 'top_category'
    | 'gym_more'
    | 'gym_missed'
    | 'weight_change'
    | 'mood_up'
    | 'mood_down';
  tone: InsightTone;
  params: Record<string, string | number>;
}

export type ReviewPeriod = 'week' | 'month' | 'custom';

/**
 * What to compare against. A week (or month) "so far" is compared with the SAME days of the
 * previous week (month) — Mon–Wed vs last Mon–Wed — so a running period is judged fairly.
 * Custom ranges compare with the equally long range right before.
 */
export function previousRange(from: LocalDate, to: LocalDate, period: ReviewPeriod = 'custom'): { from: LocalDate; to: LocalDate } {
  if (period === 'week') return { from: addDays(from, -7), to: addDays(to, -7) };
  if (period === 'month') return { from: addMonths(from, -1), to: addMonths(to, -1) };
  const length = daysBetween(from, to) + 1;
  return { from: addDays(from, -length), to: addDays(from, -1) };
}

/** Whole-percent change, null when there is no baseline. */
export function pctChange(current: number, previous: number): number | null {
  if (previous === 0) return null;
  return Math.round(((current - previous) / previous) * 100);
}

const pct = (ratio: number) => Math.round(ratio * 100);

/** Rule thresholds — small, named, and in one place. */
const RULES = {
  bestHabit: 0.8,
  strugglingHabit: 0.5,
  taskSwing: 0.1,
  perfectDays: 3,
  spendingSwingPct: 15,
  moodSwing: 0.5,
  weightMinKg: 0.2,
  max: 6,
} as const;

export function buildInsights(cur: ReviewMetrics, prev: ReviewMetrics): Insight[] {
  const out: Insight[] = [];
  const rated = cur.habits.items.filter((h) => h.rate !== null) as { id: string; name: string; rate: number }[];

  const best = [...rated].sort((a, b) => b.rate - a.rate)[0];
  if (best && best.rate >= RULES.bestHabit) out.push({ code: 'habit_best', tone: 'good', params: { name: best.name, pct: pct(best.rate) } });
  const worst = [...rated].sort((a, b) => a.rate - b.rate)[0];
  if (worst && worst !== best && worst.rate < RULES.strugglingHabit) {
    out.push({ code: 'habit_struggling', tone: 'warn', params: { name: worst.name, pct: pct(worst.rate) } });
  }

  const tc = cur.tasks.completionRate;
  const tp = prev.tasks.completionRate;
  if (tc !== null && tp !== null && Math.abs(tc - tp) >= RULES.taskSwing) {
    out.push({ code: tc > tp ? 'tasks_up' : 'tasks_down', tone: tc > tp ? 'good' : 'warn', params: { pct: pct(tc), points: Math.abs(pct(tc) - pct(tp)) } });
  }
  if (cur.tasks.perfectDays >= RULES.perfectDays) out.push({ code: 'perfect_days', tone: 'good', params: { count: cur.tasks.perfectDays } });

  const spend = pctChange(Number(cur.money.expenseMinor), Number(prev.money.expenseMinor));
  if (spend !== null && Math.abs(spend) >= RULES.spendingSwingPct) {
    out.push({ code: spend > 0 ? 'spending_up' : 'spending_down', tone: spend > 0 ? 'warn' : 'good', params: { pct: Math.abs(spend) } });
  }
  if (cur.money.topCategory) out.push({ code: 'top_category', tone: 'info', params: { label: cur.money.topCategory } });

  if (cur.gym.sessions > prev.gym.sessions && cur.gym.sessions > 0) {
    out.push({ code: 'gym_more', tone: 'good', params: { count: cur.gym.sessions, previous: prev.gym.sessions } });
  } else if (cur.gym.sessions === 0 && prev.gym.sessions > 0) {
    out.push({ code: 'gym_missed', tone: 'warn', params: { previous: prev.gym.sessions } });
  }

  const w = cur.nutrition.weightChangeKg;
  if (w !== null && Math.abs(w) >= RULES.weightMinKg) out.push({ code: 'weight_change', tone: 'info', params: { kg: w } });

  const mc = cur.journal.avgMood;
  const mp = prev.journal.avgMood;
  if (mc !== null && mp !== null && Math.abs(mc - mp) >= RULES.moodSwing) {
    out.push({ code: mc > mp ? 'mood_up' : 'mood_down', tone: mc > mp ? 'good' : 'warn', params: { mood: mc } });
  }

  // wins first, then what needs attention, then neutral facts
  const order: Record<InsightTone, number> = { good: 0, warn: 1, info: 2 };
  return out.sort((a, b) => order[a.tone] - order[b.tone]).slice(0, RULES.max);
}

/** RFC 4180 CSV with a UTF-8 BOM so Excel shows Arabic / Kurdish correctly. */
export function toCsv(headers: readonly string[], rows: readonly (readonly (string | number | null | undefined)[])[]): string {
  const cell = (v: string | number | null | undefined) => {
    if (v === null || v === undefined) return '';
    const s = String(v);
    // also neutralize spreadsheet formula injection (=, +, -, @ at the start of text)
    const safe = typeof v === 'string' && /^[=+\-@]/.test(s) ? `'${s}` : s;
    return /[",\r\n]/.test(safe) ? `"${safe.replace(/"/g, '""')}"` : safe;
  };
  return '﻿' + [headers, ...rows].map((r) => r.map(cell).join(',')).join('\r\n') + '\r\n';
}
