/**
 * "Am I taking my medicine?" — scheduled doses vs. what was marked taken / skipped.
 * Pure: the caller loads rows and passes the user's local "now".
 */
import { addDays, daysBetween, isoWeekday, type LocalDate } from '../../core/dates';

export interface ReportMedication {
  id: string;
  name: string;
  dose: string | null;
  times: string[];
  /** ISO weekdays; empty = every day */
  days: number[];
  startDate: LocalDate;
  endDate: LocalDate | null;
  /** archived medicines stop being scheduled after this day */
  stoppedAfter: LocalDate | null;
}

export interface ReportDose {
  medicationId: string;
  date: LocalDate;
  time: string;
  status: 'taken' | 'skipped';
}

export interface MedicationReport {
  from: LocalDate;
  to: LocalDate;
  scheduled: number;
  taken: number;
  skipped: number;
  missed: number;
  /** taken / scheduled, null when nothing was due */
  adherence: number | null;
  /** days where every dose due was taken */
  perfectDays: number;
  medications: {
    id: string;
    name: string;
    dose: string | null;
    scheduled: number;
    taken: number;
    skipped: number;
    missed: number;
    adherence: number | null;
  }[];
  days: { date: LocalDate; scheduled: number; taken: number }[];
  /** which time of day is missed most, e.g. "20:00" — null when nothing was missed */
  mostMissedTime: string | null;
}

export function isDueOn(m: ReportMedication, date: LocalDate): boolean {
  if (daysBetween(m.startDate, date) < 0) return false;
  if (m.endDate && daysBetween(date, m.endDate) < 0) return false;
  if (m.stoppedAfter && daysBetween(date, m.stoppedAfter) < 0) return false;
  return m.days.length === 0 || m.days.includes(isoWeekday(date));
}

/**
 * Doses count once their time has passed: today's evening dose isn't "missed" at noon.
 * [from, to] is inclusive; days after `today` are ignored.
 */
export function buildMedicationReport(
  meds: ReportMedication[],
  doses: ReportDose[],
  range: { from: LocalDate; to: LocalDate },
  now: { today: LocalDate; time: string },
): MedicationReport {
  const logged = new Map(doses.map((d) => [`${d.medicationId}|${d.date}|${d.time}`, d.status]));
  const perMed = new Map(meds.map((m) => [m.id, { scheduled: 0, taken: 0, skipped: 0 }]));
  const missedByTime = new Map<string, number>();
  const days: MedicationReport['days'] = [];
  let perfectDays = 0;

  const last = daysBetween(range.to, now.today) >= 0 ? range.to : now.today;
  for (let date = range.from; daysBetween(date, last) >= 0; date = addDays(date, 1)) {
    let dayScheduled = 0;
    let dayTaken = 0;
    for (const m of meds) {
      if (!isDueOn(m, date)) continue;
      for (const time of m.times) {
        if (date === now.today && time > now.time) continue;
        const status = logged.get(`${m.id}|${date}|${time}`);
        const counts = perMed.get(m.id)!;
        counts.scheduled++;
        dayScheduled++;
        if (status === 'taken') {
          counts.taken++;
          dayTaken++;
        } else if (status === 'skipped') {
          counts.skipped++;
        } else {
          missedByTime.set(time, (missedByTime.get(time) ?? 0) + 1);
        }
      }
    }
    days.push({ date, scheduled: dayScheduled, taken: dayTaken });
    if (dayScheduled > 0 && dayTaken === dayScheduled) perfectDays++;
  }

  const rate = (taken: number, scheduled: number) => (scheduled ? taken / scheduled : null);
  const medications = meds
    .map((m) => {
      const c = perMed.get(m.id)!;
      const missed = c.scheduled - c.taken - c.skipped;
      return { id: m.id, name: m.name, dose: m.dose, ...c, missed, adherence: rate(c.taken, c.scheduled) };
    })
    .filter((m) => m.scheduled > 0);
  const scheduled = medications.reduce((s, m) => s + m.scheduled, 0);
  const taken = medications.reduce((s, m) => s + m.taken, 0);
  const skipped = medications.reduce((s, m) => s + m.skipped, 0);
  const mostMissed = [...missedByTime.entries()].sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0]))[0];

  return {
    from: range.from,
    to: last,
    scheduled,
    taken,
    skipped,
    missed: scheduled - taken - skipped,
    adherence: rate(taken, scheduled),
    perfectDays,
    medications,
    days,
    mostMissedTime: mostMissed?.[0] ?? null,
  };
}
