import { localDateOf, localWeekdayHour } from '../../core/dates';

export interface RelapseRow {
  occurredAt: Date;
  reasonId: string | null;
  trigger: string | null;
  mood: number | null;
}

export interface ReasonInfo {
  label: string;
  icon: string;
}

export interface ReasonCount {
  reasonId: string | null;
  label: string | null;
  icon: string | null;
  count: number;
  /** 0..1 of all relapses */
  share: number;
}

export interface RelapseReport {
  total: number;
  topReasons: ReasonCount[];
  advanced: {
    /** [weekday 0=Mon..6=Sun][hour 0..23] */
    heatmap: number[][];
    byWeekday: number[];
    byHour: number[];
    byMonth: { month: string; count: number }[];
    topTriggers: { text: string; count: number }[];
    averageMood: number | null;
    /** the single riskiest hour window, e.g. { weekday: 5, hour: 23 } */
    peak: { weekday: number; hour: number; count: number } | null;
  };
}

/** Aggregates relapses into "why" and "when" — pure, so it is trivially testable. */
export function buildRelapseReport(
  rows: readonly RelapseRow[],
  reasons: ReadonlyMap<string, ReasonInfo>,
  timeZone: string,
): RelapseReport {
  const total = rows.length;

  const reasonCounts = new Map<string | null, number>();
  const heatmap = Array.from({ length: 7 }, () => new Array<number>(24).fill(0));
  const months = new Map<string, number>();
  const triggers = new Map<string, { text: string; count: number }>();
  let moodSum = 0;
  let moodCount = 0;

  for (const r of rows) {
    const reasonKey = r.reasonId && reasons.has(r.reasonId) ? r.reasonId : null;
    reasonCounts.set(reasonKey, (reasonCounts.get(reasonKey) ?? 0) + 1);

    const { weekday, hour } = localWeekdayHour(r.occurredAt, timeZone);
    heatmap[weekday - 1]![hour]!++;

    const month = localDateOf(r.occurredAt, timeZone).slice(0, 7);
    months.set(month, (months.get(month) ?? 0) + 1);

    const text = r.trigger?.trim();
    if (text) {
      const norm = text.toLocaleLowerCase();
      const entry = triggers.get(norm) ?? { text, count: 0 };
      entry.count++;
      triggers.set(norm, entry);
    }
    if (r.mood !== null) {
      moodSum += r.mood;
      moodCount++;
    }
  }

  const topReasons = [...reasonCounts.entries()]
    .map(([reasonId, count]) => {
      const info = reasonId ? reasons.get(reasonId) : undefined;
      return { reasonId, label: info?.label ?? null, icon: info?.icon ?? null, count, share: count / total };
    })
    .sort((a, b) => b.count - a.count);

  let peak: RelapseReport['advanced']['peak'] = null;
  heatmap.forEach((hours, w) =>
    hours.forEach((count, hour) => {
      if (count > 0 && (!peak || count > peak.count)) peak = { weekday: w + 1, hour, count };
    }),
  );

  return {
    total,
    topReasons,
    advanced: {
      heatmap,
      byWeekday: heatmap.map((hours) => hours.reduce((a, b) => a + b, 0)),
      byHour: Array.from({ length: 24 }, (_, h) => heatmap.reduce((sum, hours) => sum + hours[h]!, 0)),
      byMonth: [...months.entries()].sort(([a], [b]) => a.localeCompare(b)).map(([month, count]) => ({ month, count })),
      topTriggers: [...triggers.values()].sort((a, b) => b.count - a.count).slice(0, 5),
      averageMood: moodCount ? Math.round((moodSum / moodCount) * 10) / 10 : null,
      peak,
    },
  };
}
