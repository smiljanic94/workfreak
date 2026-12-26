#!/usr/bin/env node
import { hostname } from 'node:os';
import { setTimeout as wait } from 'node:timers/promises';
import { parseArgs } from 'node:util';

import { serveStdio } from '@modelcontextprotocol/server/stdio';
import qrcode from 'qrcode-terminal';

import { newSecret } from '../src/crypto.js';
import { createDemoMailbox } from '../src/demo.js';
import { createMailbox, PairingLost, serverAddress } from '../src/mailbox.js';
import { defaultStore, pairingText } from '../src/pairing.js';
import { createServer, createTools } from '../src/tools.js';

const HELP = `Workfreak za agente na ovom računaru.

  workfreak-mcp pair --server https://api.example.com   poveži telefon
  workfreak-mcp status                                  proveri vezu
  workfreak-mcp unpair                                  prekini vezu i obriši podatke sa servera
  workfreak-mcp demo                                    MCP sa izmišljenim podacima, za probu
  workfreak-mcp                                         MCP za agenta; pokreće ga agent, ne ti`;

const store = defaultStore();

function serve(connect) {
  // Izlaz pripada protokolu: ništa se ne ispisuje na njega.
  const tools = createTools({ connect });
  serveStdio(() => createServer({ tools }));
}

async function pair(server) {
  const previous = await store.load();
  const address = server ?? previous?.server ?? process.env.WORKFREAK_SERVER;
  if (!address) throw new Error('Navedi adresu servera: workfreak-mcp pair --server https://api.example.com');
  const pairing = { secret: newSecret(), server: serverAddress(address) };
  const mailbox = createMailbox(pairing);
  // Nedostupan server se javlja odmah, pre koda.
  await mailbox.exists();

  console.log('U aplikaciji Workfreak otvori Nalog → Agenti → Poveži računar i skeniraj kod.');
  console.log('Kod je ključ za tvoje podatke: ne šalji ga i ne slikaj ga.\n');
  qrcode.generate(pairingText(pairing.secret, hostname().replace(/\.local$/, '')), { small: true });
  console.log('\nČekam telefon, najviše pet minuta…');

  for (const until = Date.now() + 5 * 60_000; Date.now() < until; await wait(3000)) {
    // Kratak prekid mreže ne sme da poništi kod koji je već na ekranu.
    if (!(await mailbox.exists().catch(() => false))) continue;
    await store.save(pairing);
    // Stara veza se briše tek kad nova radi.
    if (previous) await createMailbox(previous).remove().catch(() => {});
    console.log('Povezano. Agent sada može da čita ono što telefon podeli.');
    return;
  }
  throw new Error('Telefon se nije javio. Pokreni komandu ponovo za nov kod.');
}

async function status() {
  const pairing = await store.load();
  if (!pairing) return console.log('Računar nije povezan. Pokreni: workfreak-mcp pair');
  try {
    const { snapshot, changes } = await createMailbox(pairing).read();
    if (!snapshot) return console.log('Povezano, ali telefon još nije podelio podatke. Otvori Workfreak na telefonu.');
    console.log(`Povezano. Telefon je podatke podelio ${new Date(snapshot.made_at).toLocaleString('sr-Latn-RS')}.`);
    if (changes.length > 0) console.log(`Izmena koje čekaju telefon: ${changes.length}.`);
  } catch (error) {
    if (!(error instanceof PairingLost)) throw error;
    console.log('Veza više ne važi. Pokreni: workfreak-mcp pair');
  }
}

async function unpair() {
  const pairing = await store.load();
  if (!pairing) return console.log('Računar nije povezan.');
  try {
    await createMailbox(pairing).remove();
  } catch (error) {
    // Ključ se briše i bez servera. Zaključan sandučić tada ostaje dok ga telefon ne prekine.
    if (!(error instanceof PairingLost)) console.error('Server nije dostupan. Prekini vezu i u aplikaciji na telefonu.');
  }
  await store.clear();
  console.log('Veza je prekinuta i ključ je obrisan sa ovog računara.');
}

try {
  const { values, positionals } = parseArgs({
    allowPositionals: true,
    options: { server: { type: 'string' }, help: { type: 'boolean', short: 'h' } },
  });
  const [command] = positionals;
  if (values.help) {
    console.log(HELP);
  } else if (command === undefined) {
    serve(async () => {
      const pairing = await store.load();
      return pairing && createMailbox(pairing);
    });
  } else if (command === 'demo') {
    const mailbox = createDemoMailbox();
    serve(async () => mailbox);
  } else if (command === 'pair') {
    await pair(values.server);
  } else if (command === 'status') {
    await status();
  } else if (command === 'unpair') {
    await unpair();
  } else {
    console.error(HELP);
    process.exitCode = 1;
  }
} catch (error) {
  console.error(error.message);
  process.exitCode = 1;
}
