import fs from 'fs';
import path from 'path';
import { pool } from './pool';
import { logger } from '../utils/logger';

async function migrate() {
  const migrationsDir = path.resolve(__dirname, '../../../database/migrations');
  const files = ['001_initial_schema.sql', '002_rls_and_security.sql', '004_fk_indexes.sql'];
  for (const file of files) {
    const filePath = path.join(migrationsDir, file);
    if (!fs.existsSync(filePath)) continue;
    const sql = fs.readFileSync(filePath, 'utf8');
    logger.info(`Running migration: ${file}`);
    await pool.query(sql);
  }
  logger.info('Database migrations completed successfully.');
  await pool.end();
}

migrate().catch((err) => {
  logger.error('Migration failed', { error: err.message });
  process.exit(1);
});
