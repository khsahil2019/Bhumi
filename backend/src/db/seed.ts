import fs from 'fs';
import path from 'path';
import { pool } from './pool';
import { logger } from '../utils/logger';

async function seed() {
  const seedFile = path.resolve(__dirname, '../../../database/seeds/001_seed_data.sql');
  const sql = fs.readFileSync(seedFile, 'utf8');
  logger.info('Applying seed data...');
  await pool.query(sql);
  logger.info('Database seed completed.');
  await pool.end();
}

seed().catch((err) => {
  logger.error('Seeding failed', { error: err.message });
  process.exit(1);
});
