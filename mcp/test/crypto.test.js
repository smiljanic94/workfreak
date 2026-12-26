import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';

import { deriveMailbox, newSecret, openChange, openSnapshot, sealChange, sealSnapshot } from '../src/crypto.js';

const vectors = JSON.parse(readFileSync(new URL('./vectors.json', import.meta.url), 'utf8'));
const mailbox = deriveMailbox(newSecret());

test('zajednički primeri daju iste ključeve i otključavaju se', () => {
  const known = deriveMailbox(Buffer.from(vectors.secret, 'base64url'));
  assert.equal(known.id, vectors.id);
  assert.equal(known.token, vectors.token);
  assert.equal(known.snapshotKey.toString('base64url'), vectors.snapshot_key);
  assert.equal(known.changeKey.toString('base64url'), vectors.change_key);
  assert.deepEqual(openSnapshot(known, Buffer.from(vectors.snapshot.sealed, 'base64')), vectors.snapshot.value);
  assert.deepEqual(
    openChange(known, vectors.change.id, Buffer.from(vectors.change.sealed, 'base64')),
    vectors.change.value,
  );
});

test('isto zaključano dva puta izgleda različito, a dužina ne odaje sadržaj', () => {
  const small = sealSnapshot(mailbox, { meals: [] });
  const again = sealSnapshot(mailbox, { meals: [] });
  const bigger = sealSnapshot(mailbox, { meals: Array.from({ length: 20 }, () => 'Piletina i pirinač') });
  assert.notDeepEqual(small, again);
  assert.equal(small.length, 4096 + 29);
  assert.equal(bigger.length, small.length);
  assert.equal(sealSnapshot(mailbox, 'a'.repeat(4094)).length, 4096 + 29);
  assert.equal(sealSnapshot(mailbox, 'a'.repeat(4095)).length, 8192 + 29);
});

test('druga tajna, druga namena i druga oznaka ne otključavaju', () => {
  const change = sealChange(mailbox, 'prva', { name: 'Piletina' });
  assert.deepEqual(openChange(mailbox, 'prva', change), { name: 'Piletina' });
  assert.throws(() => openChange(mailbox, 'druga', change), /otključaju/);
  assert.throws(() => openSnapshot(mailbox, change), /otključaju/);
  assert.throws(() => openChange(deriveMailbox(newSecret()), 'prva', change), /otključaju/);
});

test('izmenjen, skraćen i nepoznat zapis se odbija', () => {
  const sealed = sealSnapshot(mailbox, { meals: [] });
  for (const at of [1, 20, sealed.length - 1]) {
    const changed = Buffer.from(sealed);
    changed[at] ^= 1;
    assert.throws(() => openSnapshot(mailbox, changed), /otključaju/);
  }
  assert.throws(() => openSnapshot(mailbox, sealed.subarray(0, 20)), /otključaju/);
  assert.throws(() => openSnapshot(mailbox, Buffer.concat([Buffer.from([2]), sealed.subarray(1)])), /nepoznatom/);
  assert.throws(() => openSnapshot(mailbox, Buffer.alloc(0)), /nepoznatom/);
});

test('tajna pogrešne dužine se odbija', () => {
  assert.throws(() => deriveMailbox(Buffer.alloc(16)), /nije ispravna/);
  assert.throws(() => deriveMailbox('tekst'), /nije ispravna/);
});
