import { describe, expect, it } from 'vitest';
import { buildRelapseReport, type RelapseRow } from './relapse-report';

const reasons = new Map([
  ['r-bored', { label: 'Boredom', icon: 'boredom' }],
  ['r-sleep', { label: "Couldn't sleep", icon: 'cant_sleep' }],
]);

// Baghdad is UTC+3: 20:00Z → 23:00 local
const row = (iso: string, reasonId: string | null, extra: Partial<RelapseRow> = {}): RelapseRow => ({
  occurredAt: new Date(iso),
  reasonId,
  trigger: null,
  mood: null,
  ...extra,
});

describe('buildRelapseReport', () => {
  const rows = [
    row('2026-11-20T20:00:00Z', 'r-bored', { trigger: 'Instagram notification', mood: 2 }), // Fri 23:00
    row('2026-11-21T20:30:00Z', 'r-bored', { trigger: 'instagram notification ', mood: 3 }), // Sat 23:30
    row('2026-11-27T20:10:00Z', 'r-sleep', { mood: 1 }), // Fri 23:10
    row('2026-10-02T09:00:00Z', null), // Fri 12:00, no reason
  ];
  const report = buildRelapseReport(rows, reasons, 'Asia/Baghdad');

  it('ranks the most common reasons with shares', () => {
    expect(report.total).toBe(4);
    expect(report.topReasons[0]).toEqual({
      reasonId: 'r-bored',
      label: 'Boredom',
      icon: 'boredom',
      count: 2,
      share: 0.5,
    });
    expect(report.topReasons.map((r) => r.reasonId)).toEqual(expect.arrayContaining([null, 'r-sleep']));
  });

  it('builds a local weekday × hour heatmap and finds the peak', () => {
    expect(report.advanced.heatmap[4]![23]).toBe(2); // Friday 23:00 local
    expect(report.advanced.heatmap[5]![23]).toBe(1); // Saturday
    expect(report.advanced.peak).toEqual({ weekday: 5, hour: 23, count: 2 });
    expect(report.advanced.byWeekday[4]).toBe(3);
    expect(report.advanced.byHour[23]).toBe(3);
  });

  it('groups months, triggers (case-insensitive) and mood', () => {
    expect(report.advanced.byMonth).toEqual([
      { month: '2026-10', count: 1 },
      { month: '2026-11', count: 3 },
    ]);
    expect(report.advanced.topTriggers).toEqual([{ text: 'Instagram notification', count: 2 }]);
    expect(report.advanced.averageMood).toBe(2);
  });

  it('handles an empty history', () => {
    const empty = buildRelapseReport([], reasons, 'UTC');
    expect(empty.total).toBe(0);
    expect(empty.topReasons).toEqual([]);
    expect(empty.advanced.peak).toBeNull();
  });
});
