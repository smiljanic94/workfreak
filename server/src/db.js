import pg from 'pg';

// Baza čuva ko je član, koliko je potrošio i ko se sa sajta prijavio za poziv. Sadržaj poruka se nigde ne upisuje.
// Sandučići drže samo zaključane podatke za računar korisnika. Namerno nemaju vezu sa članom: vidi docs/mailbox.md.
const schema = `
create table if not exists members (
  id bigserial primary key,
  name text not null,
  token_hash text not null unique,
  daily_limit integer,
  active boolean not null default true,
  created_at timestamptz not null default now()
);
create table if not exists invites (
  id bigserial primary key,
  name text not null,
  code_hash text not null unique,
  daily_limit integer,
  expires_at timestamptz not null,
  used_at timestamptz,
  member_id bigint references members(id),
  created_at timestamptz not null default now()
);
create table if not exists usage (
  member_id bigint not null references members(id),
  day date not null,
  requests integer not null default 0,
  input_tokens bigint not null default 0,
  output_tokens bigint not null default 0,
  primary key (member_id, day)
);
create table if not exists waitlist (
  id bigserial primary key,
  email text not null unique,
  created_at timestamptz not null default now()
);
create table if not exists mailboxes (
  id text primary key,
  token_hash text not null,
  snapshot bytea,
  seen_at timestamptz not null default now()
);
create table if not exists mailbox_changes (
  seq bigserial primary key,
  mailbox_id text not null references mailboxes(id) on delete cascade,
  id text not null,
  data bytea not null,
  unique (mailbox_id, id)
);
`;

/** Sandučić kome se telefon ne javi ovoliko dana više ne važi i briše se. */
export const MAILBOX_DAYS = 14;
/** Najviše izmena koje čekaju da ih telefon preuzme. */
export const MAILBOX_CHANGES = 200;

/** `disable`: bez SSL-a, `require`: SSL bez provere sertifikata, `verify`: SSL sa proverom. Prazno: po adresi baze. */
export function sslOptions(databaseUrl, mode = '') {
  if (mode === 'disable') return false;
  if (mode === 'verify') return { rejectUnauthorized: true };
  if (mode === 'require') return { rejectUnauthorized: false };
  const local = /localhost|127\.0\.0\.1|\.railway\.internal/.test(databaseUrl);
  return local ? false : { rejectUnauthorized: false };
}

export function createPool(databaseUrl, sslMode) {
  return new pg.Pool({
    connectionString: databaseUrl,
    max: 5,
    ssl: sslOptions(databaseUrl, sslMode),
  });
}

export async function migrate(pool) {
  await pool.query(schema);
}

export function createStore(pool, { dayTimeZone }) {
  const today = `(now() at time zone $1)::date`;
  // Istekao sandučić ne važi ni pre nego što ga čišćenje obriše.
  const openMailbox = `id = $1 and token_hash = $2 and seen_at > now() - interval '${MAILBOX_DAYS} days'`;

  return {
    async createInvite({ name, codeHash, dailyLimit, days }) {
      const result = await pool.query(
        `insert into invites (name, code_hash, daily_limit, expires_at)
         values ($1, $2, $3, now() + make_interval(days => $4))
         returning id, expires_at`,
        [name, codeHash, dailyLimit, days],
      );
      return result.rows[0];
    },

    // Kod važi jednom: član i potrošen kod nastaju u istoj transakciji.
    async redeemInvite({ codeHash, tokenHash }) {
      const client = await pool.connect();
      try {
        await client.query('begin');
        const invite = await client.query(
          `select id, name, daily_limit from invites
           where code_hash = $1 and used_at is null and expires_at > now()
           for update`,
          [codeHash],
        );
        if (invite.rowCount === 0) {
          await client.query('rollback');
          return null;
        }
        const row = invite.rows[0];
        const member = await client.query(
          `insert into members (name, token_hash, daily_limit) values ($1, $2, $3)
           returning id, name, daily_limit`,
          [row.name, tokenHash, row.daily_limit],
        );
        await client.query(`update invites set used_at = now(), member_id = $1 where id = $2`, [
          member.rows[0].id,
          row.id,
        ]);
        await client.query('commit');
        return member.rows[0];
      } catch (error) {
        await client.query('rollback');
        throw error;
      } finally {
        client.release();
      }
    },

    async memberByToken(tokenHash) {
      const result = await pool.query(
        `select id, name, daily_limit, active from members where token_hash = $1`,
        [tokenHash],
      );
      return result.rows[0] ?? null;
    },

    // Zahtev se broji pre slanja, pa ni istovremeni zahtevi ne mogu da preskoče limit.
    async takeRequest(memberId, limit) {
      const result = await pool.query(
        `insert into usage (member_id, day, requests) values ($2, ${today}, 1)
         on conflict (member_id, day) do update set requests = usage.requests + 1
         where usage.requests < $3
         returning requests`,
        [dayTimeZone, memberId, limit],
      );
      return result.rowCount > 0;
    },

    async returnRequest(memberId) {
      await pool.query(
        `update usage set requests = greatest(requests - 1, 0) where member_id = $2 and day = ${today}`,
        [dayTimeZone, memberId],
      );
    },

    async addTokens(memberId, input, output) {
      await pool.query(
        `update usage set input_tokens = input_tokens + $3, output_tokens = output_tokens + $4
         where member_id = $2 and day = ${today}`,
        [dayTimeZone, memberId, input, output],
      );
    },

    async members() {
      const result = await pool.query(
        `select m.id, m.name, m.active, m.daily_limit, m.created_at,
                coalesce(t.requests, 0)::int as today_requests,
                coalesce(t.input_tokens, 0)::bigint as today_input,
                coalesce(t.output_tokens, 0)::bigint as today_output,
                coalesce(s.requests, 0)::int as month_requests,
                coalesce(s.input_tokens, 0)::bigint as month_input,
                coalesce(s.output_tokens, 0)::bigint as month_output
         from members m
         left join usage t on t.member_id = m.id and t.day = ${today}
         left join (
           select member_id, sum(requests) as requests, sum(input_tokens) as input_tokens, sum(output_tokens) as output_tokens
           from usage where day >= date_trunc('month', now() at time zone $1)::date
           group by member_id
         ) s on s.member_id = m.id
         order by m.id`,
        [dayTimeZone],
      );
      return result.rows;
    },

    async pendingInvites() {
      const result = await pool.query(
        `select id, name, daily_limit, expires_at, created_at from invites
         where used_at is null and expires_at > now() order by id`,
      );
      return result.rows;
    },

    // Ponovljena prijava ne menja ništa, pa odgovor ne odaje da li je adresa već na spisku.
    async joinWaitlist(email) {
      await pool.query(`insert into waitlist (email) values ($1) on conflict (email) do nothing`, [email]);
    },

    async waitlist() {
      const result = await pool.query(`select id, email, created_at from waitlist order by id`);
      return result.rows;
    },

    async leaveWaitlist(id) {
      const result = await pool.query(`delete from waitlist where id = $1 returning id`, [id]);
      return result.rowCount > 0;
    },

    // Ponovljen zahtev istog telefona uspeva, a tuđ sandučić se ne može preuzeti.
    async createMailbox({ id, tokenHash }) {
      const result = await pool.query(
        `insert into mailboxes (id, token_hash) values ($1, $2)
         on conflict (id) do update set seen_at = now() where mailboxes.token_hash = excluded.token_hash
         returning id`,
        [id, tokenHash],
      );
      return result.rowCount > 0;
    },

    // Jedan upit, da presek stanja i izmene koje čekaju uvek budu iz istog trenutka.
    async readMailbox({ id, tokenHash }) {
      const result = await pool.query(
        `select snapshot, coalesce((
           select json_agg(json_build_object('id', c.id, 'data', translate(encode(c.data, 'base64'), E'\\n', '')) order by c.seq)
           from mailbox_changes c where c.mailbox_id = mailboxes.id
         ), '[]') as changes
         from mailboxes where ${openMailbox}`,
        [id, tokenHash],
      );
      return result.rows[0] ?? null;
    },

    // Izmene se brišu tek zajedno sa presekom koji ih već sadrži, pa računar ni u jednom trenutku ne vidi stanje bez njih.
    async saveSnapshot({ id, tokenHash, data, applied }) {
      const result = await pool.query(
        `with saved as (
           update mailboxes set snapshot = $3, seen_at = now() where ${openMailbox} returning id
         ), removed as (
           delete from mailbox_changes c using saved where c.mailbox_id = saved.id and c.id = any($4::text[])
         )
         select id from saved`,
        [id, tokenHash, data, applied],
      );
      return result.rowCount > 0;
    },

    /** Vraća `missing`, `full` ili `ok`. Izmena sa istom oznakom upisuje se jednom. */
    async addChange({ id, tokenHash, changeId, data }) {
      const result = await pool.query(
        `with box as (
           select id from mailboxes where ${openMailbox}
         ), state as (
           select count(*) as waiting, coalesce(bool_or(c.id = $3), false) as known
           from mailbox_changes c join box on c.mailbox_id = box.id
         ), added as (
           insert into mailbox_changes (mailbox_id, id, data)
           select box.id, $3, $4 from box, state where state.waiting < $5 and not state.known
           on conflict (mailbox_id, id) do nothing
         )
         select state.waiting::int as waiting, state.known from box, state`,
        [id, tokenHash, changeId, data, MAILBOX_CHANGES],
      );
      const row = result.rows[0];
      if (!row) return 'missing';
      return row.waiting >= MAILBOX_CHANGES && !row.known ? 'full' : 'ok';
    },

    async deleteMailbox({ id, tokenHash }) {
      const result = await pool.query(`delete from mailboxes where ${openMailbox} returning id`, [id, tokenHash]);
      return result.rowCount > 0;
    },

    async purgeMailboxes() {
      await pool.query(`delete from mailboxes where seen_at <= now() - interval '${MAILBOX_DAYS} days'`);
    },

    async setActive(memberId, active) {
      const result = await pool.query(`update members set active = $2 where id = $1 returning id`, [memberId, active]);
      return result.rowCount > 0;
    },
  };
}
