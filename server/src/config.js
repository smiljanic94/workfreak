// Podešavanja iz okruženja. Tajne (ključ, admin lozinka) postoje samo ovde, nikad u aplikaciji.
export function loadConfig(env = process.env) {
  const list = (value, fallback) =>
    (value ?? fallback)
      .split(',')
      .map((item) => item.trim())
      .filter(Boolean);
  const number = (value, fallback) => {
    const parsed = Number.parseInt(value ?? '', 10);
    return Number.isFinite(parsed) && parsed > 0 ? parsed : fallback;
  };

  return {
    port: number(env.PORT, 8080),
    databaseUrl: env.DATABASE_URL ?? '',
    databaseSsl: env.DATABASE_SSL ?? '',
    trustProxy: number(env.TRUST_PROXY, 0),
    anthropicKey: env.ANTHROPIC_API_KEY ?? '',
    adminSecret: env.ADMIN_SECRET ?? '',
    upstreamUrl: (env.UPSTREAM_URL ?? 'https://api.anthropic.com').replace(/\/+$/, ''),
    allowedModels: list(env.ALLOWED_MODELS, 'claude-sonnet-5-6'),
    dailyRequests: number(env.DAILY_REQUESTS, 150),
    dailyTokens: number(env.DAILY_TOKENS, 2_000_000),
    maxTokensCap: number(env.MAX_TOKENS_CAP, 4096),
    dayTimeZone: env.DAY_TZ ?? 'Europe/Belgrade',
    inviteDays: number(env.INVITE_DAYS, 7),
    maxBodyBytes: number(env.MAX_BODY_BYTES, 6 * 1024 * 1024),
    maxTextBytes: number(env.MAX_TEXT_BYTES, 128 * 1024),
  };
}

export function missingSettings(config) {
  const missing = [];
  if (!config.databaseUrl) missing.push('DATABASE_URL');
  if (!config.anthropicKey) missing.push('ANTHROPIC_API_KEY');
  if (config.adminSecret.length < 24) missing.push('ADMIN_SECRET (najmanje 24 znaka)');
  if (!['', 'disable', 'require', 'verify'].includes(config.databaseSsl)) {
    missing.push('DATABASE_SSL (disable, require ili verify)');
  }
  return missing;
}
