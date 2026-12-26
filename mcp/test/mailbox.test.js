import assert from 'node:assert/strict';
import { mkdtemp, readFile, rm, stat } from 'node:fs/promises';
import { platform, tmpdir } from 'node:os';
import path from 'node:path';
import { after, before, test } from 'node:test';

import { createApp, sha256 } from '../../server/src/server.js';
import { loadConfig } from '../../server/src/config.js';
import { deriveMailbox, newSecret, openChange, sealSnapshot } from '../src/crypto.js';
import { createDemoMailbox } from '../src/demo.js';
import { createMailbox, PairingLost, serverAddress } from '../src/mailbox.js';
import { fileStore, keychainStore, pairingText } from '../src/pairing.js';

// Prave rute servera, a umesto baze mapa. Upite nad pravom bazom proverava folder server.
const boxes = new Map();
const store = {
  memberByToken: async (hash) => (hash === sha256('clan') ? { id: 1, active: true } : null),
  createMailbox: async (hash) => Boolean(boxes.set(hash, { snapshot: null, changes: [] })),
  hasMailbox: async (hash) => boxes.has(hash),
  readMailbox: async (hash) => boxes.get(hash),
  saveSnapshot: async ({ tokenHash, data, applied }) => {
    const box = boxes.get(tokenHash);
    box.snapshot = data;
    box.changes = box.changes.filter((item) => !applied.includes(item.id));
    return true;
  },
  addChange: async ({ tokenHash, changeId, data }) => {
    const { changes } = boxes.get(tokenHash);
    if (!changes.some((item) => item.id === changeId)) changes.push({ id: changeId, data: data.toString('base64') });
    return true;
  },
  deleteMailbox: async (hash) => boxes.delete(hash),
};
let app;
let server;

before(async () => {
  app = createApp({ config: loadConfig({}), store });
  await new Promise((resolve) => app.listen(0, '127.0.0.1', resolve));
  server = `http://127.0.0.1:${app.address().port}`;
});
after(() => {
  app.closeAllConnections();
  return new Promise((resolve) => app.close(resolve));
});

/** Telefon: otvara sandučić, čuva presek i preuzima izmene. */
function fakePhone(secret) {
  const keys = deriveMailbox(secret);
  let revision = 0;
  const call = (method, route, token, body) =>
    fetch(`${server}/v1/mailbox${route}`, {
      method,
      headers: { authorization: `Bearer ${token}` },
      body: body && JSON.stringify(body),
    }).then((response) => response.json());
  return {
    open: () => call('POST', '', 'clan', { token: keys.token }),
    save: (snapshot, applied = []) =>
      call('PUT', '/snapshot', keys.token, {
        data: sealSnapshot(keys, snapshot).toString('base64'),
        applied,
        revision: (revision += 1),
      }),
    changes: async () =>
      (await call('GET', '', keys.token)).changes.map((item) => ({
        id: item.id,
        value: openChange(keys, item.id, Buffer.from(item.data, 'base64')),
      })),
  };
}

test('računar i telefon razmenjuju podatke preko pravih ruta', async () => {
  const secret = newSecret();
  const phone = fakePhone(secret);
  const computer = createMailbox({ secret, server });
  assert.equal(await computer.exists(), false);
  await phone.open();
  assert.equal(await computer.exists(), true);
  assert.deepEqual(await computer.read(), { snapshot: null, changes: [] });

  const { snapshot } = await createDemoMailbox().read();
  await phone.save(snapshot);
  assert.deepEqual((await computer.read()).snapshot, snapshot);

  const change = { action: 'delete_meal', meal_id: 'demo-0-1' };
  await computer.add(change);
  const [waiting] = await phone.changes();
  assert.deepEqual(waiting.value, change);
  await phone.save({ ...snapshot, days: [] }, [waiting.id]);
  assert.deepEqual((await computer.read()).changes, []);

  await computer.remove();
  await assert.rejects(computer.read(), PairingLost);
});

test('kad odgovor ne stigne, ponovljena izmena se upisuje jednom', async () => {
  const secret = newSecret();
  const phone = fakePhone(secret);
  await phone.open();
  let calls = 0;
  const computer = createMailbox({
    secret,
    server,
    fetchImpl: async (...input) => {
      calls += 1;
      const response = await fetch(...input);
      if (calls === 1) throw new Error('veza je pukla posle upisa');
      return response;
    },
  });
  await computer.add({ action: 'delete_meal', meal_id: 'x' });
  assert.equal(calls, 2);
  assert.equal((await phone.changes()).length, 1);
});

test('odgovor koji nije od Workfreak servera nije sandučić', async () => {
  for (const body of ['<html>Dobro došli</html>', '{}', 'null', '']) {
    const computer = createMailbox({ secret: newSecret(), server, fetchImpl: async () => new Response(body) });
    await assert.rejects(computer.exists(), /server address/);
    await assert.rejects(computer.read(), /server address/);
    await assert.rejects(computer.add({}), /server address/);
  }
});

test('tajna i ključevi ne izlaze sa računara', async () => {
  const secret = newSecret();
  await fakePhone(secret).open();
  const sent = [];
  const computer = createMailbox({
    secret,
    server,
    fetchImpl: (url, init) => {
      sent.push(url + JSON.stringify(init));
      return fetch(url, init);
    },
  });
  await computer.add({ action: 'log_meal', meal: { name: 'Piletina' } });
  const keys = deriveMailbox(secret);
  for (const hidden of [secret, keys.snapshotKey, keys.changeKey]) {
    for (const form of ['base64', 'base64url', 'hex']) assert.ok(!sent.join().includes(hidden.toString(form)));
  }
  assert.ok(!sent.join().includes('Piletina') && !sent.join().includes(keys.id));
});

test('adresa servera mora da bude https', () => {
  assert.equal(serverAddress('https://api.example.com/'), 'https://api.example.com');
  assert.equal(serverAddress('http://127.0.0.1:8080'), 'http://127.0.0.1:8080');
  assert.throws(() => serverAddress('http://api.example.com'), /https/);
  assert.throws(() => serverAddress('api'), /ispravna/);
});

test('veza se čuva u fajlu koji čita samo korisnik', async () => {
  const folder = await mkdtemp(path.join(tmpdir(), 'workfreak-'));
  try {
    const file = path.join(folder, 'podfolder', 'mailbox');
    await checkStore(fileStore(file));
    await fileStore(file).save({ secret: newSecret(), server });
    if (platform() !== 'win32') assert.equal((await stat(file)).mode & 0o777, 0o600);
    assert.ok(!(await readFile(file, 'utf8')).includes('http'));
  } finally {
    await rm(folder, { recursive: true });
  }
});

// Posebno ime stavke, da test nikad ne dotakne pravu vezu.
test('veza se čuva u Keychain-u', { skip: platform() !== 'darwin' }, async () => {
  await checkStore(keychainStore(`me.workfreak.mcp.test.${process.pid}`));
});

async function checkStore(pairings) {
  try {
    assert.equal(await pairings.load(), null);
    for (const secret of [newSecret(), newSecret()]) {
      await pairings.save({ secret, server });
      assert.deepEqual(await pairings.load(), { secret, server });
    }
  } finally {
    await pairings.clear();
  }
  assert.equal(await pairings.load(), null);
  await pairings.clear();
}

test('kod za telefon nosi tajnu i ime računara', () => {
  const secret = newSecret();
  const [kind, version, key, name] = pairingText(secret, 'Kućni Mac: 2').split(':');
  assert.deepEqual([kind, version, decodeURIComponent(name)], ['workfreak-pair', '1', 'Kućni Mac: 2']);
  assert.ok(Buffer.from(key, 'base64url').equals(secret));
});
