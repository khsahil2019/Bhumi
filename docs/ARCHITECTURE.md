# Property Network — System Architecture

## 1. High-Level Architecture

- **Database Layer (`database/`)**: Normalized PostgreSQL schema (32 tables covering all 27 core entities plus `price_commission_history`, `wishlists`, `recently_viewed`, `otp_verifications`, `user_sessions`).
- **Privacy & Row-Level Security (`002_rls_and_security.sql`)**:
  - `public.public_properties_view` explicitly strips `owner_id`, `property_owners` PII, `exact_plot_number`, `exact_address`, `broker_base_price`, `min_acceptable_price`, `max_negotiation_limit`, and `commission_rules`.
  - RLS policies are enabled on every table in `public`, backed by private security-definer helpers in the `private` schema.
  - KYC documents are AES-256-GCM encrypted before storage (`backend/src/utils/crypto.ts`) and restricted exclusively to the document owner or compliance admins (`super_admin`, `broker_manager`, `finance_manager`).
- **Backend API (`backend/src/`)**: Modular Express + TypeScript service with Zod validation, JWT access/refresh session management, role-based access control, rate limiting, Helmet security headers, and immutable audit logging.
- **Clients**:
  - **Super Admin Web Dashboard** (`admin-dashboard/`): Served at `/admin`, responsive Bootstrap 5 UI with native `<dialog>` modals and accessible data tables.
  - **Buyer Flutter App** (`mobile_apps/buyer_app/`): Discovery, multi-criteria filtering, wishlist & compare, enquiries, site visits, and encrypted KYC.
  - **Broker Flutter App** (`mobile_apps/broker_app/`): Admin-provisioned login, forced temporary password rotation, assigned-property isolation, 10-status lead CRM, commission simulator, and 3-level referral network viewer.

## 2. Role-Based Access Control (RBAC) Matrix

| Role | Properties | Owners & Base Price | KYC Vault | Bookings & Deals | Commissions & Payouts | Admin Users |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `super_admin` | Full CRUD + Approve | Full | Review & Decrypt | Verify & Complete | Approve & Payout | Full CRUD |
| `property_manager` | Full CRUD + Approve | Full | No Access | Verify & Stage | View Only | No Access |
| `finance_manager` | Read + Pricing/Rule | Pricing Only | Review & Decrypt | Verify & Stage | Approve & Payout | No Access |
| `broker_manager` | Assign Brokers | No Edit | Review & Decrypt | View | View | No Access |
| `broker` | Assigned Only (Read) | Only if Authorized | Own Only | Submit Request | Own Ledger & Simulator | No Access |
| `buyer` | Approved Public View | Never | Own Only | Submit Request | Never | No Access |

## 3. Commission & 3-Level Referral Math

1. **Gross Price Difference** = `max(0, Agreed Closing Price - Broker Base Price)`
2. **Eligible Commission Base** = `Gross Price Difference` (unless `calculation_basis = 'sale_price_percentage'` is explicitly configured by Admin).
3. **Commission Pool** = `Eligible Commission Base × Matched Slab Rate %`
4. **Distribution (Max 3 Earning Levels, Admin-Approved Links Only)**:
   - Level 1 (Direct Selling Broker): `70%` of Pool (+ Rank Bonus % if applicable) - TDS
   - Level 2 (Referring Broker): `15%` of Pool - TDS (only if approved & active)
   - Level 3 (Senior Referrer): `5%` of Pool - TDS (only if approved & active)
   - Company Revenue / Reserve: Remainder (`10%` + any unearned referral tiers)
5. **Anti-Pyramid & Compliance Safeguards**:
   - No reward for recruitment or registration alone; payouts tie strictly to verified completed transactions.
   - Circular referral chains are rejected by database trigger `trg_prevent_circular_broker_referral`.
   - Existing transactions snapshot pricing and commission rules at booking verification time.
