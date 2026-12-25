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
const server = createApp({ config, store: createStore(pool, config) });
server.listen(config.port, '0.0.0.0', () => {
  console.log(`workfreak-server sluša na portu ${config.port}`);
});

for (const signal of ['SIGTERM', 'SIGINT']) {
  process.on(signal, () => {
    server.close(() => pool.end().then(() => process.exit(0)));
  });
}
