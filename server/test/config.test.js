import assert from 'node:assert/strict';
import { test } from 'node:test';

import { loadConfig, missingSettings } from '../src/config.js';
import { sslOptions } from '../src/db.js';
import { clientAddress } from '../src/server.js';

const request = (forwarded) => ({
  headers: forwarded ? { 'x-forwarded-for': forwarded } : {},
  socket: { remoteAddress: '10.0.0.1' },
});

test('bez TRUST_PROXY zaglavlje x-forwarded-for se ne gleda', () => {
  assert.equal(clientAddress(request('1.1.1.1')), '10.0.0.1');
});

test('TRUST_PROXY čita adresu koju je dopisao posrednik, ne onu koju je upisao klijent', () => {
  assert.equal(clientAddress(request('6.6.6.6, 2.2.2.2'), 1), '2.2.2.2');
  assert.equal(clientAddress(request('6.6.6.6, 2.2.2.2, 3.3.3.3'), 2), '2.2.2.2');
  assert.equal(clientAddress(request(), 1), '10.0.0.1');
});

test('DATABASE_SSL bira način, a prazno zadržava izbor po adresi', () => {
  const remote = 'postgres://u:p@db.example.com/x';
  assert.equal(sslOptions(remote, 'disable'), false);
  assert.deepEqual(sslOptions(remote, 'require'), { rejectUnauthorized: false });
  assert.deepEqual(sslOptions(remote, 'verify'), { rejectUnauthorized: true });
  assert.deepEqual(sslOptions(remote), { rejectUnauthorized: false });
  assert.equal(sslOptions('postgres://u:p@localhost/x'), false);
});

test('nepoznat DATABASE_SSL zaustavlja pokretanje', () => {
  const env = { DATABASE_URL: 'x', ANTHROPIC_API_KEY: 'x', ADMIN_SECRET: 'x'.repeat(24) };
  assert.deepEqual(missingSettings(loadConfig(env)), []);
  assert.equal(missingSettings(loadConfig({ ...env, DATABASE_SSL: 'on' })).length, 1);
});
