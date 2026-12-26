import assert from 'node:assert/strict';
import { afterEach, beforeEach, test } from 'node:test';

import { Client, StreamableHTTPClientTransport } from '@modelcontextprotocol/client';
import { StdioClientTransport } from '@modelcontextprotocol/client/stdio';
import { createMcpHandler } from '@modelcontextprotocol/server';

import { createDemoMailbox } from '../src/demo.js';
import { PairingLost } from '../src/mailbox.js';
import { createServer, createTools } from '../src/tools.js';

// Podne u Beogradu, 10. mart.
let now;
let mailbox;
let client;
let handler;

async function connectClient(connect, options = { versionNegotiation: { mode: 'auto' } }) {
  const tools = createTools({ connect, now: () => now });
  handler = createMcpHandler(() => createServer({ tools }));
  client = new Client({ name: 'probni-agent', version: '1.0.0' }, options);
  await client.connect(
    new StreamableHTTPClientTransport(new URL('http://test.local/mcp'), {
      fetch: (url, init) => handler.fetch(new Request(url, init)),
    }),
  );
}

async function use(name, input = {}) {
  const result = await client.callTool({ name, arguments: input });
  const { text } = result.content[0];
  return result.isError ? { error: text } : JSON.parse(text);
}

const chicken = { name: 'Piletina', kcal: 400, protein_g: 50, carbs_g: 10, fat_g: 12 };

beforeEach(async () => {
  now = new Date('2026-03-10T11:00:00Z');
  mailbox = createDemoMailbox({ now });
  await connectClient(async () => mailbox);
});

afterEach(async () => {
  await client.close();
  await handler.close();
});

test('šest alata, a samo čitanje je označeno kao bezbedno', async () => {
  const { tools } = await client.listTools();
  assert.deepEqual(
    tools.map((tool) => [tool.name, tool.annotations.readOnlyHint]),
    [
      ['get_day', true],
      ['get_history', true],
      ['log_meal', false],
      ['update_meal', false],
      ['delete_meal', false],
      ['log_sets', false],
    ],
  );
  assert.match(client.getInstructions(), /get_day/);
});

test('dan nosi obroke, zbir, ostatak, trening, beleške i starost podataka', async () => {
  now = new Date(now.getTime() + 25 * 60_000);
  const day = await use('get_day');
  assert.equal(day.date, '2026-03-10');
  assert.deepEqual(day.totals, { kcal: 310, protein_g: 32, carbs_g: 40, fat_g: 2 });
  assert.deepEqual(day.left, { kcal: 1990, protein_g: 128 });
  assert.equal(day.training.exercises.length, 2);
  assert.deepEqual(day.notes, ['Ne jede ribu', 'Trenira ujutru']);
  assert.equal(day.shared_by_phone_at, '2026-03-10 12:00');
  assert.equal(day.shared_minutes_ago, 25);

  const past = await use('get_day', { date: '2026-03-09' });
  assert.equal(past.meals.length, 3);
  assert.equal(past.left, undefined);
  assert.match((await use('get_day', { date: 'juče' })).error, /date/);
});

test('istorija ima dan po red, a današnji dan ne ulazi u prosek', async () => {
  const { days, average_per_day: average } = await use('get_history', { days: 3 });
  assert.deepEqual(days.map((row) => row.date), ['2026-03-08', '2026-03-09', '2026-03-10']);
  assert.equal(average.days_counted, 2);
  assert.equal(average.kcal, Math.round((days[0].kcal + days[1].kcal) / 2));
  assert.equal((await use('get_history')).days.length, 7);
  assert.ok((await use('get_history', { days: 91 })).error);
});

test('upisan obrok se odmah računa i nosi sat, agenta i oznaku', async () => {
  const saved = await use('log_meal', chicken);
  assert.equal(saved.left.kcal, 1590);
  const day = await use('get_day');
  assert.deepEqual(day.meals[1], { id: saved.meal_id, time: '12:00', ...chicken, waiting: true });
  const { changes } = await mailbox.read();
  assert.equal(changes[0].agent, 'probni-agent');
  assert.equal(changes[0].made_at, now.toISOString());
});

test('ponovljen i istovremen poziv ne pravi dva obroka', async () => {
  const both = await Promise.all([use('log_meal', chicken), use('log_meal', { ...chicken, name: 'piletina' })]);
  assert.deepEqual(both.map((item) => item.saved).sort(), [false, true]);
  assert.equal(both[0].meal_id, both[1].meal_id);

  assert.equal((await use('log_meal', { ...chicken, again: true })).saved, true);
  now = new Date(now.getTime() + 3 * 60_000);
  assert.equal((await use('log_meal', chicken)).saved, true);
  assert.equal((await use('get_day')).meals.length, 4);
});

test('obrisan obrok može odmah da se vrati, a isti u drugo vreme je drugi obrok', async () => {
  const { meal_id: id } = await use('log_meal', chicken);
  await use('delete_meal', { meal_id: id });
  assert.equal((await use('log_meal', chicken)).saved, true);
  assert.equal((await use('get_day')).meals.length, 2);

  const coffee = { name: 'Kafa sa mlekom', kcal: 60, protein_g: 3, carbs_g: 5, fat_g: 3 };
  assert.equal((await use('log_meal', { ...coffee, time: '09:00' })).saved, true);
  assert.equal((await use('log_meal', { ...coffee, time: '11:30' })).saved, true);
  assert.equal((await use('log_meal', { ...coffee, time: '11:30' })).saved, false);
});

test('nepotpuni podaci ne obaraju alate, a dan koji nije podeljen to i kaže', async () => {
  const snapshot = {
    made_at: '2026-03-09T09:00:00Z',
    time_zone: 'Europe/Belgrade',
    goals: { kcal: 2000 },
    days: [
      { date: '2026-03-08', meals: [{ id: 'a', name: 'Supa', kcal: 200 }, { id: 'b', time: '10:00', name: 'Hleb', kcal: 100 }], training: { name: 'Odmor' } },
      { date: '2026-03-09', meals: [{ id: 'c', time: '09:00', name: 'Jaja', kcal: 300 }] },
    ],
  };
  await client.close();
  await handler.close();
  await connectClient(async () => ({ read: async () => ({ snapshot, changes: [] }), add: async () => { throw new PairingLost(); } }));
  const { average_per_day: average } = await use('get_history');
  // Deveti mart je podeljen ujutru, pa nije ceo dan.
  assert.deepEqual([average.kcal, average.days_counted], [300, 1]);
  const day = await use('get_day');
  assert.deepEqual(day.left, { kcal: 2000 });
  assert.equal(day.no_data, undefined);
  assert.match((await use('get_day', { date: '2025-01-01' })).no_data, /shared nothing/);
  // Veza prekinuta između čitanja i upisa.
  assert.match((await use('log_meal', chicken)).error, /not paired/);
});

test('ponovljen poziv se prepoznaje i kad je telefon već preuzeo prvi', async () => {
  const { snapshot } = await mailbox.read();
  let changes = [];
  const phone = { read: async () => ({ snapshot, changes }), add: async (change) => void changes.push(change) };
  await client.close();
  await handler.close();
  await connectClient(async () => phone);
  await use('log_meal', chicken);
  changes = [];
  assert.equal((await use('log_meal', chicken)).saved, false);
});

test('obrok se menja i briše po oznaci', async () => {
  const { meal_id: id } = await use('log_meal', chicken);
  const updated = await use('update_meal', { meal_id: id, kcal: 500 });
  assert.equal(updated.meal.kcal, 500);
  assert.equal(updated.meal.name, 'Piletina');
  assert.equal(updated.totals.kcal, 810);

  const removed = await use('delete_meal', { meal_id: id });
  assert.equal(removed.deleted.name, 'Piletina');
  assert.equal(removed.totals.kcal, 310);
  assert.match((await use('delete_meal', { meal_id: id })).error, /Skyr i banana = demo-0-1/);
  assert.match((await use('update_meal', { meal_id: 'demo-0-1' })).error, /Nothing to change/);
  // Raniji dan se menja isto tako.
  assert.equal((await use('update_meal', { meal_id: 'demo-1-1', kcal: 100 })).date, '2026-03-09');
});

test('serije su ukupan broj, pa ponavljanje ništa ne kvari', async () => {
  for (let index = 0; index < 2; index += 1) {
    const { training } = await use('log_sets', { exercise_id: 'donji/0', sets_done: 2 });
    assert.equal(training.exercises[0].sets_done, 2);
  }
  assert.match((await use('log_sets', { exercise_id: 'donji/0', sets_done: 5 })).error, /has 4 sets/);
  assert.match((await use('log_sets', { exercise_id: 'nema', sets_done: 1 })).error, /donji\/1/);
});

test('budući datum, predug naziv i nemogući brojevi se odbijaju', async () => {
  assert.match((await use('log_meal', { ...chicken, date: '2026-03-11' })).error, /future/);
  assert.match((await use('log_meal', { ...chicken, date: '2025-01-01' })).error, /90 days/);
  assert.ok((await use('log_meal', { ...chicken, name: 'a'.repeat(81) })).error);
  assert.ok((await use('log_meal', { ...chicken, kcal: -5 })).error);
  assert.ok((await use('log_meal', { ...chicken, time: '25:00' })).error);
  assert.equal((await mailbox.read()).changes.length, 0);
});

test('posle ponoći počinje nov dan i pre nego što telefon podeli podatke', async () => {
  now = new Date('2026-03-10T23:30:00Z');
  const day = await use('get_day');
  assert.equal(day.date, '2026-03-11');
  assert.equal(day.left.kcal, 2300);
  assert.equal(day.training, null);
  assert.match((await use('log_sets', { exercise_id: 'donji/0', sets_done: 1 })).error, /not shared today/);
  assert.equal((await use('log_meal', chicken)).left.kcal, 1900);
});

test('bez dozvole, bez veze i bez podataka greška kaže šta dalje', async () => {
  const cases = [
    [async () => createDemoMailbox({ now, readOnly: true }), /may only read/],
    [async () => null, /workfreak-mcp\.js" pair --server/],
    [async () => ({ read: async () => { throw new PairingLost(); } }), /not paired/],
    [async () => ({ read: async () => ({ snapshot: null, changes: [] }) }), /open Workfreak/],
  ];
  for (const [connect, expected] of cases) {
    await client.close();
    await handler.close();
    await connectClient(connect);
    assert.match((await use('log_meal', chicken)).error, expected);
  }
});

test('program radi kad ga agent pokrene, i sa starijim protokolom', async () => {
  for (const options of [{}, { versionNegotiation: { mode: 'auto' } }]) {
    const agent = new Client({ name: 'probni-agent', version: '1.0.0' }, options);
    await agent.connect(new StdioClientTransport({ command: process.execPath, args: ['bin/workfreak-mcp.js', 'demo'] }));
    try {
      const saved = await agent.callTool({ name: 'log_meal', arguments: chicken });
      assert.equal(JSON.parse(saved.content[0].text).saved, true);
    } finally {
      await agent.close();
    }
  }
});
