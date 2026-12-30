import { createHash, randomBytes, randomInt, timingSafeEqual } from 'node:crypto';
import http from 'node:http';

// Slova i cifre koji se ne mešaju pri čitanju i kucanju (bez 0/O, 1/I/L).
const CODE_ALPHABET = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
const CODE_LENGTH = 8;
// Šta aplikacija sme da pošalje Claudeu. Sve ostalo se odbacuje.
const FORWARDED_FIELDS = ['model', 'max_tokens', 'system', 'messages', 'tools', 'tool_choice', 'output_config'];
// Aplikacija šalje najviše jednu sliku; ostalo je rezerva.
const MAX_IMAGES = 4;

// Gruba provera: da li adresa zaista postoji, pokaže tek poslat mejl.
const EMAIL = /^[^\s@<>,;:"]+@[^\s@<>,;:"]+\.[^\s@<>,;:".]{2,}$/;

// Sandučić: token je izveden iz tajne koju server nikad ne vidi (docs/mailbox.md).
const MAILBOX_TOKEN = /^[A-Za-z0-9_-]{43}$/;
const CHANGE_ID = /^[A-Za-z0-9_-]{1,64}$/;
const matches = (pattern, value) => typeof value === 'string' && pattern.test(value);
const SNAPSHOT_BYTES = 1024 * 1024;
const CHANGE_BYTES = 8 * 1024;

export const sha256 = (value) => createHash('sha256').update(value).digest('hex');

export function normalizeCode(code) {
  return String(code ?? '')
    .toUpperCase()
    .replace(/[^A-Z0-9]/g, '');
}

function newCode() {
  let code = '';
  for (let index = 0; index < CODE_LENGTH; index += 1) {
    code += CODE_ALPHABET[randomInt(CODE_ALPHABET.length)];
  }
  return code;
}

function sameSecret(given, expected) {
  const a = Buffer.from(sha256(given));
  const b = Buffer.from(sha256(expected));
  return timingSafeEqual(a, b);
}

class HttpError extends Error {
  constructor(status, type, message) {
    super(message);
    this.status = status;
    this.type = type;
  }
}

// Greške imaju isti oblik kao Anthropic-ove, pa ih aplikacija prikazuje istim kodom.
function send(response, status, body) {
  const text = JSON.stringify(body);
  response.writeHead(status, {
    'content-type': 'application/json; charset=utf-8',
    'content-length': Buffer.byteLength(text),
    'cache-control': 'no-store',
  });
  response.end(text);
}

function readJson(request, limit) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    let size = 0;
    request.on('data', (chunk) => {
      size += chunk.length;
      if (size > limit) {
        reject(new HttpError(413, 'request_too_large', 'Zahtev je prevelik.'));
        request.destroy();
        return;
      }
      chunks.push(chunk);
    });
    request.on('end', () => {
      try {
        const text = Buffer.concat(chunks).toString('utf8');
        const value = text ? JSON.parse(text) : {};
        if (value === null || typeof value !== 'object' || Array.isArray(value)) {
          throw new Error('not an object');
        }
        resolve(value);
      } catch {
        reject(new HttpError(400, 'invalid_request_error', 'Telo zahteva nije ispravan JSON.'));
      }
    });
    request.on('error', reject);
  });
}

function requestPath(url) {
  try {
    return new URL(url ?? '/', 'http://localhost').pathname;
  } catch {
    throw new HttpError(400, 'invalid_request_error', 'Adresa zahteva nije ispravna.');
  }
}

/**
 * Zaključan zapis: verzija, 12 bajtova, blokovi od 4096 i 16 bajtova provere. Server ne može da ga otvori,
 * ali po obliku odbija običan tekst, da greška u aplikaciji ne pošalje čitljive podatke.
 */
function sealedData(value, blocks) {
  const data = typeof value === 'string' ? Buffer.from(value, 'base64') : Buffer.alloc(0);
  const size = data.length - 29;
  if (data[0] !== 1 || size < 4096 || size % 4096 !== 0 || size > blocks || data.toString('base64') !== value) {
    throw new HttpError(400, 'invalid_request_error', 'Podaci nisu zaključani kako treba ili su preveliki.');
  }
  return data;
}

/**
 * Telo za Claudea, ili greška kad bi zahtev koštao mnogo više od običnog. Limit broji poruke, pa jedna ne sme da bude ogromna:
 * alati koje izvršava Anthropic (pretraga weba) naplaćuju se posebno, a dokument sa adrese ne vidi se u veličini zahteva.
 */
function affordableBody(forwarded, maxTextBytes) {
  const tools = forwarded.tools ?? [];
  if (!Array.isArray(tools) || !tools.every((tool) => tool && (tool.type === undefined || tool.type === 'custom'))) {
    throw new HttpError(400, 'invalid_request_error', 'Ovaj alat nije dozvoljen na serveru.');
  }
  let images = 0;
  let imageBytes = 0;
  const check = (content) => {
    if (!Array.isArray(content)) return;
    for (const block of content) {
      if (block?.type === 'tool_result') check(block.content);
      if (block?.source === undefined) continue;
      if (block.type !== 'image' || block.source?.type !== 'base64' || typeof block.source.data !== 'string') {
        throw new HttpError(400, 'invalid_request_error', 'Uz poruku može da ide samo slika.');
      }
      images += 1;
      imageBytes += Buffer.byteLength(block.source.data);
    }
  };
  check(forwarded.system);
  for (const message of forwarded.messages) check(message?.content);
  const text = JSON.stringify(forwarded);
  if (images > MAX_IMAGES || Buffer.byteLength(text) - imageBytes > maxTextBytes) {
    throw new HttpError(413, 'request_too_large', 'Zahtev je prevelik.');
  }
  return text;
}

function bearer(request) {
  const header = request.headers.authorization ?? '';
  return header.startsWith('Bearer ') ? header.slice(7).trim() : '';
}

/**
 * Adresa pošiljaoca. `trustProxy` je broj posrednika ispred servera: svaki dopisuje jednu adresu na kraj
 * zaglavlja, pa se čita toliko mesta od kraja. Ono što klijent sam upiše ostaje levo i ne računa se.
 */
export function clientAddress(request, trustProxy = 0) {
  const direct = request.socket.remoteAddress ?? '';
  if (trustProxy < 1) return direct;
  const hops = String(request.headers['x-forwarded-for'] ?? '')
    .split(',')
    .map((hop) => hop.trim())
    .filter(Boolean);
  return hops.at(-trustProxy) ?? hops[0] ?? direct;
}

/**
 * Pravi server. `store` su upiti nad bazom, `fetchImpl` se menja u testovima.
 * Server ne upisuje i ne loguje sadržaj poruka: pamti samo broj zahteva i tokena po članu.
 */
export function createApp({ config, store, fetchImpl = fetch, now = () => Date.now() }) {
  // Najviše deset u zadatom vremenu: na sat sa jedne adrese, na dan za jednog člana.
  const hour = 60 * 60 * 1000;
  function limitOfTen(period) {
    const times = new Map();
    const recent = (who) => (times.get(who) ?? []).filter((time) => now() - time < period);
    return {
      blocked: (who) => recent(who).length >= 10,
      note(who) {
        times.set(who, [...recent(who), now()]);
        // Adresa ne ostaje u memoriji kad joj istekne rok.
        setTimeout(() => recent(who).length === 0 && times.delete(who), period + 1000).unref();
      },
    };
  }
  // Kod kodova se broje samo pogrešni, a kod prijava za poziv svi pokušaji.
  const failedRedeems = limitOfTen(hour);
  const signups = limitOfTen(hour);
  const newMailboxes = limitOfTen(24 * hour);

  function requireAdmin(request) {
    const given = bearer(request);
    if (!given || !config.adminSecret || !sameSecret(given, config.adminSecret)) {
      throw new HttpError(401, 'authentication_error', 'Pogrešna admin lozinka.');
    }
  }

  async function redeem(request, response) {
    const address = clientAddress(request, config.trustProxy);
    if (failedRedeems.blocked(address)) {
      throw new HttpError(429, 'rate_limit_error', 'Previše pokušaja. Probaj ponovo za sat vremena.');
    }
    const body = await readJson(request, 2048);
    const code = normalizeCode(body.code);
    if (code.length !== CODE_LENGTH) {
      failedRedeems.note(address);
      throw new HttpError(400, 'invalid_request_error', 'Kod ima osam znakova.');
    }
    const token = randomBytes(32).toString('base64url');
    const member = await store.redeemInvite({ codeHash: sha256(code), tokenHash: sha256(token) });
    if (!member) {
      failedRedeems.note(address);
      throw new HttpError(404, 'not_found_error', 'Kod ne važi ili je već iskorišćen.');
    }
    send(response, 200, {
      token,
      name: member.name,
      daily_limit: member.daily_limit ?? config.dailyRequests,
    });
  }

  async function joinWaitlist(request, response) {
    // Formular je na sajtu, dakle na drugom domenu. Ruta ne koristi kolačiće ni token, pa sme svako da je pozove.
    response.setHeader('access-control-allow-origin', '*');
    const address = clientAddress(request, config.trustProxy);
    if (signups.blocked(address)) {
      throw new HttpError(429, 'rate_limit_error', 'Previše pokušaja. Probaj ponovo za sat vremena.');
    }
    signups.note(address);
    const body = await readJson(request, 2048);
    const email = typeof body.email === 'string' ? body.email.trim().toLowerCase() : '';
    if (email.length > 254 || !EMAIL.test(email)) {
      throw new HttpError(400, 'invalid_request_error', 'Email adresa nije ispravna.');
    }
    await store.joinWaitlist(email);
    send(response, 200, { ok: true });
  }

  async function memberFromToken(request) {
    const token = bearer(request);
    const member = token ? await store.memberByToken(sha256(token)) : null;
    if (!member) {
      throw new HttpError(401, 'authentication_error', 'Pristup nije odobren. Unesi pozivni kod ponovo.');
    }
    return member;
  }

  // I isključen član sme da obriše svoje podatke.
  async function deleteOwnAccount(request, response) {
    const member = await memberFromToken(request);
    await store.deleteMember(member.id);
    send(response, 200, { deleted: true });
  }

  async function requireMember(request) {
    const member = await memberFromToken(request);
    if (!member.active) {
      throw new HttpError(403, 'permission_error', 'Pristup je isključen. Javi se onome ko ti je dao kod.');
    }
    return member;
  }

  // Član samo dokazuje da sme da otvori sandučić. U memoriji ostaje koliko ih je otvorio, a koji su njegovi se ne pamti nigde.
  async function createMailbox(request, response) {
    const member = await requireMember(request);
    if (newMailboxes.blocked(member.id)) {
      throw new HttpError(429, 'rate_limit_error', 'Previše povezivanja za danas. Probaj ponovo sutra.');
    }
    newMailboxes.note(member.id);
    const body = await readJson(request, 2048);
    if (!matches(MAILBOX_TOKEN, body.token)) {
      throw new HttpError(400, 'invalid_request_error', 'Podaci za povezivanje nisu ispravni.');
    }
    if (!(await store.createMailbox(sha256(body.token)))) {
      throw new HttpError(503, 'api_error', 'Trenutno nema mesta za nova povezivanja. Probaj ponovo kasnije.');
    }
    send(response, 201, { ok: true });
  }

  async function mailbox(request, response, route) {
    if (route === 'POST /v1/mailbox') return createMailbox(request, response);

    // Token je i adresa sandučića, pa oznaka ne ostaje u zapisima hostinga. Pogrešan i istekao daju isti odgovor.
    // Proverava se pre čitanja tela: ko nema sandučić ne može da natera server da prima velike zahteve.
    const token = bearer(request);
    const tokenHash = sha256(token);
    if (!MAILBOX_TOKEN.test(token) || !(await store.hasMailbox(tokenHash))) {
      throw new HttpError(404, 'not_found_error', 'Veza sa računarom više ne važi. Poveži ga ponovo.');
    }

    if (route === 'GET /v1/mailbox') {
      const found = await store.readMailbox(tokenHash);
      send(response, 200, { snapshot: found?.snapshot?.toString('base64') ?? null, changes: found?.changes ?? [] });
    } else if (route === 'DELETE /v1/mailbox') {
      await store.deleteMailbox(tokenHash);
      send(response, 200, { ok: true });
    } else if (route === 'PUT /v1/mailbox/snapshot') {
      const body = await readJson(request, 2 * SNAPSHOT_BYTES);
      const data = sealedData(body.data, SNAPSHOT_BYTES);
      const applied = body.applied ?? [];
      if (!Array.isArray(applied) || !applied.every((item) => matches(CHANGE_ID, item))) {
        throw new HttpError(400, 'invalid_request_error', 'Spisak primenjenih izmena nije ispravan.');
      }
      if (!Number.isSafeInteger(body.revision) || body.revision < 1) {
        throw new HttpError(400, 'invalid_request_error', 'Redni broj preseka nije ispravan.');
      }
      if (!(await store.saveSnapshot({ tokenHash, revision: body.revision, data, applied }))) {
        throw new HttpError(409, 'invalid_request_error', 'Već je sačuvan noviji presek.');
      }
      send(response, 200, { ok: true });
    } else if (route === 'POST /v1/mailbox/changes') {
      const body = await readJson(request, 2 * CHANGE_BYTES);
      const data = sealedData(body.data, CHANGE_BYTES);
      if (!matches(CHANGE_ID, body.id)) {
        throw new HttpError(400, 'invalid_request_error', 'Izmena nema ispravnu oznaku.');
      }
      if (!(await store.addChange({ tokenHash, changeId: body.id, data }))) {
        throw new HttpError(429, 'rate_limit_error', 'Previše izmena čeka. Otvori Workfreak na telefonu da ih preuzme.');
      }
      send(response, 200, { ok: true });
    } else {
      throw new HttpError(404, 'not_found_error', 'Nepoznata adresa.');
    }
  }

  async function messages(request, response) {
    const member = await requireMember(request);
    const body = await readJson(request, config.maxBodyBytes);
    if (!config.allowedModels.includes(body.model)) {
      throw new HttpError(400, 'invalid_request_error', 'Ovaj model nije dozvoljen na serveru.');
    }
    if (!Array.isArray(body.messages) || body.messages.length === 0) {
      throw new HttpError(400, 'invalid_request_error', 'Zahtev nema poruke.');
    }
    const forwarded = {};
    for (const field of FORWARDED_FIELDS) {
      if (body[field] !== undefined) forwarded[field] = body[field];
    }
    const wanted = Number.isInteger(body.max_tokens) && body.max_tokens > 0 ? body.max_tokens : 700;
    forwarded.max_tokens = Math.min(wanted, config.maxTokensCap);
    const text = affordableBody(forwarded, config.maxTextBytes);

    const limit = member.daily_limit ?? config.dailyRequests;
    if (!(await store.takeRequest(member.id, limit, config.dailyTokens))) {
      throw new HttpError(429, 'rate_limit_error', 'Dnevni limit je potrošen. Sutra kreće iznova.');
    }

    let upstream;
    let payload;
    try {
      upstream = await fetchImpl(`${config.upstreamUrl}/v1/messages`, {
        method: 'POST',
        headers: {
          'content-type': 'application/json',
          'x-api-key': config.anthropicKey,
          'anthropic-version': '2023-06-01',
        },
        body: text,
        signal: AbortSignal.timeout(90_000),
      });
      payload = await upstream.json();
    } catch (error) {
      // Zahtev koji nije stigao do Claudea ne troši dnevni limit. Kad odgovor predugo traje, Claude je možda već radio, pa se broji.
      if (error?.name !== 'TimeoutError') await store.returnRequest(member.id);
      throw new HttpError(502, 'api_error', 'Claude trenutno nije dostupan. Pokušaj ponovo.');
    }

    if (upstream.status === 200) {
      const usage = payload?.usage ?? {};
      // Keširan ulaz se javlja odvojeno, a i on se plaća.
      const input = [usage.input_tokens, usage.cache_creation_input_tokens, usage.cache_read_input_tokens];
      await store.addTokens(member.id, input.reduce((sum, count) => sum + (Number(count) || 0), 0), Number(usage.output_tokens) || 0);
      send(response, 200, payload);
      return;
    }
    await store.returnRequest(member.id);
    // Greške sa naloga (ključ, kredit) nisu stvar člana: dobija opštu poruku, a razlog ide u log bez sadržaja.
    if (upstream.status === 401 || upstream.status === 403) {
      console.error(`upstream ${upstream.status}: ${payload?.error?.type ?? 'unknown'}`);
      throw new HttpError(502, 'api_error', 'Server nije dobro podešen. Javi se onome ko ti je dao kod.');
    }
    send(response, upstream.status, {
      type: 'error',
      error: {
        type: payload?.error?.type ?? 'api_error',
        message: payload?.error?.message ?? 'Claude je odbio zahtev.',
      },
    });
  }

  async function admin(request, response, path) {
    requireAdmin(request);
    if (request.method === 'POST' && path === '/admin/invites') {
      const body = await readJson(request, 2048);
      const name = String(body.name ?? '').trim().slice(0, 60);
      if (!name) throw new HttpError(400, 'invalid_request_error', 'Navedi ime osobe (name).');
      const dailyLimit = Number.isInteger(body.daily_limit) && body.daily_limit > 0 ? body.daily_limit : null;
      const code = newCode();
      const invite = await store.createInvite({ name, codeHash: sha256(code), dailyLimit, days: config.inviteDays });
      send(response, 201, {
        code: `${code.slice(0, 4)}-${code.slice(4)}`,
        name,
        daily_limit: dailyLimit ?? config.dailyRequests,
        expires_at: invite.expires_at,
      });
      return;
    }
    if (request.method === 'GET' && path === '/admin/members') {
      const [members, invites] = await Promise.all([store.members(), store.pendingInvites()]);
      send(response, 200, {
        default_daily_limit: config.dailyRequests,
        members: members.map((row) => ({
          id: Number(row.id),
          name: row.name,
          active: row.active,
          daily_limit: row.daily_limit ?? config.dailyRequests,
          created_at: row.created_at,
          today: {
            requests: row.today_requests,
            input_tokens: Number(row.today_input),
            output_tokens: Number(row.today_output),
          },
          month: {
            requests: row.month_requests,
            input_tokens: Number(row.month_input),
            output_tokens: Number(row.month_output),
          },
        })),
        pending_invites: invites.map((row) => ({
          id: Number(row.id),
          name: row.name,
          daily_limit: row.daily_limit ?? config.dailyRequests,
          expires_at: row.expires_at,
        })),
      });
      return;
    }
    if (request.method === 'GET' && path === '/admin/waitlist') {
      const rows = await store.waitlist();
      send(response, 200, {
        waitlist: rows.map((row) => ({ id: Number(row.id), email: row.email, created_at: row.created_at })),
      });
      return;
    }
    const signup = path.match(/^\/admin\/waitlist\/(\d+)$/);
    if (request.method === 'DELETE' && signup) {
      const found = await store.leaveWaitlist(Number(signup[1]));
      if (!found) throw new HttpError(404, 'not_found_error', 'Nema prijave sa tim brojem.');
      send(response, 200, { id: Number(signup[1]), deleted: true });
      return;
    }
    const removed = path.match(/^\/admin\/members\/(\d+)$/);
    if (request.method === 'DELETE' && removed) {
      const found = await store.deleteMember(Number(removed[1]));
      if (!found) throw new HttpError(404, 'not_found_error', 'Nema člana sa tim brojem.');
      send(response, 200, { id: Number(removed[1]), deleted: true });
      return;
    }
    const toggle = path.match(/^\/admin\/members\/(\d+)\/(disable|enable)$/);
    if (request.method === 'POST' && toggle) {
      const found = await store.setActive(Number(toggle[1]), toggle[2] === 'enable');
      if (!found) throw new HttpError(404, 'not_found_error', 'Nema člana sa tim brojem.');
      send(response, 200, { id: Number(toggle[1]), active: toggle[2] === 'enable' });
      return;
    }
    throw new HttpError(404, 'not_found_error', 'Nepoznata admin ruta.');
  }

  return http.createServer(async (request, response) => {
    // Adresa stiže spolja i može da bude neispravna (na primer „//“), pa se i ona čita unutar `try`:
    // greška pre njega ne bi imala ko da uhvati i oborila bi ceo proces.
    let path = '';
    try {
      path = requestPath(request.url);
      if (request.method === 'GET' && path === '/health') {
        send(response, 200, { ok: true });
      } else if (request.method === 'POST' && path === '/v1/redeem') {
        await redeem(request, response);
      } else if (request.method === 'POST' && path === '/v1/waitlist') {
        await joinWaitlist(request, response);
      } else if (request.method === 'POST' && path === '/v1/messages') {
        await messages(request, response);
      } else if (request.method === 'DELETE' && path === '/v1/member') {
        await deleteOwnAccount(request, response);
      } else if (path === '/v1/mailbox' || path.startsWith('/v1/mailbox/')) {
        await mailbox(request, response, `${request.method} ${path}`);
      } else if (path.startsWith('/admin/')) {
        await admin(request, response, path);
      } else {
        throw new HttpError(404, 'not_found_error', 'Nepoznata adresa.');
      }
    } catch (error) {
      if (response.headersSent) {
        response.end();
        return;
      }
      if (error instanceof HttpError) {
        send(response, error.status, { type: 'error', error: { type: error.type, message: error.message } });
      } else {
        // U log ide samo vrsta greške, nikad telo zahteva.
        console.error(`${request.method} ${path}: ${error?.name ?? 'Error'}: ${error?.message ?? ''}`);
        send(response, 500, { type: 'error', error: { type: 'api_error', message: 'Greška na serveru.' } });
      }
    }
  });
}
