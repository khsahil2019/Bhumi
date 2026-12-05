import fs from 'fs';
import path from 'path';
import { pool } from './pool';
import { logger } from '../utils/logger';

async function migrate() {
  await pool.query(`
    CREATE TABLE IF NOT EXISTS public.schema_migrations (
      filename text PRIMARY KEY,
      applied_at timestamptz NOT NULL DEFAULT now()
    );
  `);

  const appliedRes = await pool.query(`SELECT filename FROM public.schema_migrations`);
  const applied = new Set(appliedRes.rows.map((r: { filename: string }) => r.filename));

  // Baseline existing pre-migration_table schemas cleanly
  if (!applied.has('001_initial_schema.sql')) {
    const uCheck = await pool.query(`SELECT to_regclass('public.users') AS tbl`);
    if (uCheck.rows[0]?.tbl) {
      await pool.query(
        `INSERT INTO public.schema_migrations (filename) VALUES ('001_initial_schema.sql') ON CONFLICT DO NOTHING`
      );
      applied.add('001_initial_schema.sql');
      logger.info('Baselined already-applied migration: 001_initial_schema.sql');
    }
  }
  if (!applied.has('002_rls_and_security.sql')) {
    const vCheck = await pool.query(`SELECT to_regclass('public.public_properties_view') AS vw`);
    if (vCheck.rows[0]?.vw) {
      await pool.query(
        `INSERT INTO public.schema_migrations (filename) VALUES ('002_rls_and_security.sql') ON CONFLICT DO NOTHING`
      );
      applied.add('002_rls_and_security.sql');
      logger.info('Baselined already-applied migration: 002_rls_and_security.sql');
    }
  }

  const migrationsDir = path.resolve(__dirname, '../../../database/migrations');
  const files = [
    '001_initial_schema.sql',
    '002_rls_and_security.sql',
    '004_fk_indexes.sql',
    '005_final_business_rules.sql',
  ];
  for (const file of files) {
    if (applied.has(file)) {
      logger.info(`Skipping already-applied migration: ${file}`);
      continue;
    }
    const filePath = path.join(migrationsDir, file);
    if (!fs.existsSync(filePath)) continue;
    const sql = fs.readFileSync(filePath, 'utf8');
    logger.info(`Running migration: ${file}`);
    await pool.query(sql);
    await pool.query(
      `INSERT INTO public.schema_migrations (filename) VALUES ($1) ON CONFLICT DO NOTHING`,
      [file]
    );
  }
  logger.info('Database migrations completed successfully.');
  await pool.end();
}

migrate().catch((err) => {
  logger.error('Migration failed', { error: err.message });
  process.exit(1);
});
