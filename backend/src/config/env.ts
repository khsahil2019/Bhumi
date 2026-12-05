import dotenv from 'dotenv';
import path from 'path';

dotenv.config({ path: path.resolve(process.cwd(), '.env') });

export const env = {
  nodeEnv: process.env.NODE_ENV || 'development',
  port: Number(process.env.PORT || 4000),
  corsOrigins: (process.env.CORS_ORIGINS || '*').split(',').map((s) => s.trim()),
  databaseUrl:
    process.env.DATABASE_URL || 'postgres://postgres@localhost:5433/property_network',
  dbSsl: process.env.DB_SSL === 'true',
  supabaseUrl: process.env.SUPABASE_URL || '',
  supabaseAnonKey: process.env.SUPABASE_ANON_KEY || '',
  supabaseServiceRoleKey: process.env.SUPABASE_SERVICE_ROLE_KEY || '',
  jwtAccessSecret:
    process.env.JWT_ACCESS_SECRET || 'dev-property-network-access-secret-key-2026',
  jwtRefreshSecret:
    process.env.JWT_REFRESH_SECRET || 'dev-property-network-refresh-secret-key-2026',
  jwtAccessExpiresIn: process.env.JWT_ACCESS_EXPIRES_IN || '15m',
  jwtRefreshExpiresIn: process.env.JWT_REFRESH_EXPIRES_IN || '7d',
  kycEncryptionKey:
    process.env.KYC_ENCRYPTION_KEY ||
    '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
  storageMode: process.env.STORAGE_MODE || 'local',
  localUploadDir: path.resolve(process.cwd(), process.env.LOCAL_UPLOAD_DIR || './uploads'),
  otpDemoCode: process.env.OTP_DEMO_CODE ?? (process.env.NODE_ENV === 'production' ? '' : '123456'),
};
