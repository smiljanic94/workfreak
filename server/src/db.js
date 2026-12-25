import pg from 'pg';

// Baza čuva ko je član, koliko je potrošio i ko se sa sajta prijavio za poziv. Sadržaj poruka se nigde ne upisuje.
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
`;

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

    async setActive(memberId, active) {
      const result = await pool.query(`update members set active = $2 where id = $1 returning id`, [memberId, active]);
      return result.rowCount > 0;
    },
  };
}
