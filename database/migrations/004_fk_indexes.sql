-- Index all remaining reviewer/audit/lookup foreign keys for fast JOINs and DELETE cascades
CREATE INDEX IF NOT EXISTS properties_verified_by_idx ON public.properties (verified_by);
CREATE INDEX IF NOT EXISTS leads_assigned_by_idx ON public.leads (assigned_by);
CREATE INDEX IF NOT EXISTS site_visits_property_id_idx ON public.site_visits (property_id);
CREATE INDEX IF NOT EXISTS bookings_verified_by_idx ON public.bookings (verified_by);
CREATE INDEX IF NOT EXISTS transactions_verified_by_idx ON public.transactions (verified_by);
CREATE INDEX IF NOT EXISTS payments_confirmed_by_idx ON public.payments (confirmed_by);
CREATE INDEX IF NOT EXISTS commission_ledger_approved_by_idx ON public.commission_ledger (approved_by);
CREATE INDEX IF NOT EXISTS referral_rewards_source_broker_id_idx ON public.referral_rewards (source_broker_id);
CREATE INDEX IF NOT EXISTS referral_rewards_approved_by_idx ON public.referral_rewards (approved_by);
CREATE INDEX IF NOT EXISTS support_tickets_assigned_to_idx ON public.support_tickets (assigned_to);
CREATE INDEX IF NOT EXISTS gift_rewards_rank_id_idx ON public.gift_rewards (rank_id);
CREATE INDEX IF NOT EXISTS gift_rewards_approved_by_idx ON public.gift_rewards (approved_by);
CREATE INDEX IF NOT EXISTS kyc_documents_reviewed_by_idx ON public.kyc_documents (reviewed_by);
CREATE INDEX IF NOT EXISTS price_commission_history_admin_idx ON public.price_commission_history (admin_user_id);
CREATE INDEX IF NOT EXISTS admin_users_created_by_idx ON public.admin_users (created_by);
