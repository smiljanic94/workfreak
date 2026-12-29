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
  token_hash text primary key,
  snapshot bytea,
  revision bigint not null default 0,
  seen_at timestamptz not null default now()
);
create table if not exists mailbox_changes (
  seq bigserial primary key,
  mailbox text not null references mailboxes(token_hash) on delete cascade,
  id text not null,
  data bytea not null,
  unique (mailbox, id)
);
`;

/** Sandučić kome se telefon ne javi ovoliko dana više ne važi i briše se. */
export const MAILBOX_DAYS = 14;
/** Najviše izmena koje čekaju da ih telefon preuzme. */
export const MAILBOX_CHANGES = 200;
/** Najviše sandučića ukupno, da ne popune bazu od koje zavisi i asistent. */
export const MAILBOX_TOTAL = 500;

/** Rokovi iz politike privatnosti na sajtu (apps/web/app/i18n/privacy). Menjaju se zajedno. */
export const WAITLIST_MONTHS = 12;
export const USAGE_DAYS = 90;
export const UNUSED_INVITE_DAYS = 30;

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
  const openMailbox = `token_hash = $1 and seen_at > now() - interval '${MAILBOX_DAYS} days'`;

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
    // Tokeni se znaju tek posle odgovora, pa zahtevi koji su već u toku mogu malo da ih prebace.
    async takeRequest(memberId, limit, tokenLimit) {
      const result = await pool.query(
        `insert into usage (member_id, day, requests) values ($2, ${today}, 1)
         on conflict (member_id, day) do update set requests = usage.requests + 1
         where usage.requests < $3 and usage.input_tokens + usage.output_tokens < $4
         returning requests`,
        [dayTimeZone, memberId, limit, tokenLimit],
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

    // Ponovljena prijava samo produžava rok čuvanja, a odgovor je isti, pa ne odaje da li je adresa već na spisku.
    async joinWaitlist(email) {
      await pool.query(`insert into waitlist (email) values ($1) on conflict (email) do update set created_at = now()`, [email]);
    },

    async waitlist() {
      const result = await pool.query(`select id, email, created_at from waitlist order by id`);
      return result.rows;
    },

    async leaveWaitlist(id) {
      const result = await pool.query(`delete from waitlist where id = $1 returning id`, [id]);
      return result.rowCount > 0;
    },

    // Ponovljen zahtev istog telefona uspeva. Vraća `false` kad je dostignut ukupan broj.
    async createMailbox(tokenHash) {
      const result = await pool.query(
        `insert into mailboxes (token_hash)
         select $1 where (select count(*) from mailboxes) < $2 or exists (select 1 from mailboxes where token_hash = $1)
         on conflict (token_hash) do update set seen_at = now()
         returning 1`,
        [tokenHash, MAILBOX_TOTAL],
      );
      return result.rowCount > 0;
    },

    async hasMailbox(tokenHash) {
      const result = await pool.query(`select 1 from mailboxes where ${openMailbox}`, [tokenHash]);
      return result.rowCount > 0;
    },

    // Jedan upit, da presek stanja i izmene koje čekaju uvek budu iz istog trenutka.
    async readMailbox(tokenHash) {
      const result = await pool.query(
        `select snapshot, coalesce((
           select json_agg(json_build_object('id', c.id, 'data', translate(encode(c.data, 'base64'), E'\\n', '')) order by c.seq)
           from mailbox_changes c where c.mailbox = mailboxes.token_hash
         ), '[]') as changes
         from mailboxes where ${openMailbox}`,
        [tokenHash],
      );
      return result.rows[0] ?? null;
    },

    // Izmene se brišu tek zajedno sa presekom koji ih već sadrži, pa računar ni u jednom trenutku ne vidi stanje bez njih.
    // Zakasneli stariji presek ne sme da pregazi noviji: vraća `false` i ništa ne menja.
    async saveSnapshot({ tokenHash, revision, data, applied }) {
      const result = await pool.query(
        `with saved as (
           update mailboxes set snapshot = $2, revision = $3, seen_at = now()
           where ${openMailbox} and revision <= $3 returning token_hash
         ), removed as (
           delete from mailbox_changes c using saved where c.mailbox = saved.token_hash and c.id = any($4::text[])
         )
         select 1 from saved`,
        [tokenHash, data, revision, applied],
      );
      return result.rowCount > 0;
    },

    /** Izmena sa istom oznakom upisuje se jednom. Vraća `false` kad je sandučić pun. */
    async addChange({ tokenHash, changeId, data }) {
      const result = await pool.query(
        `with box as (
           select token_hash from mailboxes where ${openMailbox}
         ), state as (
           select count(*) as waiting, coalesce(bool_or(c.id = $2), false) as known
           from mailbox_changes c join box on c.mailbox = box.token_hash
         ), added as (
           insert into mailbox_changes (mailbox, id, data)
           select box.token_hash, $2, $3 from box, state where state.waiting < $4 and not state.known
           on conflict (mailbox, id) do nothing
         )
         select 1 from state where state.waiting < $4 or state.known`,
        [tokenHash, changeId, data, MAILBOX_CHANGES],
      );
      return result.rowCount > 0;
    },

    async deleteMailbox(tokenHash) {
      const result = await pool.query(`delete from mailboxes where ${openMailbox} returning 1`, [tokenHash]);
      return result.rowCount > 0;
    },

    async purgeMailboxes() {
      await pool.query(`delete from mailboxes where seen_at <= now() - interval '${MAILBOX_DAYS} days'`);
    },

    // Neiskorišćena pozivnica se briše tek kad i istekne, ako je INVITE_DAYS duži od roka.
    async purgeOld() {
      // Uporedo, da greška u jednom brisanju ne zaustavi ostala.
      await Promise.all([
        pool.query(`delete from waitlist where created_at <= now() - interval '${WAITLIST_MONTHS} months'`),
        pool.query(`delete from usage where day < ${today} - ${USAGE_DAYS}`, [dayTimeZone]),
        pool.query(
          `delete from invites
           where used_at is null and expires_at <= now() and created_at <= now() - interval '${UNUSED_INVITE_DAYS} days'`,
        ),
      ]);
    },

    // Briše sve što server zna o članu: ime, token, pozivnicu i potrošnju. Sandučići nemaju vezu sa članom,
    // pa ih telefon briše sam. Član se zaključava prvi, da poruka u toku ne upiše potrošnju usred brisanja.
    async deleteMember(memberId) {
      const client = await pool.connect();
      try {
        await client.query('begin');
        const member = await client.query(`select id from members where id = $1 for update`, [memberId]);
        await client.query(`delete from usage where member_id = $1`, [memberId]);
        await client.query(`delete from invites where member_id = $1`, [memberId]);
        await client.query(`delete from members where id = $1`, [memberId]);
        await client.query('commit');
        return member.rowCount > 0;
      } catch (error) {
        await client.query('rollback');
        throw error;
      } finally {
        client.release();
      }
    },

    async setActive(memberId, active) {
      const result = await pool.query(`update members set active = $2 where id = $1 returning id`, [memberId, active]);
      return result.rowCount > 0;
    },
  };
}
