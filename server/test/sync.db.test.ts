/**
 * Sync against a real MySQL / MariaDB (the logic is mostly queries, so fakes would prove little).
 * Runs only when SYNC_TEST_DATABASE_URL points at a migrated, disposable database:
 *   SYNC_TEST_DATABASE_URL=mysql://root@localhost:3306/growth_synctest npx vitest run test/sync.db.test.ts
 */
import { PrismaClient } from '@prisma/client';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { newId } from '../src/core/ids';
import { SyncBody, type SyncInput } from '../src/modules/sync/sync.schemas';
import { createSyncService } from '../src/modules/sync/sync.service';

const url = process.env.SYNC_TEST_DATABASE_URL;

describe.skipIf(!url)('sync (database)', () => {
  // the describe body is collected even when skipped, so never hand Prisma an undefined url
  const prisma = new PrismaClient({ datasources: { db: { url: url ?? 'mysql://skipped@localhost/none' } } });
  let clock = new Date('2026-12-01T10:00:00Z');
  const tick = (ms = 60_000) => (clock = new Date(clock.getTime() + ms));
  const sync = createSyncService({ prisma, now: () => clock });
  const run = (userId: string, body: unknown) => sync.sync(userId, SyncBody.parse(body) as SyncInput);

  const alice = newId();
  const bob = newId();

  beforeAll(async () => {
    for (const [id, email] of [
      [alice, `alice-${alice}@t.dev`],
      [bob, `bob-${bob}@t.dev`],
    ] as const) {
      await prisma.user.create({ data: { id, email, displayName: 'T', passwordHash: null } });
    }
  });

  afterAll(async () => {
    await prisma.syncTombstone.deleteMany({ where: { userId: { in: [alice, bob] } } });
    await prisma.user.deleteMany({ where: { id: { in: [alice, bob] } } });
    await prisma.$disconnect();
  });

  const habitId = newId();
  const taskId = newId();

  it('a guest upload arrives whole on a second device', async () => {
    const res = await run(alice, {
      cursor: null,
      push: {
        habits: [
          {
            id: habitId,
            kind: 'build',
            name: 'Read',
            schedule: { type: 'weekdays', days: [5, 1, 3] },
            startedAt: '2026-11-20T08:00:00Z',
            costPerDay: { amountMinor: '250', currency: 'USD' },
            reminderTimes: ['08:00'],
          },
        ],
        habitLogs: [{ id: newId(), habitId, date: '2026-11-30', status: 'done' }],
        tasks: [
          { id: taskId, title: 'Doctor', dueDate: '2026-12-08', dueTime: '09:30', recurrence: { type: 'none' } },
        ],
        taskCompletions: [{ id: newId(), taskId, date: '2026-12-08' }],
        journal: [{ id: newId(), date: '2026-11-30', mood: 4, wins: 'shipped' }],
      },
    });
    expect(res.cursor).toBe(clock.toISOString());

    const other = await run(alice, { cursor: null });
    expect(other.changes.habits).toEqual([
      expect.objectContaining({
        id: habitId,
        schedule: { type: 'weekdays', days: [1, 3, 5] },
        costPerDay: { amountMinor: '250', currency: 'USD' },
        reminderTimes: ['08:00'],
        deleted: false,
      }),
    ]);
    expect(other.changes.habitLogs).toEqual([expect.objectContaining({ habitId, date: '2026-11-30', status: 'done' })]);
    expect(other.changes.tasks).toEqual([expect.objectContaining({ id: taskId, dueDate: '2026-12-08', dueTime: '09:30' })]);
    expect(other.changes.taskCompletions).toEqual([expect.objectContaining({ taskId, date: '2026-12-08' })]);
    expect(other.changes.journal).toEqual([expect.objectContaining({ date: '2026-11-30', mood: 4, wins: 'shipped' })]);
    expect(other.changes.deletions).toEqual([]);
  });

  it('two devices logging the same day merge onto one row; deletes travel as tombstones', async () => {
    tick(); // past the cursor overlap, so the habit from the previous test isn't re-sent
    const before = await run(alice, { cursor: null });
    tick();
    await run(alice, { push: { habitLogs: [{ id: newId(), habitId, date: '2026-11-30', status: 'skipped' }] } });
    expect(await prisma.habitLog.count({ where: { habitId } })).toBe(1);
    expect((await prisma.habitLog.findFirst({ where: { habitId } }))!.status).toBe('skipped');

    tick();
    await run(alice, {
      push: {
        habitLogs: [{ id: newId(), habitId, date: '2026-11-30', status: 'done', deleted: true }],
        taskCompletions: [{ id: newId(), taskId, date: '2026-12-08', deleted: true }],
        journal: [{ id: newId(), date: '2026-11-30', deleted: true }],
      },
    });

    const delta = await run(alice, { cursor: before.cursor });
    expect(delta.changes.deletions).toEqual(
      expect.arrayContaining([
        { table: 'habitLogs', key: `${habitId}|2026-11-30` },
        { table: 'taskCompletions', key: `${taskId}|2026-12-08` },
        { table: 'journal', key: '2026-11-30' },
      ]),
    );
    // unchanged rows are not re-sent
    expect(delta.changes.habits).toEqual([]);
  });

  it('soft deletes come down as deleted rows, but not on a first sync', async () => {
    const before = await run(alice, { cursor: null });
    tick();
    const gone = newId();
    await run(alice, { push: { tasks: [{ id: gone, title: 'x' }] } });
    tick();
    await run(alice, { push: { tasks: [{ id: gone, title: 'x', deleted: true }] } });

    const delta = await run(alice, { cursor: before.cursor });
    expect(delta.changes.tasks).toEqual([expect.objectContaining({ id: gone, deleted: true })]);
    const fresh = await run(alice, { cursor: null });
    expect(fresh.changes.tasks.map((t) => t.id)).not.toContain(gone);
  });

  it("never touches another user's rows", async () => {
    await run(bob, {
      push: {
        habits: [{ id: habitId, kind: 'quit', name: 'hijack', startedAt: '2026-01-01T00:00:00Z' }],
        habitLogs: [{ id: newId(), habitId, date: '2026-12-01', status: 'done' }],
        taskCompletions: [{ id: newId(), taskId, date: '2026-12-01' }],
      },
    });
    const habit = await prisma.habit.findUniqueOrThrow({ where: { id: habitId } });
    expect(habit).toMatchObject({ userId: alice, name: 'Read' });
    expect(await prisma.habitLog.count({ where: { habitId, date: new Date('2026-12-01') } })).toBe(0);
    expect(await prisma.taskCompletion.count({ where: { userId: bob } })).toBe(0);
    expect((await run(bob, { cursor: null })).changes.habits).toEqual([]);
  });

  it("drops a relapse reason that belongs to someone else, keeps the user's own", async () => {
    const quitId = newId();
    const mine = newId();
    const theirs = newId();
    await run(bob, { push: { relapseReasons: [{ id: theirs, name: 'bob reason' }] } });
    await run(alice, {
      push: {
        relapseReasons: [{ id: mine, name: 'boredom' }],
        habits: [{ id: quitId, kind: 'quit', name: 'Quit', startedAt: '2026-11-01T00:00:00Z' }],
        relapses: [
          { id: newId(), habitId: quitId, occurredAt: '2026-11-15T22:00:00Z', reasonId: theirs },
          { id: newId(), habitId: quitId, occurredAt: '2026-11-20T22:00:00Z', reasonId: mine, mood: 2 },
        ],
      },
    });
    const rows = await prisma.relapse.findMany({ where: { habitId: quitId }, orderBy: { occurredAt: 'asc' } });
    expect(rows.map((r) => r.reasonId)).toEqual([null, mine]);

    const pulled = await run(alice, { cursor: null });
    expect(pulled.changes.relapseReasons).toEqual(
      expect.arrayContaining([expect.objectContaining({ id: mine, preset: false, name: 'boredom' })]),
    );
    expect(pulled.changes.relapseReasons.map((r) => r.id)).not.toContain(theirs);
  });

  it('preset reasons travel by key, so the bundled presets work without knowing server ids', async () => {
    await prisma.relapseReason.upsert({
      where: { key: 'boredom' },
      create: { id: newId(), key: 'boredom', labels: { en: 'Boredom' }, icon: 'boredom' },
      update: {},
    });
    const quitId = newId();
    const relapseId = newId();
    await run(alice, {
      push: {
        habits: [{ id: quitId, kind: 'quit', name: 'Q', startedAt: '2026-11-01T00:00:00Z' }],
        relapses: [
          { id: relapseId, habitId: quitId, occurredAt: '2026-11-10T20:00:00Z', reasonKey: 'boredom' },
          { id: newId(), habitId: quitId, occurredAt: '2026-11-11T20:00:00Z', reasonKey: 'no-such-key' },
        ],
      },
    });
    const pulled = (await run(alice, { cursor: null })).changes.relapses.filter((r) => r.habitId === quitId);
    expect(pulled.map((r) => [r.reasonKey, r.reasonId])).toEqual([
      ['boredom', null],
      [null, null],
    ]);
  });

  it('medications and doses sync; a dose is unique per day + time; un-taking leaves a tombstone', async () => {
    tick();
    const before = await run(alice, { cursor: null });
    tick();
    const medId = newId();
    await run(alice, {
      push: {
        medications: [
          { id: medId, name: 'Aspirin', dose: '100 mg', times: ['20:00', '08:00'], days: [], startDate: '2026-11-01' },
        ],
        medicationLogs: [
          { id: newId(), medicationId: medId, date: '2026-12-01', time: '08:00', status: 'taken', takenAt: '2026-12-01T05:10:00Z' },
        ],
        tasks: [{ id: newId(), title: 'Pharmacy', dueDate: '2026-12-02', dueTime: '17:00', reminderMinutes: 30 }],
      },
    });
    // another device marks the same dose skipped under a different id → same row
    await run(alice, {
      push: { medicationLogs: [{ id: newId(), medicationId: medId, date: '2026-12-01', time: '08:00', status: 'skipped' }] },
    });
    expect(await prisma.medicationLog.count({ where: { medicationId: medId } })).toBe(1);

    const delta = await run(alice, { cursor: before.cursor });
    expect(delta.changes.medications).toEqual([expect.objectContaining({ id: medId, times: ['08:00', '20:00'], dose: '100 mg' })]);
    expect(delta.changes.medicationLogs).toEqual([expect.objectContaining({ time: '08:00', status: 'skipped' })]);
    expect(delta.changes.tasks).toEqual(expect.arrayContaining([expect.objectContaining({ title: 'Pharmacy', reminderMinutes: 30 })]));

    tick();
    await run(alice, {
      push: { medicationLogs: [{ id: newId(), medicationId: medId, date: '2026-12-01', time: '08:00', status: 'taken', deleted: true }] },
    });
    const after = await run(alice, { cursor: delta.cursor });
    expect(after.changes.deletions).toContainEqual({ table: 'medicationLogs', key: `${medId}|2026-12-01|08:00` });

    // bob can't log doses on alice's medicine
    await run(bob, { push: { medicationLogs: [{ id: newId(), medicationId: medId, date: '2026-12-02', time: '08:00', status: 'taken' }] } });
    expect(await prisma.medicationLog.count({ where: { medicationId: medId } })).toBe(0);
  });

  it('keeps the original archive time when an archived habit is pushed again', async () => {
    const id = newId();
    const base = { id, kind: 'build', name: 'Walk', startedAt: '2026-11-01T00:00:00Z' };
    await run(alice, { push: { habits: [{ ...base, archived: true }] } });
    const first = (await prisma.habit.findUniqueOrThrow({ where: { id } })).archivedAt;
    tick();
    await run(alice, { push: { habits: [{ ...base, name: 'Walk 2', archived: true }] } });
    const again = await prisma.habit.findUniqueOrThrow({ where: { id } });
    expect(again.archivedAt).toEqual(first);
    expect(again.name).toBe('Walk 2');
  });
});
