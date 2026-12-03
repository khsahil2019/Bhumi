# Deployment Guide — Property Network

## 1. Environment Variables (`backend/.env`)

| Variable | Description |
| :--- | :--- |
| `NODE_ENV` | `production` or `development` |
| `PORT` | HTTP port (default `4000`) |
| `DATABASE_URL` | Supabase Postgres connection string (or local Postgres URL) |
| `DB_SSL` | Set `true` for Supabase cloud PostgreSQL |
| `SUPABASE_URL` | Supabase Project URL |
| `SUPABASE_ANON_KEY` | Supabase public anon/publishable key |
| `SUPABASE_SERVICE_ROLE_KEY` | Supabase service role key (backend server ONLY) |
| `JWT_ACCESS_SECRET` | 64+ char random hex secret |
| `JWT_REFRESH_SECRET` | 64+ char random hex secret |
| `KYC_ENCRYPTION_KEY` | 64-hex-char (32-byte) AES-256-GCM key for KYC documents |
| `STORAGE_MODE` | `supabase` in production, `local` for local testing |

## 2. Supabase Cloud Database & Storage Setup

1. Create a Supabase project.
2. Run migrations in order via Supabase SQL Editor or `psql`:
   - `database/migrations/001_initial_schema.sql`
   - `database/migrations/002_rls_and_security.sql`
   - `database/migrations/003_supabase_storage.sql`
   - `database/seeds/001_seed_data.sql`
3. Rotate all seeded demo admin/broker passwords immediately before going live.

## 3. Deploying Backend & Super Admin Dashboard

1. Build TypeScript:
   ```bash
   cd backend
   npm ci --omit=dev
   npm run build
   npm start
   ```
2. Put behind HTTPS reverse proxy (Nginx / Cloud Run / Render / Fly.io) with TLS termination.
3. The Super Admin Dashboard is served at `/admin` (or can be deployed separately as static files on Vercel/Netlify with `BASE_URL` updated in `admin-dashboard/js/api.js`).

## 4. Building Flutter Mobile Apps (Android & iOS)

```bash
# Buyer App
cd mobile_apps/buyer_app
flutter build apk --release --dart-define=API_URL=https://api.yourdomain.com/api/v1
flutter build ipa --release --dart-define=API_URL=https://api.yourdomain.com/api/v1

# Broker App
cd mobile_apps/broker_app
flutter build apk --release --dart-define=API_URL=https://api.yourdomain.com/api/v1
flutter build ipa --release --dart-define=API_URL=https://api.yourdomain.com/api/v1
```
