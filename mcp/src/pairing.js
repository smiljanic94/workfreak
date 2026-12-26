import { execFile, spawn } from 'node:child_process';
import { chmod, mkdir, readFile, rm, writeFile } from 'node:fs/promises';
import { homedir, platform } from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { promisify } from 'node:util';

import { SECRET_BYTES } from './crypto.js';

const run = promisify(execFile);
const ACCOUNT = 'mailbox';

/** Komanda koja zaista radi na ovom računaru, za poruke korisniku i agentu. */
export const COMMAND = `node "${fileURLToPath(new URL('../bin/workfreak-mcp.js', import.meta.url))}"`;

const encode = ({ secret, server }) =>
  Buffer.from(JSON.stringify({ secret: Buffer.from(secret).toString('base64url'), server })).toString('base64url');

function decode(text) {
  try {
    const { secret, server } = JSON.parse(Buffer.from(text.trim(), 'base64url').toString('utf8'));
    const bytes = Buffer.from(secret, 'base64url');
    return bytes.length === SECRET_BYTES && typeof server === 'string' ? { secret: bytes, server } : null;
  } catch {
    return null;
  }
}

/** Keychain na Macu. Tajna ide alatu `security` preko ulaza, da se ne vidi u spisku procesa. */
export function keychainStore(service = 'me.workfreak.mcp') {
  const item = ['-s', service, '-a', ACCOUNT];
  const store = {
    async load() {
      try {
        const { stdout } = await run('security', ['find-generic-password', ...item, '-w']);
        return decode(stdout);
      } catch (error) {
        // 44: takve stavke nema.
        if (error.code === 44) return null;
        throw new Error('Keychain is locked or refused access. Ask the user to unlock the Mac and allow it.');
      }
    },
    async save(pairing) {
      await new Promise((resolve, reject) => {
        const child = spawn('security', ['-i'], { stdio: ['pipe', 'ignore', 'ignore'] });
        child.on('error', reject);
        child.on('close', resolve);
        child.stdin.end(`add-generic-password -U -s ${service} -a ${ACCOUNT} -w ${encode(pairing)}\n`);
      });
      // `security -i` ne javlja pouzdano grešku, pa se upis proverava čitanjem.
      const saved = await store.load();
      if (!saved?.secret.equals(Buffer.from(pairing.secret))) throw new Error('Veza nije mogla da se sačuva u Keychain.');
    },
    async clear() {
      await run('security', ['delete-generic-password', ...item]).catch((error) => {
        if (error.code !== 44) throw new Error('Veza nije mogla da se obriše iz Keychain-a.');
      });
    },
  };
  return store;
}

/** Van Maca: fajl koji može da čita samo korisnik. */
export function fileStore(file = path.join(process.env.XDG_CONFIG_HOME ?? path.join(homedir(), '.config'), 'workfreak', 'mailbox')) {
  return {
    load: async () => decode(await readFile(file, 'utf8').catch(() => '')),
    async save(pairing) {
      await mkdir(path.dirname(file), { recursive: true, mode: 0o700 });
      await writeFile(file, encode(pairing), { mode: 0o600 });
      // Prava iz `writeFile` važe samo za nov fajl.
      await chmod(file, 0o600);
    },
    clear: () => rm(file, { force: true }),
  };
}

export const defaultStore = () => (platform() === 'darwin' ? keychainStore() : fileStore());

/** Ono što telefon čita sa ekrana: tajna i ime računara za spisak u aplikaciji. */
export const pairingText = (secret, computer) =>
  `workfreak-pair:1:${Buffer.from(secret).toString('base64url')}:${encodeURIComponent(computer.slice(0, 40))}`;
