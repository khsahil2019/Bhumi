# Property Network — REST API Documentation

Base URL: `/api/v1` (Interactive OpenAPI JSON available at `GET /api/v1/docs.json`)

## Authentication (`/auth`)
- `POST /auth/otp/send` — Issue OTP (`register`, `login`, `reset_password`, `admin_2fa`)
- `POST /auth/otp/verify` — Verify OTP code
- `POST /auth/register/buyer` — Register buyer with mobile OTP
- `POST /auth/login` — Login (`portal`: `buyer` | `broker` | `admin`; handles admin 2FA challenge)
- `POST /auth/admin/verify-2fa` — Complete admin 2FA login
- `POST /auth/change-password` — Change password (mandatory for brokers with temp password)
- `POST /auth/forgot-password` & `POST /auth/reset-password` — OTP password recovery
- `POST /auth/refresh` & `POST /auth/logout` — Session token refresh & revocation
- `GET /auth/me` & `PATCH /auth/profile` — Profile management
- `GET /auth/sessions` & `DELETE /auth/sessions/:id` — Active session management

## Properties (`/properties`)
- `GET /properties/home` — Featured, latest, popular locations, recently viewed
- `GET /properties/public` — Search & filter (`state`, `city`, `locality`, `pinCode`, `category`, `minBudget`, `maxBudget`, `facingDirection`, `constructionStatus`, `isNegotiable`, `sort`)
- `GET /properties/public/:id` — Public privacy-enforced property details
- `GET /properties/compare?ids=...` — Side-by-side comparison (up to 4)
- `GET/POST/DELETE /properties/wishlist/:propertyId` — Buyer wishlist
- `GET /properties/assigned` & `GET /properties/assigned/:id` — Broker assigned properties only
- `GET/POST /properties/admin`, `PATCH/DELETE /properties/admin/:id` — Admin property CRUD
- `PATCH /properties/admin/:id/pricing-commission` — Audited price & commission rule updates
- `GET /properties/admin/:id/price-history` — Immutable price/commission history
- `POST /properties/admin/:id/assign-broker` — Assign broker with owner/doc visibility flags
- `GET/POST /properties/admin/owners` — Private property owner vault

## Enquiries, Leads & Site Visits (`/enquiries`, `/leads`, `/site-visits`)
- `POST /enquiries` — Buyer enquiry submission (creates unique lead ID & auto-assigns broker)
- `GET /enquiries/my` — Buyer enquiry & site visit tracker
- `GET /leads/broker`, `PATCH /leads/:id/status`, `POST /leads/:id/followups`, `POST /leads/:id/site-visits` — Broker Lead CRM
- `PATCH /site-visits/:id` — Update site visit status & feedback
- `GET /leads/admin`, `POST /leads/admin/:id/assign` — Admin lead oversight & assignment

## Bookings & 11-Stage Deals (`/bookings`, `/transactions`)
- `POST /bookings` & `GET /bookings` — Request & list bookings (prevents duplicates)
- `POST /bookings/:id/verify` — Admin verification & snapshot transaction creation
- `GET /transactions` & `PATCH /transactions/:id/stage` — Stage transitions (`token_payment_confirmation`, `agreement_processing`, `registry_completion` with mandatory `evidenceVerified: true`)

## Commissions, Brokers, Referrals, Ranks & Gifts (`/commissions`, `/brokers`)
- `POST /commissions/simulate` — Transparent commission breakdown preview
- `GET /commissions/broker` — Broker direct & referral earnings
- `GET /commissions/admin`, `POST /commissions/admin/:id/approve`, `POST /commissions/admin/:id/payout`
- `GET /brokers/dashboard` — Broker KPIs & monthly performance
- `GET /brokers/referrals/my` — 3-level upline & downline referral tree
- `GET/POST /brokers/admin`, `PATCH /brokers/admin/:id/status` — Admin broker management
- `GET/POST /brokers/referrals/admin`, `PATCH /brokers/referrals/admin/:id` — Admin referral approval
- `GET /brokers/ranks`, `PUT /brokers/ranks/admin/:id`, `POST /brokers/ranks/evaluate/:brokerId`
- `GET /brokers/gifts`, `PATCH /brokers/gifts/admin/:id`

## KYC, Reports, Notifications & Admin (`/kyc`, `/reports`, `/notifications`, `/admin`, `/support`)
- `POST /kyc/submit`, `GET /kyc/my`, `GET /kyc/admin`, `GET /kyc/:id/download`, `PATCH /kyc/admin/:id/review`
- `GET /reports/:type?format=json|pdf|xlsx` — 11 permission-controlled reports
- `GET /notifications`, `PATCH /notifications/:id/read`, `POST /notifications/read-all`
- `GET /admin/dashboard`, `GET /admin/audit-logs`, `GET/POST /admin/users`
- `POST /support`, `GET /support/my`, `GET /support/admin`, `PATCH /support/admin/:id`
