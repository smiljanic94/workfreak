import assert from 'node:assert/strict';
import http from 'node:http';
import net from 'node:net';
import { after, afterEach, before, beforeEach, test } from 'node:test';

import { deriveMailbox, newSecret, openChange, openSnapshot, sealChange, sealSnapshot } from '../../mcp/src/crypto.js';
import { loadConfig } from '../src/config.js';
import { createPool, createStore, MAILBOX_CHANGES, MAILBOX_TOTAL, migrate } from '../src/db.js';
import { createApp } from '../src/server.js';

// Testovi traže praznu Postgres bazu: TEST_DATABASE_URL=postgres://... npm test
const databaseUrl = process.env.TEST_DATABASE_URL;
const skip = databaseUrl ? false : 'postavi TEST_DATABASE_URL';

const ADMIN = 'admin-lozinka-za-testove-0123456789';
let pool;
let config;
let server;
let base;
let upstream;
let upstreamUrl;
let seen = [];
let reply = { status: 200, body: {} };

const okReply = () => ({
  status: 200,
  body: {
    id: 'msg_test',
    type: 'message',
    role: 'assistant',
    content: [{ type: 'text', text: 'Odrađeno.' }],
    usage: { input_tokens: 120, output_tokens: 30 },
  },
});

async function call(method, path, { token, body } = {}) {
  const response = await fetch(base + path, {
    method,
    headers: {
      ...(body ? { 'content-type': 'application/json' } : {}),
      ...(token ? { authorization: `Bearer ${token}` } : {}),
    },
    body: body ? JSON.stringify(body) : undefined,
  });
  return { status: response.status, json: await response.json() };
}

async function memberToken(name = 'Mama', dailyLimit) {
  const invite = await call('POST', '/admin/invites', { token: ADMIN, body: { name, daily_limit: dailyLimit } });
  assert.equal(invite.status, 201);
  const redeemed = await call('POST', '/v1/redeem', { body: { code: invite.json.code } });
  assert.equal(redeemed.status, 200);
  return { token: redeemed.json.token, code: invite.json.code };
}

const message = (extra = {}) => ({
  model: 'claude-sonnet-5-6',
  max_tokens: 700,
  system: 'Ti si asistent.',
  messages: [{ role: 'user', content: 'Kako stojim danas?' }],
  ...extra,
});

before(async () => {
  if (skip) return;
  upstream = http.createServer((request, response) => {
    const chunks = [];
    request.on('data', (chunk) => chunks.push(chunk));
    request.on('end', () => {
      seen.push({ headers: request.headers, body: JSON.parse(Buffer.concat(chunks).toString('utf8')) });
      response.writeHead(reply.status, { 'content-type': 'application/json' });
      response.end(JSON.stringify(reply.body));
    });
  });
  await new Promise((resolve) => upstream.listen(0, '127.0.0.1', resolve));
  upstreamUrl = `http://127.0.0.1:${upstream.address().port}`;

  pool = createPool(databaseUrl);
  await migrate(pool);
  config = loadConfig({
    DATABASE_URL: databaseUrl,
    ANTHROPIC_API_KEY: 'kljuc-servera-samo-za-test',
    ADMIN_SECRET: ADMIN,
    UPSTREAM_URL: upstreamUrl,
    DAILY_REQUESTS: '3',
    MAX_TOKENS_CAP: '1024',
  });
});

beforeEach(async () => {
  if (skip) return;
  await pool.query('truncate usage, invites, members, waitlist, mailboxes, mailbox_changes restart identity cascade');
  seen = [];
  reply = okReply();
  // Nov server za svaki test: ograničenja po satu se pamte u njemu.
  server = createApp({ config, store: createStore(pool, config) });
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  base = `http://127.0.0.1:${server.address().port}`;
});

afterEach(async () => {
  if (skip) return;
  server.closeAllConnections();
  await new Promise((resolve) => server.close(resolve));
});

after(async () => {
  if (skip) return;
  await new Promise((resolve) => upstream.close(resolve));
  await pool.end();
});

test('health radi bez prijave', { skip }, async () => {
  const result = await call('GET', '/health');
  assert.equal(result.status, 200);
  assert.deepEqual(result.json, { ok: true });
});

test('admin rute traže admin lozinku', { skip }, async () => {
  assert.equal((await call('GET', '/admin/members')).status, 401);
  assert.equal((await call('GET', '/admin/members', { token: 'pogresna' })).status, 401);
  assert.equal((await call('POST', '/admin/invites', { token: 'pogresna', body: { name: 'X' } })).status, 401);
  assert.equal((await call('GET', '/admin/members', { token: ADMIN })).status, 200);
});

test('pozivni kod važi jednom i daje token', { skip }, async () => {
  const invite = await call('POST', '/admin/invites', { token: ADMIN, body: { name: 'Mama' } });
  assert.match(invite.json.code, /^[A-Z2-9]{4}-[A-Z2-9]{4}$/);

  // Kod se prihvata i malim slovima i bez crtice.
  const typed = invite.json.code.toLowerCase().replace('-', ' ');
  const first = await call('POST', '/v1/redeem', { body: { code: typed } });
  assert.equal(first.status, 200);
  assert.equal(first.json.name, 'Mama');
  assert.ok(first.json.token.length >= 40);

  const second = await call('POST', '/v1/redeem', { body: { code: invite.json.code } });
  assert.equal(second.status, 404);
});

test('nepostojeći i istekli kod se odbijaju', { skip }, async () => {
  assert.equal((await call('POST', '/v1/redeem', { body: { code: 'ABCD-EFGH' } })).status, 404);
  assert.equal((await call('POST', '/v1/redeem', { body: { code: 'kratak' } })).status, 400);

  const invite = await call('POST', '/admin/invites', { token: ADMIN, body: { name: 'Tata' } });
  await pool.query(`update invites set expires_at = now() - interval '1 minute'`);
  assert.equal((await call('POST', '/v1/redeem', { body: { code: invite.json.code } })).status, 404);
});

test('u bazi nema ni koda ni tokena u čitljivom obliku', { skip }, async () => {
  const { token, code } = await memberToken();
  const dump = JSON.stringify([
    (await pool.query('select * from members')).rows,
    (await pool.query('select * from invites')).rows,
  ]);
  assert.ok(!dump.includes(token));
  assert.ok(!dump.includes(code.replace('-', '')));
});

test('poruka bez tokena ili sa pogrešnim tokenom ne ide Claudeu', { skip }, async () => {
  assert.equal((await call('POST', '/v1/messages', { body: message() })).status, 401);
  assert.equal((await call('POST', '/v1/messages', { token: 'nije-token', body: message() })).status, 401);
  assert.equal(seen.length, 0);
});

test('poruka člana ide Claudeu sa ključem servera, a nepoznata polja se odbacuju', { skip }, async () => {
  const { token } = await memberToken();
  const result = await call('POST', '/v1/messages', {
    token,
    body: message({
      max_tokens: 5000,
      stream: true,
      metadata: { user_id: 'ime-prezime' },
      output_config: { effort: 'low' },
    }),
  });
  assert.equal(result.status, 200);
  assert.equal(result.json.content[0].text, 'Odrađeno.');

  assert.equal(seen.length, 1);
  assert.equal(seen[0].headers['x-api-key'], 'kljuc-servera-samo-za-test');
  assert.equal(seen[0].headers['anthropic-version'], '2023-06-01');
  assert.equal(seen[0].headers.authorization, undefined);
  assert.equal(seen[0].body.max_tokens, 1024);
  assert.equal(seen[0].body.stream, undefined);
  assert.deepEqual(seen[0].body.output_config, { effort: 'low' });
  assert.equal(seen[0].body.metadata, undefined);
  assert.equal(seen[0].body.system, 'Ti si asistent.');
});

test('model van spiska se odbija pre slanja', { skip }, async () => {
  const { token } = await memberToken();
  const result = await call('POST', '/v1/messages', { token, body: message({ model: 'neki-drugi-model' }) });
  assert.equal(result.status, 400);
  assert.equal(seen.length, 0);
});

test('dnevni limit se poštuje i broji se potrošnja', { skip }, async () => {
  const { token } = await memberToken();
  for (let index = 0; index < 3; index += 1) {
    assert.equal((await call('POST', '/v1/messages', { token, body: message() })).status, 200);
  }
  const blocked = await call('POST', '/v1/messages', { token, body: message() });
  assert.equal(blocked.status, 429);
  assert.match(blocked.json.error.message, /limit/);
  assert.equal(seen.length, 3);

  const list = await call('GET', '/admin/members', { token: ADMIN });
  assert.equal(list.json.members.length, 1);
  assert.deepEqual(list.json.members[0].today, { requests: 3, input_tokens: 360, output_tokens: 90 });
  assert.deepEqual(list.json.members[0].month, { requests: 3, input_tokens: 360, output_tokens: 90 });
});

test('lični limit iz pozivnice ima prednost nad opštim', { skip }, async () => {
  const { token } = await memberToken('Brat', 1);
  assert.equal((await call('POST', '/v1/messages', { token, body: message() })).status, 200);
  assert.equal((await call('POST', '/v1/messages', { token, body: message() })).status, 429);
});

test('istovremeni zahtevi ne preskaču limit', { skip }, async () => {
  const { token } = await memberToken();
  const results = await Promise.all(
    Array.from({ length: 8 }, () => call('POST', '/v1/messages', { token, body: message() })),
  );
  assert.equal(results.filter((item) => item.status === 200).length, 3);
  assert.equal(results.filter((item) => item.status === 429).length, 5);
});

test('neuspeo poziv Claudea ne troši limit', { skip }, async () => {
  const { token } = await memberToken();
  reply = { status: 529, body: { type: 'error', error: { type: 'overloaded_error', message: 'Overloaded' } } };
  const failed = await call('POST', '/v1/messages', { token, body: message() });
  assert.equal(failed.status, 529);
  assert.equal(failed.json.error.message, 'Overloaded');

  reply = okReply();
  for (let index = 0; index < 3; index += 1) {
    assert.equal((await call('POST', '/v1/messages', { token, body: message() })).status, 200);
  }
});

test('zahtev koji je predugo trajao troši limit', { skip }, async () => {
  const { token } = await memberToken('Mama', 1);
  const fetchImpl = async () => {
    throw new DOMException('isteklo', 'TimeoutError');
  };
  const slow = createApp({ config, store: createStore(pool, config), fetchImpl });
  await new Promise((resolve) => slow.listen(0, '127.0.0.1', resolve));
  const fast = base;
  base = `http://127.0.0.1:${slow.address().port}`;
  try {
    assert.equal((await call('POST', '/v1/messages', { token, body: message() })).status, 502);
  } finally {
    base = fast;
    slow.closeAllConnections();
    await new Promise((resolve) => slow.close(resolve));
  }
  assert.equal((await call('POST', '/v1/messages', { token, body: message() })).status, 429);
});

test('dnevni limit tokena zaustavlja i pre limita poruka, a broji se i keširan ulaz', { skip }, async () => {
  const { token } = await memberToken();
  reply.body.usage = { input_tokens: 1, cache_creation_input_tokens: config.dailyTokens, cache_read_input_tokens: 2, output_tokens: 3 };
  assert.equal((await call('POST', '/v1/messages', { token, body: message() })).status, 200);
  assert.equal((await call('POST', '/v1/messages', { token, body: message() })).status, 429);
  assert.equal(seen.length, 1);

  const list = await call('GET', '/admin/members', { token: ADMIN });
  assert.deepEqual(list.json.members[0].today, { requests: 1, input_tokens: config.dailyTokens + 3, output_tokens: 3 });
});

test('skupi zahtevi se odbijaju pre slanja i ne troše limit', { skip }, async () => {
  const { token } = await memberToken();
  const user = (content) => message({ messages: [{ role: 'user', content }] });
  const image = (source) => ({ type: 'image', source });
  const photo = image({ type: 'base64', media_type: 'image/jpeg', data: 'A'.repeat(400) });
  const paper = { type: 'document', source: { type: 'url', url: 'https://example.com/knjiga.pdf' } };
  const refused = [
    [400, message({ tools: [{ type: 'web_search_20250305', name: 'web_search' }] })],
    [400, message({ tools: 'web_search' })],
    [400, user([paper])],
    [400, user([{ type: 'tool_result', tool_use_id: 'a', content: [paper] }])],
    [400, user([image({ type: 'url', url: 'https://example.com/slika.jpg' })])],
    [413, user('a'.repeat(config.maxTextBytes))],
    [413, user(Array(5).fill(photo))],
  ];
  for (const [status, body] of refused) {
    assert.equal((await call('POST', '/v1/messages', { token, body })).status, status);
  }
  assert.equal(seen.length, 0);
  const list = await call('GET', '/admin/members', { token: ADMIN });
  assert.equal(list.json.members[0].today.requests, 0);
});

test('razgovor sa slikom i alatima aplikacije prolazi nepromenjen', { skip }, async () => {
  const { token } = await memberToken();
  // Slika je veća od granice za tekst: ona se ne računa u tekst.
  const data = 'A'.repeat(config.maxTextBytes * 2);
  const body = message({
    tools: [{ name: 'upisi_obrok', description: 'Upisuje obrok.', input_schema: { type: 'object', properties: {} } }],
    messages: [
      { role: 'user', content: [{ type: 'image', source: { type: 'base64', media_type: 'image/jpeg', data } }, { type: 'text', text: 'Upiši.' }] },
      { role: 'assistant', content: [{ type: 'thinking', thinking: '', signature: 'x' }, { type: 'tool_use', id: 'a', name: 'upisi_obrok', input: { source: 'slika' } }] },
      { role: 'user', content: [{ type: 'tool_result', tool_use_id: 'a', content: 'Upisano.' }] },
    ],
  });
  assert.equal((await call('POST', '/v1/messages', { token, body })).status, 200);
  assert.deepEqual(seen[0].body, body);
});

test('greška ključa na serveru se ne prosleđuje članu', { skip }, async () => {
  const { token } = await memberToken();
  reply = { status: 401, body: { type: 'error', error: { type: 'authentication_error', message: 'invalid x-api-key' } } };
  const result = await call('POST', '/v1/messages', { token, body: message() });
  assert.equal(result.status, 502);
  assert.ok(!JSON.stringify(result.json).includes('x-api-key'));
});

test('isključen član gubi pristup, a uključen ga vraća', { skip }, async () => {
  const { token } = await memberToken();
  assert.equal((await call('POST', '/admin/members/1/disable', { token: ADMIN })).status, 200);
  const blocked = await call('POST', '/v1/messages', { token, body: message() });
  assert.equal(blocked.status, 403);
  assert.equal(seen.length, 0);

  assert.equal((await call('POST', '/admin/members/1/enable', { token: ADMIN })).status, 200);
  assert.equal((await call('POST', '/v1/messages', { token, body: message() })).status, 200);
  assert.equal((await call('POST', '/admin/members/99/disable', { token: ADMIN })).status, 404);
});

const countRows = async (table) => Number((await pool.query(`select count(*) from ${table}`)).rows[0].count);

test('član briše svoj nalog, a tuđi ostaje', { skip }, async () => {
  const { token } = await memberToken('Mama');
  const other = await memberToken('Tata');
  await call('POST', '/v1/messages', { token, body: message() });
  await call('POST', '/v1/messages', { token: other.token, body: message() });

  assert.equal((await call('DELETE', '/v1/member')).status, 401);
  assert.equal((await call('DELETE', '/v1/member', { token: 'pogresan' })).status, 401);
  assert.equal(await countRows('members'), 2);

  const deleted = await call('DELETE', '/v1/member', { token });
  assert.deepEqual([deleted.status, deleted.json], [200, { deleted: true }]);
  assert.equal((await call('POST', '/v1/messages', { token, body: message() })).status, 401);
  assert.equal((await call('POST', '/v1/messages', { token: other.token, body: message() })).status, 200);
  for (const table of ['members', 'invites', 'usage']) assert.equal(await countRows(table), 1, table);
  assert.equal((await pool.query('select name from invites')).rows[0].name, 'Tata');
});

test('isključen član može da obriše nalog, a admin briše člana po broju', { skip }, async () => {
  const { token } = await memberToken('Mama');
  await memberToken('Tata');
  await call('POST', '/admin/members/1/disable', { token: ADMIN });
  assert.equal((await call('DELETE', '/v1/member', { token })).status, 200);

  assert.equal((await call('DELETE', '/admin/members/2')).status, 401);
  assert.equal(await countRows('members'), 1);
  assert.equal((await call('DELETE', '/admin/members/2', { token: ADMIN })).status, 200);
  assert.equal((await call('DELETE', '/admin/members/2', { token: ADMIN })).status, 404);
  for (const table of ['members', 'invites', 'usage']) assert.equal(await countRows(table), 0, table);
});

test('istekli podaci se brišu, a ostali ostaju', { skip }, async () => {
  await memberToken('Mama');
  const day = `(now() at time zone 'Europe/Belgrade')::date`;
  await pool.query(`insert into usage (member_id, day) values (1, ${day} - 91), (1, ${day} - 90), (1, ${day})`);
  await pool.query(`insert into waitlist (email, created_at) values
    ('stara@primer.rs', now() - interval '12 months 1 day'), ('nova@primer.rs', now() - interval '11 months')`);
  await pool.query(`insert into invites (name, code_hash, expires_at, created_at) values
    ('istekla', 'a', now() - interval '24 days', now() - interval '31 days'),
    ('skorasnja', 'b', now() - interval '13 days', now() - interval '20 days'),
    ('jos-vazi', 'c', now() + interval '1 day', now() - interval '31 days')`);
  await pool.query(`update invites set created_at = now() - interval '1 year' where used_at is not null`);

  await createStore(pool, config).purgeOld();

  assert.deepEqual((await pool.query('select email from waitlist')).rows, [{ email: 'nova@primer.rs' }]);
  assert.equal(await countRows('usage'), 2);
  const names = (await pool.query('select name from invites order by id')).rows.map((row) => row.name);
  assert.deepEqual(names, ['Mama', 'skorasnja', 'jos-vazi']);
});

test('pozivnice koje čekaju vide se u spisku', { skip }, async () => {
  await call('POST', '/admin/invites', { token: ADMIN, body: { name: 'Sestra' } });
  const list = await call('GET', '/admin/members', { token: ADMIN });
  assert.equal(list.json.pending_invites.length, 1);
  assert.equal(list.json.pending_invites[0].name, 'Sestra');
  assert.ok(!JSON.stringify(list.json).match(/[A-Z2-9]{4}-[A-Z2-9]{4}/));
});

test('previše pokušaja unosa koda se zaustavlja', { skip }, async () => {
  let last;
  for (let index = 0; index < 11; index += 1) {
    last = await call('POST', '/v1/redeem', { body: { code: 'ABCD-EFGH' } });
  }
  assert.equal(last.status, 429);
});

test('email sa sajta se upisuje jednom, a admin ga vidi i briše', { skip }, async () => {
  const first = await fetch(`${base}/v1/waitlist`, { method: 'POST', body: '{"email":" Ana@Primer.rs "}' });
  assert.equal(first.status, 200);
  assert.equal(first.headers.get('access-control-allow-origin'), '*');
  const repeated = await call('POST', '/v1/waitlist', { body: { email: 'ana@primer.rs' } });
  assert.deepEqual(repeated, { status: 200, json: { ok: true } });

  assert.equal((await call('GET', '/admin/waitlist')).status, 401);
  assert.equal((await call('DELETE', '/admin/waitlist/1')).status, 401);
  const list = await call('GET', '/admin/waitlist', { token: ADMIN });
  assert.deepEqual(
    list.json.waitlist.map((row) => row.email),
    ['ana@primer.rs'],
  );

  // Nova prijava produžava rok od 12 meseci.
  await pool.query(`update waitlist set created_at = now() - interval '11 months'`);
  await call('POST', '/v1/waitlist', { body: { email: 'ana@primer.rs' } });
  const renewed = await pool.query(`select created_at > now() - interval '1 minute' as fresh from waitlist`);
  assert.deepEqual(renewed.rows, [{ fresh: true }]);

  const { id } = list.json.waitlist[0];
  assert.equal((await call('DELETE', `/admin/waitlist/${id}`, { token: ADMIN })).status, 200);
  assert.equal((await call('DELETE', `/admin/waitlist/${id}`, { token: ADMIN })).status, 404);
  assert.equal((await call('GET', '/admin/waitlist', { token: ADMIN })).json.waitlist.length, 0);
});

test('neispravan email se odbija, a previše prijava se zaustavlja', { skip }, async () => {
  for (const email of ['', 'ana', 'ana@primer', 'a b@primer.rs', 42, `${'a'.repeat(250)}@primer.rs`]) {
    assert.equal((await call('POST', '/v1/waitlist', { body: { email } })).status, 400);
  }
  let last;
  for (let index = 0; index < 5; index += 1) {
    last = await fetch(`${base}/v1/waitlist`, { method: 'POST', body: '{"email":"ana@primer.rs"}' });
  }
  assert.equal(last.status, 429);
  // Bez ovog zaglavlja pregledač ne bi pokazao razlog.
  assert.equal(last.headers.get('access-control-allow-origin'), '*');
});

// Bez baze: neispravna adresa se odbija pre bilo kakvog upita.
test('neispravna adresa zahteva ne obara server', async () => {
  const app = createApp({ config: loadConfig({}), store: {} });
  await new Promise((resolve) => app.listen(0, '127.0.0.1', resolve));
  const { port } = app.address();
  const firstLine = (requestLine) =>
    new Promise((resolve, reject) => {
      let text = '';
      const socket = net.connect(port, '127.0.0.1', () =>
        socket.write(`${requestLine}\r\nHost: test\r\nConnection: close\r\n\r\n`),
      );
      socket.on('data', (chunk) => {
        text += chunk;
      });
      socket.on('close', () => resolve(text.split('\r\n')[0]));
      socket.on('error', reject);
    });
  try {
    assert.match(await firstLine('GET // HTTP/1.1'), /400/);
    assert.match(await firstLine('GET /health HTTP/1.1'), /200/);
  } finally {
    app.closeAllConnections();
    await new Promise((resolve) => app.close(resolve));
  }
});

// Server ovde dobija isto što i u stvarnosti: samo token i zaključane zapise.
const BOX = '/v1/mailbox';
async function pairedMailbox() {
  const { token: member } = await memberToken();
  const box = deriveMailbox(newSecret());
  assert.equal((await call('POST', BOX, { token: member, body: { token: box.token } })).status, 201);
  let revision = 0;
  return {
    box,
    member,
    read: () => call('GET', BOX, { token: box.token }),
    save: (value, applied, asRevision = (revision += 1)) =>
      call('PUT', `${BOX}/snapshot`, {
        token: box.token,
        body: { data: sealSnapshot(box, value).toString('base64'), applied, revision: asRevision },
      }),
    change: (id, value) =>
      call('POST', `${BOX}/changes`, {
        token: box.token,
        body: { id, data: sealChange(box, id, value).toString('base64') },
      }),
  };
}

test('sandučić prenosi podatke u oba smera, a izmena nestaje tek uz nov presek', { skip }, async () => {
  const { box, read, save, change } = await pairedMailbox();
  assert.deepEqual((await read()).json, { snapshot: null, changes: [] });

  assert.equal((await save({ meals: ['Ovsena kaša'] })).status, 200);
  assert.equal((await change('prva', { name: 'Piletina' })).status, 200);
  assert.equal((await change('druga', { name: 'Šopska' })).status, 200);
  // Ponovljeno slanje iste izmene ne pravi drugu.
  assert.equal((await change('prva', { name: 'Piletina' })).status, 200);

  const both = (await read()).json;
  assert.deepEqual(openSnapshot(box, Buffer.from(both.snapshot, 'base64')), { meals: ['Ovsena kaša'] });
  assert.deepEqual(
    both.changes.map((item) => openChange(box, item.id, Buffer.from(item.data, 'base64')).name),
    ['Piletina', 'Šopska'],
  );

  assert.equal((await save({ meals: ['Ovsena kaša', 'Piletina'] }, ['prva'])).status, 200);
  const after = (await read()).json;
  assert.deepEqual(after.changes.map((item) => item.id), ['druga']);
  assert.equal(openSnapshot(box, Buffer.from(after.snapshot, 'base64')).meals.length, 2);
});

test('u bazi nema čitljivih podataka ni veze između člana i sandučića', { skip }, async () => {
  const { box, member, save, change } = await pairedMailbox();
  await save({ meals: ['Piletina'], weight: 91.4 });
  await change('prva', { name: 'Piletina' });

  const rows = [
    ...(await pool.query('select * from mailboxes')).rows,
    ...(await pool.query('select * from mailbox_changes')).rows,
  ];
  const text = rows.flatMap((row) =>
    Object.values(row).map((value) => (Buffer.isBuffer(value) ? value.toString('latin1') : String(value))),
  );
  for (const secret of ['Piletina', '91.4', 'Mama', member, box.token, box.id]) {
    assert.ok(!text.some((value) => value.includes(secret)), secret);
  }
  const columns = await pool.query(
    `select column_name from information_schema.columns where table_name = 'mailboxes' order by ordinal_position`,
  );
  assert.deepEqual(columns.rows.map((row) => row.column_name), ['token_hash', 'snapshot', 'revision', 'seen_at']);
});

test('zakasneli stariji presek ne menja ništa', { skip }, async () => {
  const { box, read, save, change } = await pairedMailbox();
  await change('prva', {});
  assert.equal((await save({ meals: ['Piletina'] }, ['prva'], 2)).status, 200);
  await change('druga', {});
  assert.equal((await save({ meals: [] }, ['druga'], 1)).status, 409);
  const { snapshot, changes } = (await read()).json;
  assert.deepEqual(openSnapshot(box, Buffer.from(snapshot, 'base64')), { meals: ['Piletina'] });
  assert.deepEqual(changes.map((item) => item.id), ['druga']);
  // Isti presek poslat ponovo, jer prvi odgovor nije stigao.
  assert.equal((await save({ meals: ['Piletina'] }, [], 2)).status, 200);
});

test('bez tokena, sa tuđim tokenom i posle isteka odgovor je isti', { skip }, async () => {
  const mine = await pairedMailbox();
  const other = await pairedMailbox();
  await mine.save({ meals: [] });
  assert.equal((await other.read()).json.snapshot, null);
  const wrong = await call('GET', BOX);
  assert.equal(wrong.status, 404);
  assert.deepEqual(await call('GET', BOX, { token: mine.member }), wrong);
  assert.deepEqual(await call('DELETE', BOX, { token: 'a'.repeat(43) }), wrong);

  await pool.query(`update mailboxes set seen_at = now() - interval '15 days' where snapshot is not null`);
  assert.deepEqual(await mine.read(), wrong);
  assert.equal((await mine.save({ meals: [] })).status, 404);
  assert.equal((await mine.change('prva', {})).status, 404);
  await createStore(pool, { dayTimeZone: 'Europe/Belgrade' }).purgeMailboxes();
  assert.equal((await pool.query('select 1 from mailboxes')).rowCount, 1);
  assert.equal((await other.read()).status, 200);
});

test('bez važećeg sandučića server ne čeka telo zahteva', { skip }, async () => {
  const { port } = server.address();
  const answer = await new Promise((resolve, reject) => {
    const socket = net.connect(port, '127.0.0.1', () =>
      // Najavljuje dva megabajta, a ne šalje ništa.
      socket.write(
        `PUT ${BOX}/snapshot HTTP/1.1\r\nHost: test\r\nAuthorization: Bearer ${'a'.repeat(43)}\r\nContent-Length: 2000000\r\n\r\n`,
      ),
    );
    socket.setTimeout(3000, () => reject(new Error('server čeka telo')));
    socket.once('data', (chunk) => {
      socket.destroy();
      resolve(chunk.toString());
    });
    socket.on('error', reject);
  });
  assert.match(answer, /^HTTP\/1\.1 404/);
});

test('prekid veze odmah briše sve iz sandučića', { skip }, async () => {
  const { box, read, save, change } = await pairedMailbox();
  await save({ meals: [] });
  await change('prva', {});
  assert.equal((await call('DELETE', BOX, { token: box.token })).status, 200);
  assert.equal((await read()).status, 404);
  assert.equal((await pool.query('select 1 from mailbox_changes')).rowCount, 0);
});

test('nezaključani, preveliki i neispravni podaci se odbijaju', { skip }, async () => {
  const { box } = await pairedMailbox();
  const put = (data, applied, revision = 1) =>
    call('PUT', `${BOX}/snapshot`, { token: box.token, body: { data, applied, revision } });
  const plain = Buffer.from(JSON.stringify({ meals: ['Piletina'] }));
  assert.equal((await put(plain.toString('base64'))).status, 400);
  assert.equal((await put(plain.toString('utf8'))).status, 400);
  assert.equal((await put(undefined)).status, 400);
  assert.equal((await put(sealSnapshot(box, 'a'.repeat(1024 * 1024)).toString('base64'))).status, 400);
  assert.equal((await put(sealSnapshot(box, {}).toString('base64'), 'prva')).status, 400);
  assert.equal((await put(sealSnapshot(box, {}).toString('base64'), [], 'prva')).status, 400);
  assert.equal((await put(sealSnapshot(box, {}).toString('base64'), [], 0)).status, 400);
  const change = (id) =>
    call('POST', `${BOX}/changes`, {
      token: box.token,
      body: { id, data: sealChange(box, String(id), {}).toString('base64') },
    });
  assert.equal((await change('razmak nije dozvoljen')).status, 400);
  assert.equal((await change(['prva'])).status, 400);
  assert.equal((await call('GET', `${BOX}/changes`, { token: box.token })).status, 404);
  assert.equal((await call('GET', `${BOX}/changes/prva`, { token: box.token })).status, 404);
});

test('sandučić koji telefon ne prazni prestaje da prima izmene', { skip }, async () => {
  const { change } = await pairedMailbox();
  assert.equal((await change('prva', {})).status, 200);
  await pool.query(
    `insert into mailbox_changes (mailbox, id, data)
     select token_hash, 'n' || n, 'x' from mailboxes, generate_series(2, $1::int) n`,
    [MAILBOX_CHANGES],
  );
  assert.equal((await change('nova', {})).status, 429);
  // Ponovljena stara izmena i dalje uspeva, jer je već upisana.
  assert.equal((await change('prva', {})).status, 200);
});

test('sandučić otvara samo aktivan član, najviše deset na dan', { skip }, async () => {
  const { token } = await memberToken();
  const box = deriveMailbox(newSecret());
  const create = (body = { token: box.token }, as = token) => call('POST', BOX, { token: as, body });
  assert.equal((await call('POST', BOX, { body: { token: box.token } })).status, 401);
  await call('POST', '/admin/members/1/disable', { token: ADMIN });
  assert.equal((await create()).status, 403);
  await call('POST', '/admin/members/1/enable', { token: ADMIN });

  assert.equal((await create()).status, 201);
  // Isti telefon sme da ponovi zahtev.
  assert.equal((await create()).status, 201);
  assert.equal((await pool.query('select 1 from mailboxes')).rowCount, 1);
  for (let index = 0; index < 8; index += 1) assert.equal((await create({ token: 'kratko' })).status, 400);
  assert.equal((await create()).status, 429);
  // Drugi član sa iste adrese ima svoj broj.
  const { token: second } = await memberToken('Tata');
  assert.equal((await create({ token: deriveMailbox(newSecret()).token }, second)).status, 201);
});

test('kad je mesta ponestalo, novi se odbijaju, a postojeći rade', { skip }, async () => {
  const { box, member, save } = await pairedMailbox();
  await pool.query(`insert into mailboxes (token_hash) select 'n' || n from generate_series(2, $1::int) n`, [MAILBOX_TOTAL]);
  const fresh = deriveMailbox(newSecret());
  assert.equal((await call('POST', BOX, { token: member, body: { token: fresh.token } })).status, 503);
  assert.equal((await call('POST', BOX, { token: member, body: { token: box.token } })).status, 201);
  assert.equal((await save({ meals: [] })).status, 200);
});
