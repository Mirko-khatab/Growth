import { describe, expect, it } from 'vitest';
import { buildMedicationReport, type ReportMedication } from './medication-report';

const med = (over: Partial<ReportMedication> = {}): ReportMedication => ({
  id: 'm1',
  name: 'Aspirin',
  dose: '100 mg',
  times: ['08:00', '20:00'],
  days: [],
  startDate: '2026-11-01',
  endDate: null,
  stoppedAfter: null,
  ...over,
});

describe('medication report', () => {
  it('counts taken / skipped / missed doses and perfect days', () => {
    const r = buildMedicationReport(
      [med()],
      [
        { medicationId: 'm1', date: '2026-11-28', time: '08:00', status: 'taken' },
        { medicationId: 'm1', date: '2026-11-28', time: '20:00', status: 'taken' },
        { medicationId: 'm1', date: '2026-11-29', time: '08:00', status: 'taken' },
        { medicationId: 'm1', date: '2026-11-29', time: '20:00', status: 'skipped' },
        // the 30th: nothing logged
      ],
      { from: '2026-11-28', to: '2026-11-30' },
      { today: '2026-12-05', time: '12:00' },
    );
    expect(r).toMatchObject({ scheduled: 6, taken: 3, skipped: 1, missed: 2, perfectDays: 1, mostMissedTime: '08:00' });
    expect(r.adherence).toBeCloseTo(0.5);
    expect(r.days.map((d) => [d.scheduled, d.taken])).toEqual([
      [2, 2],
      [2, 1],
      [2, 0],
    ]);
  });

  it("doesn't count today's doses that aren't due yet, nor future days", () => {
    const r = buildMedicationReport(
      [med()],
      [{ medicationId: 'm1', date: '2026-12-01', time: '08:00', status: 'taken' }],
      { from: '2026-12-01', to: '2026-12-07' },
      { today: '2026-12-01', time: '12:00' },
    );
    expect(r).toMatchObject({ scheduled: 1, taken: 1, missed: 0, to: '2026-12-01' });
  });

  it('respects weekdays, start / end dates and archiving', () => {
    const r = buildMedicationReport(
      [
        med({ id: 'weekly', times: ['09:00'], days: [1] }), // Mondays
        med({ id: 'course', times: ['09:00'], startDate: '2026-11-25', endDate: '2026-11-26' }),
        med({ id: 'stopped', times: ['09:00'], stoppedAfter: '2026-11-23' }),
      ],
      [],
      { from: '2026-11-23', to: '2026-11-29' },
      { today: '2026-12-10', time: '00:00' },
    );
    const byId = Object.fromEntries(r.medications.map((m) => [m.id, m.scheduled]));
    expect(byId).toEqual({ weekly: 1, course: 2, stopped: 1 });
  });

  it('returns null adherence when nothing was due', () => {
    expect(buildMedicationReport([], [], { from: '2026-11-01', to: '2026-11-02' }, { today: '2026-11-03', time: '00:00' }).adherence).toBeNull();
  });
});
