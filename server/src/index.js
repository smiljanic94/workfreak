import { loadConfig, missingSettings } from './config.js';
import { createPool, createStore, migrate } from './db.js';
import { createApp } from './server.js';

const config = loadConfig();
const missing = missingSettings(config);
if (missing.length > 0) {
  console.error(`Nedostaje podešavanje: ${missing.join(', ')}`);
  process.exit(1);
}

const pool = createPool(config.databaseUrl, config.databaseSsl);
await migrate(pool);
const store = createStore(pool, config);
const server = createApp({ config, store });

// Sandučići kojima se telefon više ne javlja i podaci kojima je istekao rok brišu se pri pokretanju i na svaki sat.
const purge = () =>
  Promise.all(
    [store.purgeMailboxes(), store.purgeOld()].map((job) =>
      job.catch((error) => console.error(`čišćenje: ${error?.name ?? 'Error'} ${error?.code ?? ''}`)),
    ),
  );
await purge();
setInterval(purge, 60 * 60 * 1000).unref();

server.listen(config.port, '0.0.0.0', () => {
  console.log(`workfreak-server sluša na portu ${config.port}`);
});

for (const signal of ['SIGTERM', 'SIGINT']) {
  process.on(signal, () => {
    server.close(() => pool.end().then(() => process.exit(0)));
  });
}
