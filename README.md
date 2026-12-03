# PROPERTY NETWORK

A complete, modular Real Estate Marketplace, Broker CRM, Deal Pipeline, Commission Engine, and Three-Level Broker Referral Management System.

## Interfaces

1. **User Website** ([`user-website`](user-website)) — HTML5, CSS3, PHP 8 & Bootstrap 5.3 (Introductory Landing + Full Buyer Portal)
2. **Buyer/User Mobile Application** ([`mobile_apps/buyer_app`](mobile_apps/buyer_app)) — Flutter (Android & iOS)
3. **Broker/Agent Mobile Application** ([`mobile_apps/broker_app`](mobile_apps/broker_app)) — Flutter (Android & iOS)
4. **Super Admin Web Dashboard** ([`admin-dashboard`](admin-dashboard)) — HTML5, CSS3, Bootstrap 5.3 & Modular ES6 JS
5. **REST API & Commission/Referral Engine** ([`backend`](backend)) — Node.js, Express, TypeScript, Zod, PostgreSQL / Supabase
6. **Database Migrations & RLS Security** ([`database`](database)) — 27+ normalized tables, Row-Level Security, `public_properties_view`, and Supabase Storage policies

## Quick Start

### 1. Database Setup
Apply migrations and seed data to PostgreSQL 14+ or Supabase:
```bash
psql "$DATABASE_URL" -f database/migrations/001_initial_schema.sql
psql "$DATABASE_URL" -f database/migrations/002_rls_and_security.sql
# On Supabase projects, also apply storage buckets & policies:
psql "$DATABASE_URL" -f database/migrations/003_supabase_storage.sql
psql "$DATABASE_URL" -f database/seeds/001_seed_data.sql
```

### 2. Backend & Super Admin Dashboard
```bash
cd backend
cp .env.example .env
npm install
npm run build
npm start
```
- REST API: `http://localhost:4000/api/v1`
- OpenAPI JSON: `http://localhost:4000/api/v1/docs.json`
- Super Admin Web Dashboard: `http://localhost:4000/admin`

### 3. User Website (HTML, CSS, PHP, Bootstrap)
```bash
cd user-website
php -S 127.0.0.1:8080
```
- Introductory Landing & Buyer Website: `http://localhost:8080/index.php`

### 4. Flutter Mobile Applications
```bash
# Buyer App
cd mobile_apps/buyer_app
flutter pub get
flutter run --dart-define=API_URL=http://localhost:4000/api/v1

# Broker App
cd mobile_apps/broker_app
flutter pub get
flutter run --dart-define=API_URL=http://localhost:4000/api/v1
```

## Demo Accounts (Seeded)
- **Super Admin**: `admin@propertynetwork.in` / `Admin@1234`
- **Property Manager**: `propmanager@propertynetwork.in` / `Admin@1234`
- **Finance Manager**: `finance@propertynetwork.in` / `Admin@1234`
- **Broker Manager**: `brokermanager@propertynetwork.in` / `Admin@1234`
- **Broker C (Level 1 Seller, referred by B -> A)**: `broker_c` / `Broker@1234`
- **Broker B (Level 2 Referrer)**: `broker_b` / `Broker@1234`
- **Broker A (Level 3 Senior Referrer)**: `broker_a` / `Broker@1234`
- **Buyer**: `vikram.patel@example.com` / `Buyer@1234`
