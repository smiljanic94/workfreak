import { createHash, randomBytes, randomInt, timingSafeEqual } from 'node:crypto';
import http from 'node:http';

// Slova i cifre koji se ne mešaju pri čitanju i kucanju (bez 0/O, 1/I/L).
const CODE_ALPHABET = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
const CODE_LENGTH = 8;
// Šta aplikacija sme da pošalje Claudeu. Sve ostalo se odbacuje.
const FORWARDED_FIELDS = ['model', 'max_tokens', 'system', 'messages', 'tools', 'tool_choice', 'output_config'];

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
  const redeemAttempts = new Map();

  // Najviše deset pogrešnih kodova na sat sa jedne adrese; ispravan unos se ne broji.
  const hour = 60 * 60 * 1000;
  const recentFailures = (address) => (redeemAttempts.get(address) ?? []).filter((time) => now() - time < hour);
  function redeemBlocked(address) {
    return recentFailures(address).length >= 10;
  }
  function noteFailedRedeem(address) {
    redeemAttempts.set(address, [...recentFailures(address), now()]);
  }

  function requireAdmin(request) {
    const given = bearer(request);
    if (!given || !config.adminSecret || !sameSecret(given, config.adminSecret)) {
      throw new HttpError(401, 'authentication_error', 'Pogrešna admin lozinka.');
    }
  }

  async function redeem(request, response) {
    const address = clientAddress(request, config.trustProxy);
    if (redeemBlocked(address)) {
      throw new HttpError(429, 'rate_limit_error', 'Previše pokušaja. Probaj ponovo za sat vremena.');
    }
    const body = await readJson(request, 2048);
    const code = normalizeCode(body.code);
    if (code.length !== CODE_LENGTH) {
      noteFailedRedeem(address);
      throw new HttpError(400, 'invalid_request_error', 'Kod ima osam znakova.');
    }
    const token = randomBytes(32).toString('base64url');
    const member = await store.redeemInvite({ codeHash: sha256(code), tokenHash: sha256(token) });
    if (!member) {
      noteFailedRedeem(address);
      throw new HttpError(404, 'not_found_error', 'Kod ne važi ili je već iskorišćen.');
    }
    send(response, 200, {
      token,
      name: member.name,
      daily_limit: member.daily_limit ?? config.dailyRequests,
    });
  }

  async function messages(request, response) {
    const token = bearer(request);
    const member = token ? await store.memberByToken(sha256(token)) : null;
    if (!member) {
      throw new HttpError(401, 'authentication_error', 'Pristup nije odobren. Unesi pozivni kod ponovo.');
    }
    if (!member.active) {
      throw new HttpError(403, 'permission_error', 'Pristup je isključen. Javi se onome ko ti je dao kod.');
    }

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

    const limit = member.daily_limit ?? config.dailyRequests;
    if (!(await store.takeRequest(member.id, limit))) {
      throw new HttpError(429, 'rate_limit_error', `Dnevni limit od ${limit} poruka je potrošen. Sutra kreće iznova.`);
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
        body: JSON.stringify(forwarded),
        signal: AbortSignal.timeout(90_000),
      });
      payload = await upstream.json();
    } catch {
      // Zahtev koji nije stigao do Claudea ne troši dnevni limit.
      await store.returnRequest(member.id);
      throw new HttpError(502, 'api_error', 'Claude trenutno nije dostupan. Pokušaj ponovo.');
    }

    if (upstream.status === 200) {
      const usage = payload?.usage ?? {};
      await store.addTokens(member.id, Number(usage.input_tokens) || 0, Number(usage.output_tokens) || 0);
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
    const path = new URL(request.url ?? '/', 'http://localhost').pathname;
    try {
      if (request.method === 'GET' && path === '/health') {
        send(response, 200, { ok: true });
      } else if (request.method === 'POST' && path === '/v1/redeem') {
        await redeem(request, response);
      } else if (request.method === 'POST' && path === '/v1/messages') {
        await messages(request, response);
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
