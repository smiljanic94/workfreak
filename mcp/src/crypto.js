import { createCipheriv, createDecipheriv, hkdfSync, randomBytes } from 'node:crypto';

// Format je opisan u docs/mailbox.md. Telefon ga čita istim pravilima (CryptoKit),
// pa svaka izmena ovde traži novu verziju i nove primere u test/vectors.json.
const VERSION = 1;
const PREFIX = `workfreak-mailbox/${VERSION}`;
const NONCE_BYTES = 12;
const TAG_BYTES = 16;
const BLOCK_BYTES = 4096;
export const SECRET_BYTES = 32;

export function newSecret() {
  return randomBytes(SECRET_BYTES);
}

/**
 * Sve što dve strane dele izvodi se iz jedne tajne sa QR koda.
 * Server dobija samo `id` i `token`; iz njih se tajna i ključevi ne mogu izračunati.
 */
export function deriveMailbox(secret) {
  if (!(secret instanceof Uint8Array) || secret.length !== SECRET_BYTES) {
    throw new Error('Tajna za povezivanje nije ispravna.');
  }
  const derive = (name, length) => Buffer.from(hkdfSync('sha256', secret, '', `${PREFIX}/${name}`, length));
  return {
    id: derive('id', 16).toString('base64url'),
    token: derive('token', 32).toString('base64url'),
    snapshotKey: derive('snapshot-key', 32),
    changeKey: derive('change-key', 32),
  };
}

// Namena i oznaka ulaze u proveru: server ne može da podmetne izmenu kao presek stanja, ni jednu izmenu pod oznakom druge.
const snapshotLabel = (mailbox) => Buffer.from(`${PREFIX}/snapshot/${mailbox.id}`);
const changeLabel = (mailbox, changeId) => Buffer.from(`${PREFIX}/change/${mailbox.id}/${changeId}`);

function seal(key, label, value) {
  const text = Buffer.from(JSON.stringify(value), 'utf8');
  // Razmaci na kraju ne menjaju JSON, a dužina više ne odaje koliko je obroka upisano.
  const padded = Buffer.alloc(Math.ceil(text.length / BLOCK_BYTES) * BLOCK_BYTES, ' ');
  text.copy(padded);
  const nonce = randomBytes(NONCE_BYTES);
  const cipher = createCipheriv('aes-256-gcm', key, nonce, { authTagLength: TAG_BYTES });
  cipher.setAAD(label);
  return Buffer.concat([Buffer.from([VERSION]), nonce, cipher.update(padded), cipher.final(), cipher.getAuthTag()]);
}

function open(key, label, sealed) {
  const data = Buffer.from(sealed);
  if (data[0] !== VERSION) {
    throw new Error('Podaci su u nepoznatom formatu. Ažuriraj Workfreak na telefonu i na računaru.');
  }
  if (data.length < 1 + NONCE_BYTES + TAG_BYTES) {
    throw new Error('Podaci nisu mogli da se otključaju.');
  }
  const nonce = data.subarray(1, 1 + NONCE_BYTES);
  const decipher = createDecipheriv('aes-256-gcm', key, nonce, { authTagLength: TAG_BYTES });
  decipher.setAAD(label);
  decipher.setAuthTag(data.subarray(-TAG_BYTES));
  try {
    const text = Buffer.concat([decipher.update(data.subarray(1 + NONCE_BYTES, -TAG_BYTES)), decipher.final()]);
    return JSON.parse(text.toString('utf8'));
  } catch {
    // Izvorna greška bi mogla da sadrži deo otključanog teksta.
    throw new Error('Podaci nisu mogli da se otključaju.');
  }
}

export const sealSnapshot = (mailbox, value) => seal(mailbox.snapshotKey, snapshotLabel(mailbox), value);
export const openSnapshot = (mailbox, sealed) => open(mailbox.snapshotKey, snapshotLabel(mailbox), sealed);
export const sealChange = (mailbox, changeId, value) => seal(mailbox.changeKey, changeLabel(mailbox, changeId), value);
export const openChange = (mailbox, changeId, sealed) => open(mailbox.changeKey, changeLabel(mailbox, changeId), sealed);
