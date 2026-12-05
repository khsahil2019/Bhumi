-- ============================================================================
-- PROPERTY NETWORK - Final Business Rules Alignment (Migration 005)
-- Enforces:
--   - Admin-first lead review & broker lead submission
--   - Site visit approval workflow + gated exact location release
--   - Explicit revocable, time-bound owner_access_grants
--   - Price-difference commission math with approved_expenses, double-counting guard,
--     <=100% validation, unallocated_reserve, and on_hold 2-level referral rewards
--   - Admin configurable platform_settings & DPDP consents tracking
-- ============================================================================

-- 1. Leads: support NEW_ADMIN_REVIEW, ASSIGNED, DUPLICATE, WON and lead source
ALTER TABLE public.leads
  ADD COLUMN IF NOT EXISTS source text NOT NULL DEFAULT 'buyer_enquiry';

ALTER TABLE public.leads
  DROP CONSTRAINT IF EXISTS leads_source_check,
  ADD CONSTRAINT leads_source_check CHECK (
    source IN ('buyer_enquiry', 'broker_submitted', 'admin_manual')
  );

ALTER TABLE public.leads
  DROP CONSTRAINT IF EXISTS leads_status_check,
  ADD CONSTRAINT leads_status_check CHECK (
    status IN (
      'new_admin_review',
      'new',
      'assigned',
      'contacted',
      'interested',
      'site_visit_scheduled',
      'site_visit_completed',
      'negotiation',
      'booking_pending',
      'deal_closed',
      'won',
      'lost',
      'duplicate',
      'follow_up_required'
    )
  );

-- 2. Site Visits: Admin approval workflow & exact location gate
ALTER TABLE public.site_visits
  ADD COLUMN IF NOT EXISTS requested_date timestamptz,
  ADD COLUMN IF NOT EXISTS approved_date timestamptz,
  ADD COLUMN IF NOT EXISTS approved_by uuid REFERENCES public.users(id),
  ADD COLUMN IF NOT EXISTS admin_notes text,
  ADD COLUMN IF NOT EXISTS exact_location_released boolean NOT NULL DEFAULT false;

UPDATE public.site_visits
   SET requested_date = COALESCE(requested_date, scheduled_at),
       approved_date = CASE WHEN status IN ('confirmed', 'completed') THEN COALESCE(approved_date, scheduled_at) ELSE approved_date END,
       exact_location_released = CASE WHEN status IN ('approved', 'confirmed', 'completed', 'rescheduled') THEN true ELSE false END
 WHERE requested_date IS NULL;

ALTER TABLE public.site_visits
  DROP CONSTRAINT IF EXISTS site_visits_status_check,
  ADD CONSTRAINT site_visits_status_check CHECK (
    status IN (
      'requested',
      'approved',
      'rescheduled',
      'rejected',
      'scheduled',
      'confirmed',
      'completed',
      'cancelled',
      'no_show'
    )
  );

-- 3. Explicit Revocable, Field-Scoped, Time-Bound Owner Access Grants
CREATE TABLE IF NOT EXISTS public.owner_access_grants (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  property_id uuid NOT NULL REFERENCES public.properties(id) ON DELETE CASCADE,
  broker_id uuid NOT NULL REFERENCES public.brokers(id) ON DELETE CASCADE,
  granted_by uuid REFERENCES public.users(id),
  fields_allowed text[] NOT NULL DEFAULT ARRAY['full_name', 'phone']::text[],
  expires_at timestamptz,
  revoked_at timestamptz,
  reason text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE UNIQUE INDEX IF NOT EXISTS owner_access_grants_active_uidx
  ON public.owner_access_grants (property_id, broker_id)
  WHERE revoked_at IS NULL;
CREATE INDEX IF NOT EXISTS owner_access_grants_lookup_idx
  ON public.owner_access_grants (broker_id, property_id, revoked_at, expires_at);

-- Backfill active grants for any existing assignments that had can_view_owner_details = true
INSERT INTO public.owner_access_grants (property_id, broker_id, granted_by, fields_allowed, reason)
SELECT pa.property_id, pa.broker_id, pa.assigned_by, ARRAY['full_name', 'phone', 'email']::text[], 'Migrated from initial assignment'
  FROM public.property_assignments pa
 WHERE pa.is_active = true
   AND pa.can_view_owner_details = true
   AND NOT EXISTS (
     SELECT 1 FROM public.owner_access_grants g
      WHERE g.property_id = pa.property_id AND g.broker_id = pa.broker_id AND g.revoked_at IS NULL
   );

-- 4. Properties & Financial Terms: Separate owner brokerage field (double-counting guard) & <=100% validation
ALTER TABLE public.properties
  ADD COLUMN IF NOT EXISTS owner_brokerage_amount numeric(14,2) NOT NULL DEFAULT 0 CHECK (owner_brokerage_amount >= 0),
  ADD COLUMN IF NOT EXISTS brokerage_treatment text NOT NULL DEFAULT 'separate_from_margin';

ALTER TABLE public.properties
  DROP CONSTRAINT IF EXISTS properties_brokerage_treatment_check,
  ADD CONSTRAINT properties_brokerage_treatment_check CHECK (
    brokerage_treatment IN ('within_margin', 'separate_from_margin')
  );

ALTER TABLE public.commission_rules
  DROP CONSTRAINT IF EXISTS commission_rules_share_sum_check,
  ADD CONSTRAINT commission_rules_share_sum_check CHECK (
    direct_broker_share_pct >= 0 AND
    level2_referrer_share_pct >= 0 AND
    level3_referrer_share_pct >= 0 AND
    company_reserve_pct >= 0 AND
    (direct_broker_share_pct + level2_referrer_share_pct + level3_referrer_share_pct + company_reserve_pct) <= 100.00
  );

-- 5. Transactions & Ledger: Approved expenses, owner brokerage, distributable pool, unallocated reserve, overrides
ALTER TABLE public.transactions
  ADD COLUMN IF NOT EXISTS approved_expenses numeric(14,2) NOT NULL DEFAULT 0 CHECK (approved_expenses >= 0),
  ADD COLUMN IF NOT EXISTS owner_brokerage_amount numeric(14,2) NOT NULL DEFAULT 0 CHECK (owner_brokerage_amount >= 0),
  ADD COLUMN IF NOT EXISTS brokerage_treatment text NOT NULL DEFAULT 'separate_from_margin',
  ADD COLUMN IF NOT EXISTS manual_commission_override numeric(14,2),
  ADD COLUMN IF NOT EXISTS manual_override_reason text;

ALTER TABLE public.commission_ledger
  ADD COLUMN IF NOT EXISTS approved_expenses numeric(14,2) NOT NULL DEFAULT 0 CHECK (approved_expenses >= 0),
  ADD COLUMN IF NOT EXISTS distributable_pool numeric(14,2) NOT NULL DEFAULT 0 CHECK (distributable_pool >= 0),
  ADD COLUMN IF NOT EXISTS unallocated_reserve numeric(14,2) NOT NULL DEFAULT 0 CHECK (unallocated_reserve >= 0),
  ADD COLUMN IF NOT EXISTS owner_brokerage_amount numeric(14,2) NOT NULL DEFAULT 0 CHECK (owner_brokerage_amount >= 0);

UPDATE public.commission_ledger
   SET distributable_pool = commission_pool
 WHERE distributable_pool = 0 AND commission_pool > 0;

-- 6. Referral Rewards: support on_hold state with Admin reason + allow levels (1,2,3)
ALTER TABLE public.referral_rewards
  ADD COLUMN IF NOT EXISTS hold_reason text;

ALTER TABLE public.referral_rewards
  DROP CONSTRAINT IF EXISTS referral_rewards_status_check,
  ADD CONSTRAINT referral_rewards_status_check CHECK (
    status IN ('pending_approval', 'approved', 'on_hold', 'paid', 'forfeited')
  );

ALTER TABLE public.referral_rewards
  DROP CONSTRAINT IF EXISTS referral_rewards_referral_level_check,
  ADD CONSTRAINT referral_rewards_referral_level_check CHECK (referral_level IN (1, 2, 3));

-- 7. Platform Commercial Settings (Spec Section 12 - Admin configurable, never hardcoded)
CREATE TABLE IF NOT EXISTS public.platform_settings (
  id integer PRIMARY KEY DEFAULT 1 CHECK (id = 1),
  default_direct_broker_pct numeric(5,2) NOT NULL DEFAULT 50.00,
  default_admin_share_pct numeric(5,2) NOT NULL DEFAULT 40.00,
  default_level1_referral_pct numeric(5,2) NOT NULL DEFAULT 5.00,
  default_level2_referral_pct numeric(5,2) NOT NULL DEFAULT 5.00,
  default_tds_pct numeric(5,2) NOT NULL DEFAULT 5.00,
  expense_treatment text NOT NULL DEFAULT 'deduct_before_distribution' CHECK (
    expense_treatment IN ('deduct_before_distribution', 'company_account')
  ),
  payout_timing text NOT NULL DEFAULT 'after_full_owner_settlement' CHECK (
    payout_timing IN ('after_admin_approval', 'after_registration_and_payment', 'after_full_owner_settlement')
  ),
  updated_by uuid REFERENCES public.users(id),
  updated_at timestamptz NOT NULL DEFAULT now()
);

INSERT INTO public.platform_settings (id) VALUES (1) ON CONFLICT (id) DO NOTHING;

-- 8. DPDP Consents Registry (Spec Section 3.1 & 9)
CREATE TABLE IF NOT EXISTS public.consents (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  purpose text NOT NULL,
  policy_version text NOT NULL DEFAULT '2025.1',
  consented_at timestamptz NOT NULL DEFAULT now(),
  withdrawn_at timestamptz
);
CREATE INDEX IF NOT EXISTS consents_user_purpose_idx ON public.consents (user_id, purpose, consented_at DESC);

-- Triggers for new mutable tables
DROP TRIGGER IF EXISTS trg_owner_access_grants_updated_at ON public.owner_access_grants;
CREATE TRIGGER trg_owner_access_grants_updated_at
  BEFORE UPDATE ON public.owner_access_grants
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

DROP TRIGGER IF EXISTS trg_platform_settings_updated_at ON public.platform_settings;
CREATE TRIGGER trg_platform_settings_updated_at
  BEFORE UPDATE ON public.platform_settings
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
