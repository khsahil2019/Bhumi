import { createApp } from './app';
import { env } from './config/env';
import { pool } from './db/pool';
import { logger } from './utils/logger';

const app = createApp();

const server = app.listen(env.port, () => {
  logger.info(`Property Network API listening on http://localhost:${env.port}`);
  logger.info(`Super Admin Dashboard available at http://localhost:${env.port}/admin`);
});

async function shutdown() {
  logger.info('Shutting down gracefully...');
  server.close(async () => {
    await pool.end();
    process.exit(0);
  });
}

process.on('SIGINT', shutdown);
process.on('SIGTERM', shutdown);
