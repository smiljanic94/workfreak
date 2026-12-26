import assert from 'node:assert/strict';
import http from 'node:http';
import net from 'node:net';
import { after, afterEach, before, beforeEach, test } from 'node:test';

import { deriveMailbox, newSecret, openChange, openSnapshot, sealChange, sealSnapshot } from '../../mcp/src/crypto.js';
import { loadConfig } from '../src/config.js';
import { createPool, createStore, MAILBOX_CHANGES, migrate } from '../src/db.js';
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

// Server ovde dobija isto što i u stvarnosti: samo oznaku, token i zaključane zapise.
async function pairedMailbox() {
  const { token: member } = await memberToken();
  const box = deriveMailbox(newSecret());
  const created = await call('POST', '/v1/mailboxes', { token: member, body: { id: box.id, token: box.token } });
  assert.equal(created.status, 201);
  const path = `/v1/mailboxes/${box.id}`;
  return {
    box,
    member,
    path,
    read: () => call('GET', path, { token: box.token }),
    save: (value, applied) =>
      call('PUT', `${path}/snapshot`, {
        token: box.token,
        body: { data: sealSnapshot(box, value).toString('base64'), applied },
      }),
    change: (id, value) =>
      call('POST', `${path}/changes`, {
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
  for (const secret of ['Piletina', '91.4', 'Mama', member, box.token]) {
    assert.ok(!text.some((value) => value.includes(secret)), secret);
  }
  const columns = await pool.query(
    `select column_name from information_schema.columns where table_name = 'mailboxes' order by ordinal_position`,
  );
  assert.deepEqual(columns.rows.map((row) => row.column_name), ['id', 'token_hash', 'snapshot', 'seen_at']);
});

test('tuđ, pogrešan i istekao sandučić daju isti odgovor', { skip }, async () => {
  const mine = await pairedMailbox();
  const other = await pairedMailbox();
  await mine.save({ meals: [] });
  const wrong = await call('GET', mine.path, { token: other.box.token });
  assert.equal(wrong.status, 404);
  assert.deepEqual(await call('GET', mine.path), wrong);
  assert.deepEqual(await call('GET', mine.path, { token: mine.member }), wrong);
  assert.deepEqual(await call('GET', `/v1/mailboxes/${'a'.repeat(22)}`, { token: mine.box.token }), wrong);
  assert.equal((await call('DELETE', mine.path, { token: other.box.token })).status, 404);

  await pool.query(`update mailboxes set seen_at = now() - interval '15 days' where id = $1`, [mine.box.id]);
  assert.deepEqual(await mine.read(), wrong);
  assert.equal((await mine.save({ meals: [] })).status, 404);
  assert.equal((await mine.change('prva', {})).status, 404);
  await createStore(pool, { dayTimeZone: 'Europe/Belgrade' }).purgeMailboxes();
  assert.deepEqual((await pool.query('select id from mailboxes')).rows, [{ id: other.box.id }]);
});

test('prekid veze odmah briše sve iz sandučića', { skip }, async () => {
  const { box, path, read, save, change } = await pairedMailbox();
  await save({ meals: [] });
  await change('prva', {});
  assert.equal((await call('DELETE', path, { token: box.token })).status, 200);
  assert.equal((await read()).status, 404);
  assert.equal((await pool.query('select 1 from mailbox_changes')).rowCount, 0);
});

test('nezaključani, preveliki i neispravni podaci se odbijaju', { skip }, async () => {
  const { box, path } = await pairedMailbox();
  const put = (data, applied) => call('PUT', `${path}/snapshot`, { token: box.token, body: { data, applied } });
  const plain = Buffer.from(JSON.stringify({ meals: ['Piletina'] }));
  assert.equal((await put(plain.toString('base64'))).status, 400);
  assert.equal((await put(plain.toString('utf8'))).status, 400);
  assert.equal((await put(undefined)).status, 400);
  assert.equal((await put(sealSnapshot(box, 'a'.repeat(1024 * 1024)).toString('base64'))).status, 400);
  assert.equal((await put(sealSnapshot(box, {}).toString('base64'), 'prva')).status, 400);
  const change = (id) =>
    call('POST', `${path}/changes`, {
      token: box.token,
      body: { id, data: sealChange(box, String(id), {}).toString('base64') },
    });
  assert.equal((await change('razmak nije dozvoljen')).status, 400);
  assert.equal((await change(['prva'])).status, 400);
  assert.equal((await call('GET', `${path}/changes`, { token: box.token })).status, 404);
  assert.equal((await call('GET', `${path}/changes/prva`, { token: box.token })).status, 404);
});

test('sandučić koji telefon ne prazni prestaje da prima izmene', { skip }, async () => {
  const { box, change } = await pairedMailbox();
  assert.equal((await change('prva', {})).status, 200);
  await pool.query(
    `insert into mailbox_changes (mailbox_id, id, data) select $1, 'n' || n, 'x' from generate_series(2, $2::int) n`,
    [box.id, MAILBOX_CHANGES],
  );
  assert.equal((await change('nova', {})).status, 429);
  // Ponovljena stara izmena i dalje uspeva, jer je već upisana.
  assert.equal((await change('prva', {})).status, 200);
});

test('sandučić otvara samo aktivan član, najviše deset na sat', { skip }, async () => {
  const { token } = await memberToken();
  const box = deriveMailbox(newSecret());
  const body = { id: box.id, token: box.token };
  const create = (extra, as = token) => call('POST', '/v1/mailboxes', { token: as, body: { ...body, ...extra } });
  assert.equal((await call('POST', '/v1/mailboxes', { body })).status, 401);
  await call('POST', '/admin/members/1/disable', { token: ADMIN });
  assert.equal((await create({})).status, 403);
  await call('POST', '/admin/members/1/enable', { token: ADMIN });

  assert.equal((await create({})).status, 201);
  // Isti telefon sme da ponovi zahtev, a drugi token ne može da preuzme sandučić.
  assert.equal((await create({})).status, 201);
  assert.equal((await create({ token: 'b'.repeat(43) })).status, 409);
  let last;
  for (let index = 0; index < 10; index += 1) last = await create({ id: 'kratko' });
  assert.equal(last.status, 429);
});
