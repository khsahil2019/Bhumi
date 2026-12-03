-- ============================================================================
-- PROPERTY NETWORK - Row-Level Security, Views & Storage Policies (Migration 002)
-- Compatible with both Supabase PostgreSQL and local PostgreSQL
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS private;

-- Ensure auth schema compatibility if running on standalone PostgreSQL (Supabase already has auth)
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM information_schema.schemata WHERE schema_name = 'auth') THEN
    CREATE SCHEMA auth;
    CREATE OR REPLACE FUNCTION auth.uid() RETURNS uuid
    LANGUAGE sql STABLE
    AS 'SELECT NULLIF(current_setting(''request.jwt.claim.sub'', true), '''')::uuid';
  END IF;
END $$;

-- Private context helpers: support both backend session variables (app.current_user_id) and Supabase Auth JWT (auth.uid())
CREATE OR REPLACE FUNCTION private.current_user_id()
RETURNS uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT COALESCE(
    NULLIF(current_setting('app.current_user_id', true), '')::uuid,
    auth.uid()
  );
$$;

CREATE OR REPLACE FUNCTION private.current_user_role()
RETURNS text
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT COALESCE(
    NULLIF(current_setting('app.current_user_role', true), ''),
    (SELECT u.role FROM public.users u WHERE u.id = private.current_user_id())
  );
$$;

CREATE OR REPLACE FUNCTION private.is_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT private.current_user_role() IN (
    'super_admin',
    'property_manager',
    'finance_manager',
    'broker_manager'
  );
$$;

CREATE OR REPLACE FUNCTION private.current_broker_id()
RETURNS uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT b.id FROM public.brokers b WHERE b.user_id = private.current_user_id();
$$;

CREATE OR REPLACE FUNCTION private.current_buyer_id()
RETURNS uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT b.id FROM public.buyers b WHERE b.user_id = private.current_user_id();
$$;

-- ============================================================================
-- PUBLIC PROPERTY VIEW (PRIVACY-ENFORCED FOR BUYERS & PUBLIC)
-- Explicitly strips:
--   - owner_id, property_owners (name, phone, email)
--   - exact_plot_number, exact_address
--   - broker_base_price, min_acceptable_price, max_negotiation_limit
--   - internal commission rules
-- Uses security_invoker = true per PostgreSQL 15+ / Supabase security best practices.
-- ============================================================================
CREATE OR REPLACE VIEW public.public_properties_view
AS
SELECT
  p.id,
  p.property_code,
  p.title,
  p.description,
  p.category,
  p.status,
  p.availability_status,
  p.state,
  p.city,
  p.locality,
  p.area_name,
  p.pin_code,
  p.approximate_location,
  -- Approximate coordinates rounded to ~1km grid for map privacy
  ROUND(p.latitude, 2) AS approx_latitude,
  ROUND(p.longitude, 2) AS approx_longitude,
  p.plot_size_sqft,
  p.built_up_area_sqft,
  p.dimensions,
  p.facing_direction,
  p.road_width_ft,
  p.construction_status,
  p.amenities,
  p.nearby_facilities,
  p.public_display_price AS asking_price,
  p.is_negotiable,
  p.is_featured,
  p.created_at,
  p.updated_at
FROM public.properties p
WHERE p.status IN ('approved', 'active', 'reserved');

DO $$
BEGIN
  IF current_setting('server_version_num')::int >= 150000 THEN
    EXECUTE 'ALTER VIEW public.public_properties_view SET (security_invoker = true)';
  END IF;
END $$;

-- ============================================================================
-- ENABLE ROW LEVEL SECURITY ON ALL PUBLIC TABLES
-- ============================================================================
DO $$
DECLARE
  tbl text;
BEGIN
  FOREACH tbl IN ARRAY ARRAY[
    'users', 'user_profiles', 'buyers', 'brokers', 'broker_referrals',
    'broker_ranks', 'properties', 'property_images', 'property_documents',
    'property_owners', 'property_assignments', 'leads', 'lead_followups',
    'site_visits', 'enquiries', 'bookings', 'transactions', 'payments',
    'commission_rules', 'commission_ledger', 'referral_rewards', 'gift_rewards',
    'kyc_documents', 'notifications', 'admin_users', 'audit_logs',
    'support_tickets', 'price_commission_history', 'wishlists',
    'recently_viewed', 'otp_verifications', 'user_sessions'
  ]
  LOOP
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY;', tbl);
  END LOOP;
END $$;

-- Users & Profiles: self or admin
CREATE POLICY users_self_or_admin ON public.users
  FOR SELECT
  USING (id = (SELECT private.current_user_id()) OR (SELECT private.is_admin()));

CREATE POLICY users_admin_manage ON public.users
  FOR ALL
  USING ((SELECT private.is_admin()))
  WITH CHECK ((SELECT private.is_admin()));

CREATE POLICY user_profiles_self_or_admin ON public.user_profiles
  FOR ALL
  USING (user_id = (SELECT private.current_user_id()) OR (SELECT private.is_admin()))
  WITH CHECK (user_id = (SELECT private.current_user_id()) OR (SELECT private.is_admin()));

-- Buyers: own record or admin (or assigned broker minimal view via backend service)
CREATE POLICY buyers_self_or_admin ON public.buyers
  FOR ALL
  USING (user_id = (SELECT private.current_user_id()) OR (SELECT private.is_admin()))
  WITH CHECK (user_id = (SELECT private.current_user_id()) OR (SELECT private.is_admin()));

-- Brokers: own record or admin
CREATE POLICY brokers_self_or_admin ON public.brokers
  FOR ALL
  USING (user_id = (SELECT private.current_user_id()) OR (SELECT private.is_admin()))
  WITH CHECK ((SELECT private.is_admin()));

-- Broker Referrals: referrer/referred read, admin manage
CREATE POLICY broker_referrals_read ON public.broker_referrals
  FOR SELECT
  USING (
    referrer_broker_id = (SELECT private.current_broker_id())
    OR referred_broker_id = (SELECT private.current_broker_id())
    OR (SELECT private.is_admin())
  );

CREATE POLICY broker_referrals_admin_write ON public.broker_referrals
  FOR ALL
  USING ((SELECT private.is_admin()))
  WITH CHECK ((SELECT private.is_admin()));

-- Broker Ranks: readable by authenticated, managed by admin
CREATE POLICY broker_ranks_read ON public.broker_ranks
  FOR SELECT
  USING (true);

CREATE POLICY broker_ranks_admin_write ON public.broker_ranks
  FOR ALL
  USING ((SELECT private.is_admin()))
  WITH CHECK ((SELECT private.is_admin()));

-- Property Owners: strictly Admin ONLY (or explicit assignment check handled in backend)
CREATE POLICY property_owners_admin_only ON public.property_owners
  FOR ALL
  USING ((SELECT private.is_admin()))
  WITH CHECK ((SELECT private.is_admin()));

-- Properties: Buyers see only approved/active/reserved; Brokers see assigned; Admins see all
CREATE POLICY properties_read_policy ON public.properties
  FOR SELECT
  USING (
    (SELECT private.is_admin())
    OR status IN ('approved', 'active', 'reserved')
    OR EXISTS (
      SELECT 1 FROM public.property_assignments pa
      WHERE pa.property_id = properties.id
        AND pa.broker_id = (SELECT private.current_broker_id())
        AND pa.is_active = true
    )
  );

CREATE POLICY properties_admin_write ON public.properties
  FOR ALL
  USING ((SELECT private.is_admin()))
  WITH CHECK ((SELECT private.is_admin()));

-- Property Images: follow property visibility
CREATE POLICY property_images_read ON public.property_images
  FOR SELECT
  USING (
    (SELECT private.is_admin())
    OR EXISTS (
      SELECT 1 FROM public.properties p
      WHERE p.id = property_images.property_id
        AND p.status IN ('approved', 'active', 'reserved')
    )
    OR EXISTS (
      SELECT 1 FROM public.property_assignments pa
      WHERE pa.property_id = property_images.property_id
        AND pa.broker_id = (SELECT private.current_broker_id())
        AND pa.is_active = true
    )
  );

CREATE POLICY property_images_admin_write ON public.property_images
  FOR ALL
  USING ((SELECT private.is_admin()))
  WITH CHECK ((SELECT private.is_admin()));

-- Property Documents: strict visibility
CREATE POLICY property_documents_read ON public.property_documents
  FOR SELECT
  USING (
    (SELECT private.is_admin())
    OR visibility = 'public_approved'
    OR (
      visibility = 'broker_authorized'
      AND EXISTS (
        SELECT 1 FROM public.property_assignments pa
        WHERE pa.property_id = property_documents.property_id
          AND pa.broker_id = (SELECT private.current_broker_id())
          AND pa.is_active = true
          AND pa.can_view_documents = true
      )
    )
  );

CREATE POLICY property_documents_admin_write ON public.property_documents
  FOR ALL
  USING ((SELECT private.is_admin()))
  WITH CHECK ((SELECT private.is_admin()));

-- Property Assignments
CREATE POLICY property_assignments_read ON public.property_assignments
  FOR SELECT
  USING (
    (SELECT private.is_admin())
    OR broker_id = (SELECT private.current_broker_id())
  );

CREATE POLICY property_assignments_admin_write ON public.property_assignments
  FOR ALL
  USING ((SELECT private.is_admin()))
  WITH CHECK ((SELECT private.is_admin()));

-- Enquiries & Leads
CREATE POLICY enquiries_access ON public.enquiries
  FOR ALL
  USING (
    (SELECT private.is_admin())
    OR buyer_id = (SELECT private.current_buyer_id())
  )
  WITH CHECK (
    (SELECT private.is_admin())
    OR buyer_id = (SELECT private.current_buyer_id())
  );

CREATE POLICY leads_access ON public.leads
  FOR SELECT
  USING (
    (SELECT private.is_admin())
    OR buyer_id = (SELECT private.current_buyer_id())
    OR assigned_broker_id = (SELECT private.current_broker_id())
  );

CREATE POLICY leads_broker_admin_update ON public.leads
  FOR UPDATE
  USING ((SELECT private.is_admin()) OR assigned_broker_id = (SELECT private.current_broker_id()))
  WITH CHECK ((SELECT private.is_admin()) OR assigned_broker_id = (SELECT private.current_broker_id()));

CREATE POLICY lead_followups_access ON public.lead_followups
  FOR ALL
  USING ((SELECT private.is_admin()) OR broker_id = (SELECT private.current_broker_id()))
  WITH CHECK ((SELECT private.is_admin()) OR broker_id = (SELECT private.current_broker_id()));

CREATE POLICY site_visits_access ON public.site_visits
  FOR ALL
  USING (
    (SELECT private.is_admin())
    OR buyer_id = (SELECT private.current_buyer_id())
    OR broker_id = (SELECT private.current_broker_id())
  )
  WITH CHECK (
    (SELECT private.is_admin())
    OR buyer_id = (SELECT private.current_buyer_id())
    OR broker_id = (SELECT private.current_broker_id())
  );

-- Commission rules & financial tables: NEVER visible to buyers
CREATE POLICY commission_rules_broker_admin ON public.commission_rules
  FOR SELECT
  USING (
    (SELECT private.is_admin())
    OR (
      (SELECT private.current_user_role()) = 'broker'
      AND (
        property_id IS NULL
        OR EXISTS (
          SELECT 1 FROM public.property_assignments pa
          WHERE pa.property_id = commission_rules.property_id
            AND pa.broker_id = (SELECT private.current_broker_id())
            AND pa.is_active = true
        )
      )
    )
  );

CREATE POLICY commission_rules_admin_write ON public.commission_rules
  FOR ALL
  USING ((SELECT private.is_admin()))
  WITH CHECK ((SELECT private.is_admin()));

CREATE POLICY bookings_access ON public.bookings
  FOR SELECT
  USING (
    (SELECT private.is_admin())
    OR buyer_id = (SELECT private.current_buyer_id())
    OR broker_id = (SELECT private.current_broker_id())
  );

CREATE POLICY transactions_access ON public.transactions
  FOR SELECT
  USING (
    (SELECT private.is_admin())
    OR buyer_id = (SELECT private.current_buyer_id())
    OR broker_id = (SELECT private.current_broker_id())
  );

CREATE POLICY payments_access ON public.payments
  FOR SELECT
  USING (
    (SELECT private.is_admin())
    OR payer_user_id = (SELECT private.current_user_id())
  );

CREATE POLICY commission_ledger_broker_admin ON public.commission_ledger
  FOR SELECT
  USING ((SELECT private.is_admin()) OR broker_id = (SELECT private.current_broker_id()));

CREATE POLICY referral_rewards_broker_admin ON public.referral_rewards
  FOR SELECT
  USING ((SELECT private.is_admin()) OR beneficiary_broker_id = (SELECT private.current_broker_id()));

CREATE POLICY gift_rewards_broker_admin ON public.gift_rewards
  FOR SELECT
  USING ((SELECT private.is_admin()) OR broker_id = (SELECT private.current_broker_id()));

-- KYC documents: strictly owner user or authorized admin (NEVER ordinary brokers)
CREATE POLICY kyc_documents_strict_access ON public.kyc_documents
  FOR ALL
  USING (
    user_id = (SELECT private.current_user_id())
    OR (SELECT private.current_user_role()) IN ('super_admin', 'broker_manager', 'finance_manager')
  )
  WITH CHECK (
    user_id = (SELECT private.current_user_id())
    OR (SELECT private.current_user_role()) IN ('super_admin', 'broker_manager', 'finance_manager')
  );

-- Notifications, Wishlists, Recently Viewed, Support Tickets
CREATE POLICY notifications_self_or_admin ON public.notifications
  FOR ALL
  USING (user_id = (SELECT private.current_user_id()) OR (SELECT private.is_admin()))
  WITH CHECK (user_id = (SELECT private.current_user_id()) OR (SELECT private.is_admin()));

CREATE POLICY wishlists_buyer_self ON public.wishlists
  FOR ALL
  USING (buyer_id = (SELECT private.current_buyer_id()) OR (SELECT private.is_admin()))
  WITH CHECK (buyer_id = (SELECT private.current_buyer_id()) OR (SELECT private.is_admin()));

CREATE POLICY recently_viewed_buyer_self ON public.recently_viewed
  FOR ALL
  USING (buyer_id = (SELECT private.current_buyer_id()) OR (SELECT private.is_admin()))
  WITH CHECK (buyer_id = (SELECT private.current_buyer_id()) OR (SELECT private.is_admin()));

CREATE POLICY support_tickets_self_or_admin ON public.support_tickets
  FOR ALL
  USING (user_id = (SELECT private.current_user_id()) OR (SELECT private.is_admin()))
  WITH CHECK (user_id = (SELECT private.current_user_id()) OR (SELECT private.is_admin()));

-- Admin, Audit, Price History, OTP, Sessions
CREATE POLICY admin_users_admin_only ON public.admin_users
  FOR ALL
  USING ((SELECT private.is_admin()))
  WITH CHECK ((SELECT private.current_user_role()) = 'super_admin');

CREATE POLICY audit_logs_admin_read ON public.audit_logs
  FOR SELECT
  USING ((SELECT private.is_admin()));

CREATE POLICY price_commission_history_admin ON public.price_commission_history
  FOR SELECT
  USING ((SELECT private.is_admin()));

CREATE POLICY otp_verifications_admin_only ON public.otp_verifications
  FOR ALL
  USING ((SELECT private.is_admin()))
  WITH CHECK ((SELECT private.is_admin()));

CREATE POLICY user_sessions_self_or_admin ON public.user_sessions
  FOR ALL
  USING (user_id = (SELECT private.current_user_id()) OR (SELECT private.is_admin()))
  WITH CHECK (user_id = (SELECT private.current_user_id()) OR (SELECT private.is_admin()));
