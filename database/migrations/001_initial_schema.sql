-- ============================================================================
-- PROPERTY NETWORK - Initial Normalized PostgreSQL Schema (Migration 001)
-- Compatible with PostgreSQL 14+ and Supabase PostgreSQL 15+
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- Sequence helpers for human-readable business codes
CREATE SEQUENCE IF NOT EXISTS seq_buyer_code START 1001;
CREATE SEQUENCE IF NOT EXISTS seq_broker_code START 1001;
CREATE SEQUENCE IF NOT EXISTS seq_owner_code START 1001;
CREATE SEQUENCE IF NOT EXISTS seq_property_code START 1001;
CREATE SEQUENCE IF NOT EXISTS seq_enquiry_code START 1001;
CREATE SEQUENCE IF NOT EXISTS seq_lead_code START 1001;
CREATE SEQUENCE IF NOT EXISTS seq_booking_code START 1001;
CREATE SEQUENCE IF NOT EXISTS seq_transaction_code START 1001;
CREATE SEQUENCE IF NOT EXISTS seq_payment_code START 1001;
CREATE SEQUENCE IF NOT EXISTS seq_ticket_code START 1001;
CREATE SEQUENCE IF NOT EXISTS seq_admin_code START 101;

-- Updated-at trigger function
CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$;

-- 1. users
CREATE TABLE public.users (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  email text UNIQUE,
  phone text UNIQUE,
  password_hash text NOT NULL,
  role text NOT NULL CHECK (
    role IN (
      'super_admin',
      'property_manager',
      'finance_manager',
      'broker_manager',
      'broker',
      'buyer'
    )
  ),
  status text NOT NULL DEFAULT 'active' CHECK (
    status IN ('active', 'inactive', 'suspended', 'pending_approval')
  ),
  is_phone_verified boolean NOT NULL DEFAULT false,
  is_email_verified boolean NOT NULL DEFAULT false,
  must_change_password boolean NOT NULL DEFAULT false,
  two_factor_enabled boolean NOT NULL DEFAULT false,
  two_factor_secret text,
  last_login_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT users_contact_check CHECK (email IS NOT NULL OR phone IS NOT NULL)
);
CREATE INDEX users_role_status_idx ON public.users (role, status);

-- 2. user_profiles
CREATE TABLE public.user_profiles (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL UNIQUE REFERENCES public.users(id) ON DELETE CASCADE,
  full_name text NOT NULL,
  avatar_url text,
  date_of_birth date,
  address_line text,
  city text,
  state text,
  pin_code text,
  preferred_language text NOT NULL DEFAULT 'en',
  notification_preferences jsonb NOT NULL DEFAULT '{"push": true, "email": true, "whatsapp": true, "sms": true}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX user_profiles_city_state_idx ON public.user_profiles (state, city);

-- 3. buyers
CREATE TABLE public.buyers (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL UNIQUE REFERENCES public.users(id) ON DELETE CASCADE,
  buyer_code text NOT NULL UNIQUE DEFAULT ('PN-BUY-' || nextval('seq_buyer_code')),
  preferred_cities text[] NOT NULL DEFAULT '{}',
  preferred_categories text[] NOT NULL DEFAULT '{}',
  min_budget numeric(14,2) CHECK (min_budget IS NULL OR min_budget >= 0),
  max_budget numeric(14,2) CHECK (max_budget IS NULL OR max_budget >= 0),
  kyc_status text NOT NULL DEFAULT 'not_submitted' CHECK (
    kyc_status IN ('not_submitted', 'pending', 'verified', 'rejected')
  ),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT buyers_budget_range_check CHECK (
    min_budget IS NULL OR max_budget IS NULL OR max_budget >= min_budget
  )
);

-- 6. broker_ranks (defined prior to brokers for FK reference)
CREATE TABLE public.broker_ranks (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL UNIQUE CHECK (name IN ('Bronze', 'Silver', 'Gold', 'Diamond')),
  display_order integer NOT NULL UNIQUE,
  min_completed_deals integer NOT NULL DEFAULT 0 CHECK (min_completed_deals >= 0),
  min_sales_volume numeric(14,2) NOT NULL DEFAULT 0 CHECK (min_sales_volume >= 0),
  min_satisfaction_score numeric(3,2) NOT NULL DEFAULT 0 CHECK (min_satisfaction_score BETWEEN 0 AND 5),
  min_valid_conversion_pct numeric(5,2) NOT NULL DEFAULT 0 CHECK (min_valid_conversion_pct BETWEEN 0 AND 100),
  commission_bonus_pct numeric(5,2) NOT NULL DEFAULT 0 CHECK (commission_bonus_pct >= 0),
  monthly_target_deals integer NOT NULL DEFAULT 0,
  monthly_target_volume numeric(14,2) NOT NULL DEFAULT 0,
  renewal_period_days integer NOT NULL DEFAULT 90,
  gift_eligibility_rules jsonb NOT NULL DEFAULT '{}'::jsonb,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- 4. brokers
CREATE TABLE public.brokers (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL UNIQUE REFERENCES public.users(id) ON DELETE CASCADE,
  broker_code text NOT NULL UNIQUE DEFAULT ('PN-BRK-' || nextval('seq_broker_code')),
  username text NOT NULL UNIQUE,
  license_number text,
  city text,
  state text,
  rank_id uuid REFERENCES public.broker_ranks(id),
  kyc_status text NOT NULL DEFAULT 'not_submitted' CHECK (
    kyc_status IN ('not_submitted', 'pending', 'verified', 'rejected')
  ),
  commission_eligible boolean NOT NULL DEFAULT true,
  compliance_score numeric(5,2) NOT NULL DEFAULT 100.00 CHECK (compliance_score BETWEEN 0 AND 100),
  customer_satisfaction numeric(3,2) NOT NULL DEFAULT 5.00 CHECK (customer_satisfaction BETWEEN 0 AND 5),
  approved_by uuid REFERENCES public.users(id),
  approved_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX brokers_rank_id_idx ON public.brokers (rank_id);
CREATE INDEX brokers_approved_by_idx ON public.brokers (approved_by);
CREATE INDEX brokers_city_state_idx ON public.brokers (state, city);

-- 5. broker_referrals (Admin-controlled 3-level hierarchy, no cycles, permanent history)
CREATE TABLE public.broker_referrals (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  referrer_broker_id uuid NOT NULL REFERENCES public.brokers(id) ON DELETE RESTRICT,
  referred_broker_id uuid NOT NULL REFERENCES public.brokers(id) ON DELETE RESTRICT,
  status text NOT NULL DEFAULT 'pending' CHECK (
    status IN ('pending', 'approved', 'rejected', 'revoked')
  ),
  approved_by uuid REFERENCES public.users(id),
  approved_at timestamptz,
  notes text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT broker_referrals_no_self_ref CHECK (referrer_broker_id <> referred_broker_id),
  CONSTRAINT broker_referrals_unique_referred UNIQUE (referred_broker_id)
);
CREATE INDEX broker_referrals_referrer_idx ON public.broker_referrals (referrer_broker_id, status);
CREATE INDEX broker_referrals_approved_by_idx ON public.broker_referrals (approved_by);

-- Prevent circular referral chains (A -> B -> C -> A)
CREATE OR REPLACE FUNCTION public.prevent_circular_broker_referral()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
  v_curr uuid;
  v_depth integer := 0;
BEGIN
  v_curr := NEW.referrer_broker_id;
  WHILE v_curr IS NOT NULL AND v_depth < 25 LOOP
    IF v_curr = NEW.referred_broker_id THEN
      RAISE EXCEPTION 'Circular broker referral relationship is prohibited';
    END IF;
    SELECT referrer_broker_id
      INTO v_curr
      FROM public.broker_referrals
     WHERE referred_broker_id = v_curr
       AND status IN ('pending', 'approved');
    v_depth := v_depth + 1;
  END LOOP;
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_prevent_circular_broker_referral
BEFORE INSERT OR UPDATE ON public.broker_referrals
FOR EACH ROW EXECUTE FUNCTION public.prevent_circular_broker_referral();

-- 10. property_owners (Restricted table — NEVER exposed to buyers)
CREATE TABLE public.property_owners (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_code text NOT NULL UNIQUE DEFAULT ('PN-OWN-' || nextval('seq_owner_code')),
  full_name text NOT NULL,
  phone text NOT NULL,
  alternate_phone text,
  email text,
  address text,
  pan_number text,
  notes text,
  created_by uuid REFERENCES public.users(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX property_owners_created_by_idx ON public.property_owners (created_by);

-- 7. properties
CREATE TABLE public.properties (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  property_code text NOT NULL UNIQUE DEFAULT ('PN-PROP-' || nextval('seq_property_code')),
  title text NOT NULL,
  description text NOT NULL,
  category text NOT NULL CHECK (
    category IN ('residential_plot', 'flat_apartment', 'independent_house', 'commercial')
  ),
  status text NOT NULL DEFAULT 'draft' CHECK (
    status IN (
      'draft',
      'pending_verification',
      'approved',
      'active',
      'reserved',
      'sold',
      'inactive',
      'rejected'
    )
  ),
  availability_status text NOT NULL DEFAULT 'available' CHECK (
    availability_status IN ('available', 'reserved', 'sold', 'hold')
  ),
  state text NOT NULL,
  city text NOT NULL,
  locality text NOT NULL,
  area_name text,
  pin_code text NOT NULL,
  approximate_location text NOT NULL,
  exact_address text,
  exact_plot_number text,
  latitude numeric(10,7),
  longitude numeric(10,7),
  plot_size_sqft numeric(12,2) CHECK (plot_size_sqft IS NULL OR plot_size_sqft >= 0),
  built_up_area_sqft numeric(12,2) CHECK (built_up_area_sqft IS NULL OR built_up_area_sqft >= 0),
  dimensions text,
  facing_direction text CHECK (
    facing_direction IS NULL OR facing_direction IN (
      'North', 'South', 'East', 'West', 'North-East', 'North-West', 'South-East', 'South-West'
    )
  ),
  road_width_ft numeric(6,2),
  construction_status text NOT NULL DEFAULT 'ready_to_move' CHECK (
    construction_status IN ('ready_to_move', 'under_construction')
  ),
  amenities jsonb NOT NULL DEFAULT '[]'::jsonb,
  nearby_facilities jsonb NOT NULL DEFAULT '[]'::jsonb,
  public_display_price numeric(14,2) NOT NULL CHECK (public_display_price > 0),
  broker_base_price numeric(14,2) NOT NULL CHECK (broker_base_price > 0),
  min_acceptable_price numeric(14,2) NOT NULL CHECK (min_acceptable_price > 0),
  max_negotiation_limit numeric(14,2) NOT NULL DEFAULT 0 CHECK (max_negotiation_limit >= 0),
  is_negotiable boolean NOT NULL DEFAULT true,
  is_featured boolean NOT NULL DEFAULT false,
  owner_id uuid REFERENCES public.property_owners(id),
  show_owner_to_assigned_broker boolean NOT NULL DEFAULT false,
  verified_by uuid REFERENCES public.users(id),
  verified_at timestamptz,
  created_by uuid REFERENCES public.users(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX properties_status_avail_idx ON public.properties (status, availability_status);
CREATE INDEX properties_search_loc_idx ON public.properties (state, city, locality, pin_code);
CREATE INDEX properties_category_price_idx ON public.properties (category, public_display_price);
CREATE INDEX properties_featured_created_idx ON public.properties (is_featured DESC, created_at DESC);
CREATE INDEX properties_owner_id_idx ON public.properties (owner_id);
CREATE INDEX properties_created_by_idx ON public.properties (created_by);

-- 8. property_images
CREATE TABLE public.property_images (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  property_id uuid NOT NULL REFERENCES public.properties(id) ON DELETE CASCADE,
  image_url text NOT NULL,
  storage_path text,
  caption text,
  is_primary boolean NOT NULL DEFAULT false,
  sort_order integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX property_images_property_id_idx ON public.property_images (property_id, sort_order);

-- 9. property_documents
CREATE TABLE public.property_documents (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  property_id uuid NOT NULL REFERENCES public.properties(id) ON DELETE CASCADE,
  document_type text NOT NULL,
  title text NOT NULL,
  file_url text NOT NULL,
  storage_path text,
  visibility text NOT NULL DEFAULT 'admin_only' CHECK (
    visibility IN ('public_approved', 'broker_authorized', 'admin_only')
  ),
  uploaded_by uuid REFERENCES public.users(id),
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX property_documents_property_id_idx ON public.property_documents (property_id, visibility);
CREATE INDEX property_documents_uploaded_by_idx ON public.property_documents (uploaded_by);

-- 11. property_assignments
CREATE TABLE public.property_assignments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  property_id uuid NOT NULL REFERENCES public.properties(id) ON DELETE CASCADE,
  broker_id uuid NOT NULL REFERENCES public.brokers(id) ON DELETE CASCADE,
  assigned_by uuid REFERENCES public.users(id),
  can_view_owner_details boolean NOT NULL DEFAULT false,
  can_view_documents boolean NOT NULL DEFAULT false,
  is_active boolean NOT NULL DEFAULT true,
  assigned_at timestamptz NOT NULL DEFAULT now(),
  revoked_at timestamptz,
  CONSTRAINT property_assignments_unique UNIQUE (property_id, broker_id)
);
CREATE INDEX property_assignments_broker_active_idx ON public.property_assignments (broker_id, is_active);
CREATE INDEX property_assignments_assigned_by_idx ON public.property_assignments (assigned_by);

-- 15. enquiries (defined prior to leads for FK reference)
CREATE TABLE public.enquiries (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  enquiry_code text NOT NULL UNIQUE DEFAULT ('PN-ENQ-' || nextval('seq_enquiry_code')),
  property_id uuid NOT NULL REFERENCES public.properties(id) ON DELETE CASCADE,
  buyer_id uuid NOT NULL REFERENCES public.buyers(id) ON DELETE CASCADE,
  enquiry_type text NOT NULL CHECK (
    enquiry_type IN ('enquire_now', 'request_callback', 'schedule_site_visit', 'more_info')
  ),
  message text,
  preferred_visit_date timestamptz,
  status text NOT NULL DEFAULT 'open' CHECK (
    status IN ('open', 'assigned', 'in_progress', 'closed')
  ),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX enquiries_property_id_idx ON public.enquiries (property_id);
CREATE INDEX enquiries_buyer_id_idx ON public.enquiries (buyer_id);

-- 12. leads
CREATE TABLE public.leads (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  lead_code text NOT NULL UNIQUE DEFAULT ('PN-LEAD-' || nextval('seq_lead_code')),
  enquiry_id uuid REFERENCES public.enquiries(id) ON DELETE SET NULL,
  property_id uuid NOT NULL REFERENCES public.properties(id) ON DELETE CASCADE,
  buyer_id uuid NOT NULL REFERENCES public.buyers(id) ON DELETE CASCADE,
  assigned_broker_id uuid REFERENCES public.brokers(id) ON DELETE SET NULL,
  assigned_by uuid REFERENCES public.users(id),
  status text NOT NULL DEFAULT 'new' CHECK (
    status IN (
      'new',
      'contacted',
      'interested',
      'site_visit_scheduled',
      'site_visit_completed',
      'negotiation',
      'booking_pending',
      'deal_closed',
      'lost',
      'follow_up_required'
    )
  ),
  customer_requirements jsonb NOT NULL DEFAULT '{}'::jsonb,
  budget_min numeric(14,2),
  budget_max numeric(14,2),
  next_followup_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX leads_broker_status_idx ON public.leads (assigned_broker_id, status);
CREATE INDEX leads_buyer_id_idx ON public.leads (buyer_id);
CREATE INDEX leads_property_id_idx ON public.leads (property_id);
CREATE INDEX leads_enquiry_id_idx ON public.leads (enquiry_id);

-- 13. lead_followups
CREATE TABLE public.lead_followups (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  lead_id uuid NOT NULL REFERENCES public.leads(id) ON DELETE CASCADE,
  broker_id uuid NOT NULL REFERENCES public.brokers(id) ON DELETE CASCADE,
  note text NOT NULL,
  status_at_time text,
  reminder_at timestamptz,
  is_reminder_sent boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX lead_followups_lead_id_idx ON public.lead_followups (lead_id, created_at DESC);
CREATE INDEX lead_followups_broker_reminder_idx ON public.lead_followups (broker_id, reminder_at) WHERE is_reminder_sent = false;

-- 14. site_visits
CREATE TABLE public.site_visits (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  lead_id uuid NOT NULL REFERENCES public.leads(id) ON DELETE CASCADE,
  property_id uuid NOT NULL REFERENCES public.properties(id) ON DELETE CASCADE,
  buyer_id uuid NOT NULL REFERENCES public.buyers(id) ON DELETE CASCADE,
  broker_id uuid REFERENCES public.brokers(id) ON DELETE SET NULL,
  scheduled_at timestamptz NOT NULL,
  status text NOT NULL DEFAULT 'scheduled' CHECK (
    status IN ('scheduled', 'confirmed', 'completed', 'cancelled', 'no_show')
  ),
  feedback text,
  buyer_rating integer CHECK (buyer_rating IS NULL OR buyer_rating BETWEEN 1 AND 5),
  completed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX site_visits_lead_id_idx ON public.site_visits (lead_id);
CREATE INDEX site_visits_broker_sched_idx ON public.site_visits (broker_id, scheduled_at);
CREATE INDEX site_visits_buyer_id_idx ON public.site_visits (buyer_id);

-- 19. commission_rules
CREATE TABLE public.commission_rules (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  property_id uuid UNIQUE REFERENCES public.properties(id) ON DELETE CASCADE,
  name text NOT NULL,
  calculation_basis text NOT NULL DEFAULT 'eligible_commission_base' CHECK (
    calculation_basis IN ('gross_price_difference', 'eligible_commission_base', 'sale_price_percentage', 'fixed')
  ),
  slabs jsonb NOT NULL,
  direct_broker_share_pct numeric(5,2) NOT NULL DEFAULT 70.00,
  level2_referrer_share_pct numeric(5,2) NOT NULL DEFAULT 15.00,
  level3_referrer_share_pct numeric(5,2) NOT NULL DEFAULT 5.00,
  company_reserve_pct numeric(5,2) NOT NULL DEFAULT 10.00,
  tds_tax_pct numeric(5,2) NOT NULL DEFAULT 5.00,
  gst_pct numeric(5,2) NOT NULL DEFAULT 0.00,
  gift_eligibility jsonb NOT NULL DEFAULT '[]'::jsonb,
  payment_conditions text,
  is_active boolean NOT NULL DEFAULT true,
  created_by uuid REFERENCES public.users(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT commission_rules_share_sum_check CHECK (
    direct_broker_share_pct + level2_referrer_share_pct + level3_referrer_share_pct + company_reserve_pct = 100.00
  )
);
CREATE INDEX commission_rules_created_by_idx ON public.commission_rules (created_by);

-- 16. bookings
CREATE TABLE public.bookings (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  booking_code text NOT NULL UNIQUE DEFAULT ('PN-BKG-' || nextval('seq_booking_code')),
  property_id uuid NOT NULL REFERENCES public.properties(id) ON DELETE RESTRICT,
  buyer_id uuid NOT NULL REFERENCES public.buyers(id) ON DELETE RESTRICT,
  broker_id uuid NOT NULL REFERENCES public.brokers(id) ON DELETE RESTRICT,
  lead_id uuid REFERENCES public.leads(id) ON DELETE SET NULL,
  agreed_sale_price numeric(14,2) NOT NULL CHECK (agreed_sale_price > 0),
  booking_amount numeric(14,2) NOT NULL CHECK (booking_amount >= 0),
  status text NOT NULL DEFAULT 'requested' CHECK (
    status IN ('requested', 'admin_verified', 'token_confirmed', 'cancelled', 'converted_to_transaction')
  ),
  supporting_evidence_url text,
  verified_by uuid REFERENCES public.users(id),
  verified_at timestamptz,
  rejection_reason text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX bookings_property_id_idx ON public.bookings (property_id);
CREATE INDEX bookings_buyer_id_idx ON public.bookings (buyer_id);
CREATE INDEX bookings_broker_id_idx ON public.bookings (broker_id);
CREATE INDEX bookings_lead_id_idx ON public.bookings (lead_id);
-- Prevent duplicate active bookings for the same property
CREATE UNIQUE INDEX bookings_one_active_per_property_uidx
  ON public.bookings (property_id)
  WHERE status IN ('requested', 'admin_verified', 'token_confirmed', 'converted_to_transaction');

-- 17. transactions
CREATE TABLE public.transactions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  transaction_code text NOT NULL UNIQUE DEFAULT ('PN-TXN-' || nextval('seq_transaction_code')),
  booking_id uuid NOT NULL UNIQUE REFERENCES public.bookings(id) ON DELETE RESTRICT,
  property_id uuid NOT NULL REFERENCES public.properties(id) ON DELETE RESTRICT,
  buyer_id uuid NOT NULL REFERENCES public.buyers(id) ON DELETE RESTRICT,
  broker_id uuid NOT NULL REFERENCES public.brokers(id) ON DELETE RESTRICT,
  agreed_sale_price numeric(14,2) NOT NULL CHECK (agreed_sale_price > 0),
  broker_base_price_snapshot numeric(14,2) NOT NULL CHECK (broker_base_price_snapshot > 0),
  customer_display_price_snapshot numeric(14,2) NOT NULL CHECK (customer_display_price_snapshot > 0),
  commission_rule_snapshot jsonb NOT NULL,
  stage text NOT NULL DEFAULT 'booking_request' CHECK (
    stage IN (
      'customer_enquiry',
      'broker_contact',
      'property_visit',
      'negotiation',
      'booking_request',
      'admin_verification',
      'token_payment_confirmation',
      'agreement_processing',
      'registry_completion',
      'commission_approval',
      'commission_payout',
      'cancelled'
    )
  ),
  deal_documents jsonb NOT NULL DEFAULT '[]'::jsonb,
  evidence_verified boolean NOT NULL DEFAULT false,
  verified_by uuid REFERENCES public.users(id),
  verified_at timestamptz,
  closed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX transactions_property_id_idx ON public.transactions (property_id);
CREATE INDEX transactions_buyer_id_idx ON public.transactions (buyer_id);
CREATE INDEX transactions_broker_id_idx ON public.transactions (broker_id);
CREATE INDEX transactions_stage_idx ON public.transactions (stage);
-- Prevent duplicate non-cancelled transactions on the same property
CREATE UNIQUE INDEX transactions_one_active_per_property_uidx
  ON public.transactions (property_id)
  WHERE stage <> 'cancelled';

-- 18. payments
CREATE TABLE public.payments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  payment_code text NOT NULL UNIQUE DEFAULT ('PN-PAY-' || nextval('seq_payment_code')),
  transaction_id uuid REFERENCES public.transactions(id) ON DELETE CASCADE,
  booking_id uuid REFERENCES public.bookings(id) ON DELETE CASCADE,
  payer_user_id uuid REFERENCES public.users(id),
  payment_type text NOT NULL CHECK (
    payment_type IN (
      'token',
      'booking_advance',
      'installment',
      'final_settlement',
      'commission_payout',
      'referral_payout',
      'refund'
    )
  ),
  amount numeric(14,2) NOT NULL CHECK (amount > 0),
  payment_method text NOT NULL DEFAULT 'bank_transfer',
  reference_number text,
  status text NOT NULL DEFAULT 'pending' CHECK (
    status IN ('pending', 'confirmed', 'failed', 'refunded')
  ),
  receipt_url text,
  confirmed_by uuid REFERENCES public.users(id),
  confirmed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX payments_transaction_id_idx ON public.payments (transaction_id);
CREATE INDEX payments_booking_id_idx ON public.payments (booking_id);
CREATE INDEX payments_payer_user_id_idx ON public.payments (payer_user_id);

-- 20. commission_ledger
CREATE TABLE public.commission_ledger (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  transaction_id uuid NOT NULL UNIQUE REFERENCES public.transactions(id) ON DELETE RESTRICT,
  property_id uuid NOT NULL REFERENCES public.properties(id) ON DELETE RESTRICT,
  broker_id uuid NOT NULL REFERENCES public.brokers(id) ON DELETE RESTRICT,
  closing_price numeric(14,2) NOT NULL,
  broker_base_price numeric(14,2) NOT NULL,
  gross_price_difference numeric(14,2) NOT NULL,
  commission_pool numeric(14,2) NOT NULL CHECK (commission_pool >= 0),
  direct_broker_gross numeric(14,2) NOT NULL CHECK (direct_broker_gross >= 0),
  rank_bonus_amount numeric(14,2) NOT NULL DEFAULT 0 CHECK (rank_bonus_amount >= 0),
  referral_rewards_total numeric(14,2) NOT NULL DEFAULT 0 CHECK (referral_rewards_total >= 0),
  company_revenue numeric(14,2) NOT NULL CHECK (company_revenue >= 0),
  tax_deduction_tds numeric(14,2) NOT NULL DEFAULT 0 CHECK (tax_deduction_tds >= 0),
  other_deductions numeric(14,2) NOT NULL DEFAULT 0 CHECK (other_deductions >= 0),
  direct_broker_net_payable numeric(14,2) NOT NULL CHECK (direct_broker_net_payable >= 0),
  calculation_breakdown jsonb NOT NULL,
  status text NOT NULL DEFAULT 'calculated' CHECK (
    status IN ('calculated', 'pending_approval', 'approved', 'paid', 'held', 'reversed')
  ),
  approved_by uuid REFERENCES public.users(id),
  approved_at timestamptz,
  paid_at timestamptz,
  payout_reference text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX commission_ledger_broker_status_idx ON public.commission_ledger (broker_id, status);
CREATE INDEX commission_ledger_property_id_idx ON public.commission_ledger (property_id);

-- 21. referral_rewards
CREATE TABLE public.referral_rewards (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  commission_ledger_id uuid NOT NULL REFERENCES public.commission_ledger(id) ON DELETE CASCADE,
  transaction_id uuid NOT NULL REFERENCES public.transactions(id) ON DELETE RESTRICT,
  beneficiary_broker_id uuid NOT NULL REFERENCES public.brokers(id) ON DELETE RESTRICT,
  source_broker_id uuid NOT NULL REFERENCES public.brokers(id) ON DELETE RESTRICT,
  referral_level integer NOT NULL CHECK (referral_level IN (2, 3)),
  share_pct numeric(5,2) NOT NULL CHECK (share_pct >= 0),
  gross_amount numeric(14,2) NOT NULL CHECK (gross_amount >= 0),
  tax_deduction numeric(14,2) NOT NULL DEFAULT 0 CHECK (tax_deduction >= 0),
  net_amount numeric(14,2) NOT NULL CHECK (net_amount >= 0),
  status text NOT NULL DEFAULT 'pending_approval' CHECK (
    status IN ('pending_approval', 'approved', 'paid', 'forfeited')
  ),
  approved_by uuid REFERENCES public.users(id),
  approved_at timestamptz,
  paid_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT referral_rewards_unique_txn_level UNIQUE (transaction_id, beneficiary_broker_id, referral_level)
);
CREATE INDEX referral_rewards_beneficiary_status_idx ON public.referral_rewards (beneficiary_broker_id, status);
CREATE INDEX referral_rewards_ledger_id_idx ON public.referral_rewards (commission_ledger_id);

-- 22. gift_rewards
CREATE TABLE public.gift_rewards (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  broker_id uuid NOT NULL REFERENCES public.brokers(id) ON DELETE RESTRICT,
  transaction_id uuid REFERENCES public.transactions(id) ON DELETE SET NULL,
  rank_id uuid REFERENCES public.broker_ranks(id),
  gift_name text NOT NULL,
  estimated_value numeric(14,2) NOT NULL CHECK (estimated_value >= 0),
  eligibility_reason text NOT NULL,
  budget_approved boolean NOT NULL DEFAULT false,
  tax_compliant boolean NOT NULL DEFAULT false,
  status text NOT NULL DEFAULT 'eligible' CHECK (
    status IN ('eligible', 'pending_approval', 'approved', 'dispatched', 'delivered', 'rejected')
  ),
  approved_by uuid REFERENCES public.users(id),
  approved_at timestamptz,
  delivered_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX gift_rewards_broker_status_idx ON public.gift_rewards (broker_id, status);
CREATE INDEX gift_rewards_transaction_id_idx ON public.gift_rewards (transaction_id);

-- 23. kyc_documents
CREATE TABLE public.kyc_documents (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  user_role text NOT NULL CHECK (user_role IN ('buyer', 'broker')),
  document_type text NOT NULL CHECK (
    document_type IN (
      'pan_card',
      'identity_proof',
      'address_proof',
      'financial_eligibility',
      'rera_certificate',
      'other'
    )
  ),
  document_number_masked text,
  encrypted_storage_path text NOT NULL,
  encryption_key_id text,
  consent_accepted boolean NOT NULL DEFAULT false,
  consent_accepted_at timestamptz,
  purpose text NOT NULL,
  retention_until timestamptz NOT NULL,
  verification_status text NOT NULL DEFAULT 'pending' CHECK (
    verification_status IN ('pending', 'verified', 'rejected', 'expired')
  ),
  reviewed_by uuid REFERENCES public.users(id),
  reviewed_at timestamptz,
  rejection_reason text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX kyc_documents_user_status_idx ON public.kyc_documents (user_id, verification_status);

-- 24. notifications
CREATE TABLE public.notifications (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  recipient_role text,
  channel text NOT NULL DEFAULT 'in_app' CHECK (
    channel IN ('in_app', 'push', 'whatsapp', 'email', 'sms')
  ),
  title text NOT NULL,
  body text NOT NULL,
  event_type text NOT NULL,
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  is_read boolean NOT NULL DEFAULT false,
  read_at timestamptz,
  delivery_status text NOT NULL DEFAULT 'sent' CHECK (
    delivery_status IN ('queued', 'sent', 'delivered', 'failed')
  ),
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX notifications_user_read_idx ON public.notifications (user_id, is_read, created_at DESC);

-- 25. admin_users
CREATE TABLE public.admin_users (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL UNIQUE REFERENCES public.users(id) ON DELETE CASCADE,
  admin_code text NOT NULL UNIQUE DEFAULT ('PN-ADM-' || nextval('seq_admin_code')),
  department text NOT NULL DEFAULT 'Operations',
  permission_group text NOT NULL CHECK (
    permission_group IN ('super_admin', 'property_manager', 'finance_manager', 'broker_manager')
  ),
  permissions jsonb NOT NULL DEFAULT '[]'::jsonb,
  is_super_admin boolean NOT NULL DEFAULT false,
  created_by uuid REFERENCES public.users(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- 26. audit_logs (immutable append-only log)
CREATE TABLE public.audit_logs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  actor_user_id uuid REFERENCES public.users(id) ON DELETE SET NULL,
  actor_role text,
  action text NOT NULL,
  entity_type text NOT NULL,
  entity_id uuid,
  previous_values jsonb,
  new_values jsonb,
  reason text,
  ip_address text,
  user_agent text,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX audit_logs_entity_idx ON public.audit_logs (entity_type, entity_id, created_at DESC);
CREATE INDEX audit_logs_actor_idx ON public.audit_logs (actor_user_id, created_at DESC);

-- 27. support_tickets
CREATE TABLE public.support_tickets (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  ticket_code text NOT NULL UNIQUE DEFAULT ('PN-TKT-' || nextval('seq_ticket_code')),
  user_id uuid NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  category text NOT NULL DEFAULT 'general',
  subject text NOT NULL,
  description text NOT NULL,
  priority text NOT NULL DEFAULT 'medium' CHECK (
    priority IN ('low', 'medium', 'high', 'urgent')
  ),
  status text NOT NULL DEFAULT 'open' CHECK (
    status IN ('open', 'in_progress', 'resolved', 'closed')
  ),
  assigned_to uuid REFERENCES public.users(id),
  resolution_notes text,
  resolved_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX support_tickets_user_status_idx ON public.support_tickets (user_id, status);

-- Supporting Tables: Price & Commission History (Section 5.E), Wishlists, Recently Viewed, OTPs, Sessions
CREATE TABLE public.price_commission_history (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  property_id uuid NOT NULL REFERENCES public.properties(id) ON DELETE CASCADE,
  admin_user_id uuid NOT NULL REFERENCES public.users(id),
  field_changed text NOT NULL,
  previous_value jsonb NOT NULL,
  new_value jsonb NOT NULL,
  reason text NOT NULL,
  changed_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX price_commission_history_prop_idx ON public.price_commission_history (property_id, changed_at DESC);

CREATE TABLE public.wishlists (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  buyer_id uuid NOT NULL REFERENCES public.buyers(id) ON DELETE CASCADE,
  property_id uuid NOT NULL REFERENCES public.properties(id) ON DELETE CASCADE,
  last_known_price numeric(14,2) NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT wishlists_unique UNIQUE (buyer_id, property_id)
);
CREATE INDEX wishlists_property_id_idx ON public.wishlists (property_id);

CREATE TABLE public.recently_viewed (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  buyer_id uuid NOT NULL REFERENCES public.buyers(id) ON DELETE CASCADE,
  property_id uuid NOT NULL REFERENCES public.properties(id) ON DELETE CASCADE,
  viewed_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT recently_viewed_unique UNIQUE (buyer_id, property_id)
);
CREATE INDEX recently_viewed_buyer_time_idx ON public.recently_viewed (buyer_id, viewed_at DESC);

CREATE TABLE public.otp_verifications (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  target text NOT NULL,
  channel text NOT NULL CHECK (channel IN ('sms', 'email', '2fa')),
  purpose text NOT NULL CHECK (purpose IN ('register', 'login', 'reset_password', 'admin_2fa', 'broker_activation')),
  otp_hash text NOT NULL,
  expires_at timestamptz NOT NULL,
  attempts integer NOT NULL DEFAULT 0,
  verified_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX otp_verifications_target_purpose_idx ON public.otp_verifications (target, purpose, created_at DESC);

CREATE TABLE public.user_sessions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  refresh_token_hash text NOT NULL,
  device_info text,
  ip_address text,
  expires_at timestamptz NOT NULL,
  revoked_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX user_sessions_user_active_idx ON public.user_sessions (user_id, expires_at) WHERE revoked_at IS NULL;

-- Attach updated_at triggers across mutable tables
DO $$
DECLARE
  t text;
BEGIN
  FOREACH t IN ARRAY ARRAY[
    'users', 'user_profiles', 'buyers', 'broker_ranks', 'brokers',
    'broker_referrals', 'property_owners', 'properties', 'enquiries',
    'leads', 'site_visits', 'commission_rules', 'bookings',
    'transactions', 'payments', 'commission_ledger', 'referral_rewards',
    'gift_rewards', 'kyc_documents', 'admin_users', 'support_tickets'
  ]
  LOOP
    EXECUTE format(
      'CREATE TRIGGER trg_%I_updated_at BEFORE UPDATE ON public.%I FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();',
      t, t
    );
  END LOOP;
END $$;
