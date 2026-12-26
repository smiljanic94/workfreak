import { randomUUID } from 'node:crypto';

import { deriveMailbox, openChange, openSnapshot, sealChange } from './crypto.js';

/** Sandučića više nema: telefon je prekinuo vezu ili se dugo nije javio. */
export class PairingLost extends Error {}

/** Adresa servera bez kose crte na kraju. Dozvoljen je samo https, osim na ovom računaru. */
export function serverAddress(text) {
  let url;
  try {
    url = new URL(text);
  } catch {
    throw new Error('Adresa servera nije ispravna. Primer: https://api.example.com');
  }
  const local = ['localhost', '127.0.0.1'].includes(url.hostname);
  if (url.protocol !== 'https:' && !(local && url.protocol === 'http:')) {
    throw new Error('Adresa servera mora da počinje sa https://');
  }
  return url.origin;
}

/**
 * Računareva strana sandučića: čita presek i izmene koje čekaju, i ostavlja nove izmene.
 * Zaključavanje i otključavanje se dešava ovde, pa kroz mrežu ide samo zaključan zapis.
 */
export function createMailbox({ secret, server, fetchImpl = fetch }) {
  const keys = deriveMailbox(secret);
  const base = serverAddress(server);

  async function call(method, path, body) {
    // Telo se čita u istom pokušaju, pa se i prekid usred odgovora ponavlja.
    const send = async () => {
      const response = await fetchImpl(`${base}/v1/mailbox${path}`, {
        method,
        headers: { authorization: `Bearer ${keys.token}`, ...(body ? { 'content-type': 'application/json' } : {}) },
        body: body ? JSON.stringify(body) : undefined,
        signal: AbortSignal.timeout(15_000),
        redirect: 'error',
      });
      return { status: response.status, ok: response.ok, text: await response.text() };
    };
    let response;
    try {
      response = await send();
    } catch {
      // Ponavljanje je bezbedno: izmena nosi istu oznaku, pa je server upisuje jednom.
      try {
        response = await send();
      } catch {
        throw new Error('Workfreak server is not reachable. Check the internet connection and try again.');
      }
    }
    if (response.status === 404) throw new PairingLost();
    let json = null;
    try {
      json = JSON.parse(response.text);
    } catch {
      // Ispod se javlja razumljiva greška.
    }
    if (!response.ok) throw new Error(json?.error?.message ?? `Workfreak server answered ${response.status}.`);
    // Pogrešna adresa često vrati običnu stranicu; to ne sme da izgleda kao sandučić.
    if (path === '' && method === 'GET' ? !Array.isArray(json?.changes) : json?.ok !== true) {
      throw new Error(`${base} did not answer like a Workfreak server. Check the server address.`);
    }
    return json;
  }

  return {
    async read() {
      const { snapshot, changes } = await call('GET', '');
      return {
        snapshot: snapshot ? openSnapshot(keys, Buffer.from(snapshot, 'base64')) : null,
        changes: changes.map((item) => openChange(keys, item.id, Buffer.from(item.data, 'base64'))),
      };
    },
    async add(change) {
      const id = randomUUID();
      await call('POST', '/changes', { id, data: sealChange(keys, id, change).toString('base64') });
    },
    async remove() {
      await call('DELETE', '');
    },
    /** Da li je telefon već otvorio sandučić. */
    async exists() {
      try {
        await call('GET', '');
        return true;
      } catch (error) {
        if (error instanceof PairingLost) return false;
        throw error;
      }
    },
  };
}
