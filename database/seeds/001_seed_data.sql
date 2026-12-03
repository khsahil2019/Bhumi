-- ============================================================================
-- PROPERTY NETWORK - Idempotent Seed Data (Seed 001)
-- ============================================================================

DO $$
DECLARE
  v_super_admin_id uuid := '11111111-1111-4111-8111-111111111101';
  v_prop_mgr_id    uuid := '11111111-1111-4111-8111-111111111102';
  v_fin_mgr_id     uuid := '11111111-1111-4111-8111-111111111103';
  v_brk_mgr_id     uuid := '11111111-1111-4111-8111-111111111104';

  v_user_broker_a  uuid := '22222222-2222-4222-8222-222222222201';
  v_user_broker_b  uuid := '22222222-2222-4222-8222-222222222202';
  v_user_broker_c  uuid := '22222222-2222-4222-8222-222222222203';
  v_user_broker_d  uuid := '22222222-2222-4222-8222-222222222204';

  v_user_buyer_1   uuid := '33333333-3333-4333-8333-333333333301';
  v_user_buyer_2   uuid := '33333333-3333-4333-8333-333333333302';

  v_rank_bronze    uuid := '44444444-4444-4444-8444-444444444401';
  v_rank_silver    uuid := '44444444-4444-4444-8444-444444444402';
  v_rank_gold      uuid := '44444444-4444-4444-8444-444444444403';
  v_rank_diamond   uuid := '44444444-4444-4444-8444-444444444404';

  v_broker_a_id    uuid := '55555555-5555-4555-8555-555555555501';
  v_broker_b_id    uuid := '55555555-5555-4555-8555-555555555502';
  v_broker_c_id    uuid := '55555555-5555-4555-8555-555555555503';
  v_broker_d_id    uuid := '55555555-5555-4555-8555-555555555504';

  v_buyer_1_id     uuid := '66666666-6666-4666-8666-666666666601';
  v_buyer_2_id     uuid := '66666666-6666-4666-8666-666666666602';

  v_owner_1_id     uuid := '77777777-7777-4777-8777-777777777701';
  v_owner_2_id     uuid := '77777777-7777-4777-8777-777777777702';

  v_prop_1_id      uuid := '88888888-8888-4888-8888-888888888801';
  v_prop_2_id      uuid := '88888888-8888-4888-8888-888888888802';
  v_prop_3_id      uuid := '88888888-8888-4888-8888-888888888803';
  v_prop_4_id      uuid := '88888888-8888-4888-8888-888888888804';
  v_prop_5_id      uuid := '88888888-8888-4888-8888-888888888805';
  v_prop_6_id      uuid := '88888888-8888-4888-8888-888888888806';

  v_enq_1_id       uuid := '99999999-9999-4999-8999-999999999901';
  v_lead_1_id      uuid := 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaa01';

  v_admin_pw_hash  text := crypt('Admin@1234', gen_salt('bf', 10));
  v_broker_pw_hash text := crypt('Broker@1234', gen_salt('bf', 10));
  v_temp_pw_hash   text := crypt('TempPass@123', gen_salt('bf', 10));
  v_buyer_pw_hash  text := crypt('Buyer@1234', gen_salt('bf', 10));
BEGIN
  -- 1. Broker Ranks
  INSERT INTO public.broker_ranks (
    id, name, display_order, min_completed_deals, min_sales_volume,
    min_satisfaction_score, min_valid_conversion_pct, commission_bonus_pct,
    monthly_target_deals, monthly_target_volume, renewal_period_days, gift_eligibility_rules
  ) VALUES
    (v_rank_bronze, 'Bronze', 1, 0, 0, 0, 0, 0.00, 1, 5000000, 90, '{"gift": "Welcome Kit", "min_deal_value": 2500000}'::jsonb),
    (v_rank_silver, 'Silver', 2, 3, 25000000, 4.00, 10.00, 0.25, 2, 15000000, 90, '{"gift": "Gold Coin (5g)", "estimated_value": 38000}'::jsonb),
    (v_rank_gold, 'Gold', 3, 8, 75000000, 4.30, 15.00, 0.50, 3, 30000000, 90, '{"gift": "Flagship Smartphone", "estimated_value": 85000}'::jsonb),
    (v_rank_diamond, 'Diamond', 4, 15, 150000000, 4.60, 20.00, 1.00, 5, 60000000, 90, '{"gift": "Motorcycle or Travel Voucher", "estimated_value": 175000}'::jsonb)
  ON CONFLICT (name) DO NOTHING;

  -- 2. Users (Admins, Brokers, Buyers)
  INSERT INTO public.users (id, email, phone, password_hash, role, status, is_phone_verified, is_email_verified, must_change_password, two_factor_enabled)
  VALUES
    (v_super_admin_id, 'admin@propertynetwork.in', '+919000000001', v_admin_pw_hash, 'super_admin', 'active', true, true, false, false),
    (v_prop_mgr_id, 'propmanager@propertynetwork.in', '+919000000002', v_admin_pw_hash, 'property_manager', 'active', true, true, false, false),
    (v_fin_mgr_id, 'finance@propertynetwork.in', '+919000000003', v_admin_pw_hash, 'finance_manager', 'active', true, true, false, false),
    (v_brk_mgr_id, 'brokermanager@propertynetwork.in', '+919000000004', v_admin_pw_hash, 'broker_manager', 'active', true, true, false, false),
    (v_user_broker_a, 'arjun.mehta@propertynetwork.in', '+919100000001', v_broker_pw_hash, 'broker', 'active', true, true, false, false),
    (v_user_broker_b, 'priya.nair@propertynetwork.in', '+919100000002', v_broker_pw_hash, 'broker', 'active', true, true, false, false),
    (v_user_broker_c, 'rahul.sharma@propertynetwork.in', '+919100000003', v_broker_pw_hash, 'broker', 'active', true, true, false, false),
    (v_user_broker_d, 'pending.broker@propertynetwork.in', '+919100000004', v_temp_pw_hash, 'broker', 'pending_approval', false, true, true, false),
    (v_user_buyer_1, 'vikram.patel@example.com', '+919876543210', v_buyer_pw_hash, 'buyer', 'active', true, true, false, false),
    (v_user_buyer_2, 'ananya.reddy@example.com', '+919876543211', v_buyer_pw_hash, 'buyer', 'active', true, true, false, false)
  ON CONFLICT (id) DO NOTHING;

  -- 3. User Profiles
  INSERT INTO public.user_profiles (user_id, full_name, city, state, pin_code)
  VALUES
    (v_super_admin_id, 'Rajeshwari Iyer', 'Bengaluru', 'Karnataka', '560001'),
    (v_prop_mgr_id, 'Karan Malhotra', 'Bengaluru', 'Karnataka', '560038'),
    (v_fin_mgr_id, 'Sneha Kulkarni', 'Mumbai', 'Maharashtra', '400051'),
    (v_brk_mgr_id, 'Deepak Verma', 'Hyderabad', 'Telangana', '500033'),
    (v_user_broker_a, 'Arjun Mehta', 'Bengaluru', 'Karnataka', '560066'),
    (v_user_broker_b, 'Priya Nair', 'Bengaluru', 'Karnataka', '560038'),
    (v_user_broker_c, 'Rahul Sharma', 'Bengaluru', 'Karnataka', '560066'),
    (v_user_broker_d, 'Siddharth Rao', 'Pune', 'Maharashtra', '411045'),
    (v_user_buyer_1, 'Vikram Patel', 'Bengaluru', 'Karnataka', '560066'),
    (v_user_buyer_2, 'Ananya Reddy', 'Hyderabad', 'Telangana', '500033')
  ON CONFLICT (user_id) DO NOTHING;

  -- 4. Admin Users
  INSERT INTO public.admin_users (user_id, department, permission_group, is_super_admin, created_by)
  VALUES
    (v_super_admin_id, 'Executive', 'super_admin', true, v_super_admin_id),
    (v_prop_mgr_id, 'Inventory & Verification', 'property_manager', false, v_super_admin_id),
    (v_fin_mgr_id, 'Finance & Payouts', 'finance_manager', false, v_super_admin_id),
    (v_brk_mgr_id, 'Broker Network', 'broker_manager', false, v_super_admin_id)
  ON CONFLICT (user_id) DO NOTHING;

  -- 5. Buyers
  INSERT INTO public.buyers (id, user_id, preferred_cities, preferred_categories, min_budget, max_budget, kyc_status)
  VALUES
    (v_buyer_1_id, v_user_buyer_1, ARRAY['Bengaluru', 'Pune'], ARRAY['residential_plot', 'flat_apartment'], 7500000, 15000000, 'verified'),
    (v_buyer_2_id, v_user_buyer_2, ARRAY['Hyderabad', 'Bengaluru'], ARRAY['independent_house', 'commercial'], 15000000, 50000000, 'not_submitted')
  ON CONFLICT (user_id) DO NOTHING;

  -- 6. Brokers
  INSERT INTO public.brokers (id, user_id, username, license_number, city, state, rank_id, kyc_status, commission_eligible, approved_by, approved_at)
  VALUES
    (v_broker_a_id, v_user_broker_a, 'broker_a', 'RERA-KA-2024-0011', 'Bengaluru', 'Karnataka', v_rank_gold, 'verified', true, v_super_admin_id, now() - interval '180 days'),
    (v_broker_b_id, v_user_broker_b, 'broker_b', 'RERA-KA-2024-0042', 'Bengaluru', 'Karnataka', v_rank_silver, 'verified', true, v_super_admin_id, now() - interval '120 days'),
    (v_broker_c_id, v_user_broker_c, 'broker_c', 'RERA-KA-2025-0108', 'Bengaluru', 'Karnataka', v_rank_bronze, 'verified', true, v_super_admin_id, now() - interval '45 days'),
    (v_broker_d_id, v_user_broker_d, 'broker_d', 'RERA-MH-2026-0301', 'Pune', 'Maharashtra', v_rank_bronze, 'pending', false, NULL, NULL)
  ON CONFLICT (user_id) DO NOTHING;

  -- 7. 3-Level Broker Referral Hierarchy: Broker A -> Broker B -> Broker C
  INSERT INTO public.broker_referrals (referrer_broker_id, referred_broker_id, status, approved_by, approved_at, notes)
  VALUES
    (v_broker_a_id, v_broker_b_id, 'approved', v_super_admin_id, now() - interval '119 days', 'Approved Level-2 referral link'),
    (v_broker_b_id, v_broker_c_id, 'approved', v_super_admin_id, now() - interval '44 days', 'Approved Level-3 chain under Broker A -> Broker B')
  ON CONFLICT (referred_broker_id) DO NOTHING;

  -- 8. Property Owners (Restricted)
  INSERT INTO public.property_owners (id, full_name, phone, email, address, pan_number, created_by)
  VALUES
    (v_owner_1_id, 'Suresh Kulkarni', '+919988776655', 'suresh.kulkarni@private-owner.in', '14 MG Road, Bengaluru', 'ABCDE1234F', v_super_admin_id),
    (v_owner_2_id, 'Meera Deshmukh', '+919988776644', 'meera.deshmukh@private-owner.in', '88 Jubilee Enclave, Hyderabad', 'FGHIJ5678K', v_super_admin_id)
  ON CONFLICT (id) DO NOTHING;

  -- 9. Properties
  INSERT INTO public.properties (
    id, property_code, title, description, category, status, availability_status,
    state, city, locality, area_name, pin_code, approximate_location, exact_address, exact_plot_number,
    latitude, longitude, plot_size_sqft, built_up_area_sqft, dimensions, facing_direction, road_width_ft,
    construction_status, amenities, nearby_facilities,
    public_display_price, broker_base_price, min_acceptable_price, max_negotiation_limit,
    is_negotiable, is_featured, owner_id, show_owner_to_assigned_broker, verified_by, verified_at, created_by
  ) VALUES
    (
      v_prop_1_id, 'PN-PROP-1001',
      'Sovereign Corner Residential Plot in Whitefield',
      'Prime RERA-approved corner residential plot in a gated enclave near ITPL with 40ft wide asphalt road, underground cabling, and clubhouse access.',
      'residential_plot', 'active', 'available',
      'Karnataka', 'Bengaluru', 'Whitefield', 'ITPL Main Road Zone', '560066',
      'Near Hope Farm Junction, Whitefield East',
      'Site 42-B, Sovereign Enclave Phase 2, Whitefield, Bengaluru',
      'Plot 42-B, Sy. No. 118/3',
      12.9698100, 77.7499700, 2400.00, NULL, '40 x 60 ft', 'North-East', 40.00,
      'ready_to_move',
      '["24x7 Security", "Underground Power", "Rainwater Harvesting", "Clubhouse", "Park"]'::jsonb,
      '["Hope Farm Metro (1.2 km)", "Manipal Hospital (2.5 km)", "ITPL Tech Park (1.8 km)"]'::jsonb,
      10000000.00, 9000000.00, 9200000.00, 800000.00,
      true, true, v_owner_1_id, true, v_super_admin_id, now() - interval '15 days', v_prop_mgr_id
    ),
    (
      v_prop_2_id, 'PN-PROP-1002',
      'Skyview 3BHK Luxury Residence in Indiranagar',
      'Vastu-compliant 3BHK apartment with private deck, Italian marble flooring, two covered EV parking bays, and rooftop infinity pool.',
      'flat_apartment', 'active', 'available',
      'Karnataka', 'Bengaluru', 'Indiranagar', '100 Feet Road Vicinity', '560038',
      'Off 12th Main, Indiranagar',
      'Apt 904, Skyview Terraces, 12th Main, Indiranagar, Bengaluru',
      'Flat 904, Tower B',
      12.9783700, 77.6408400, NULL, 2150.00, '3BHK + Study', 'East', 60.00,
      'ready_to_move',
      '["Infinity Pool", "EV Charging", "Concierge", "Gymnasium", "Power Backup"]'::jsonb,
      '["Indiranagar Metro (650 m)", "CMH Hospital (900 m)", "National Public School (1.5 km)"]'::jsonb,
      14500000.00, 13200000.00, 13600000.00, 900000.00,
      true, true, v_owner_1_id, false, v_super_admin_id, now() - interval '12 days', v_prop_mgr_id
    ),
    (
      v_prop_3_id, 'PN-PROP-1003',
      'Heritage Courtyard Independent Villa in Jubilee Hills',
      'Bespoke 4BHK architectural villa featuring landscaped central courtyard, home theatre, and private elevator.',
      'independent_house', 'active', 'available',
      'Telangana', 'Hyderabad', 'Jubilee Hills', 'Road No. 45 Precinct', '500033',
      'Near Jubilee Hills Checkpost',
      'Villa 18, Road No. 45, Jubilee Hills, Hyderabad',
      'H.No 8-2-293/82/A/18',
      17.4325800, 78.4070700, 4200.00, 4800.00, '60 x 70 ft', 'North', 50.00,
      'ready_to_move',
      '["Private Elevator", "Home Theatre", "Landscaped Lawn", "Solar Roof", "Servant Quarters"]'::jsonb,
      '["Apollo Hospital (1.4 km)", "Jubilee Hills Metro (1.1 km)", "KBR National Park (900 m)"]'::jsonb,
      32000000.00, 29500000.00, 30200000.00, 1800000.00,
      true, false, v_owner_2_id, true, v_super_admin_id, now() - interval '9 days', v_prop_mgr_id
    ),
    (
      v_prop_4_id, 'PN-PROP-1004',
      'Grade-A Commercial Floor in Bandra Kurla Complex',
      'Warm-shell Grade-A commercial office floor with LEED Gold certification, 100% DG backup, and high-speed destination-controlled elevators.',
      'commercial', 'active', 'available',
      'Maharashtra', 'Mumbai', 'Bandra Kurla Complex', 'G Block Business District', '400051',
      'Near Jio World Centre, BKC',
      'Unit 701, Zenith Corporate Tower, G Block, BKC, Mumbai',
      'Unit 701, 7th Floor',
      19.0652800, 72.8682100, NULL, 3400.00, 'Full Wing 3400 sq.ft', 'West', 80.00,
      'under_construction',
      '["LEED Gold", "100% Power Backup", "8 Parking Slots", "Fire Sprinkler System"]'::jsonb,
      '["BKC Metro (500 m)", "Asian Heart Institute (800 m)", "Western Express Hwy (2.2 km)"]'::jsonb,
      55000000.00, 51000000.00, 52000000.00, 3000000.00,
      false, true, v_owner_2_id, false, v_super_admin_id, now() - interval '5 days', v_prop_mgr_id
    ),
    (
      v_prop_5_id, 'PN-PROP-1005',
      'Green Valley Corner Plot in Baner',
      'Pending verification listing in Baner High Street belt — hidden from buyers until verified.',
      'residential_plot', 'pending_verification', 'available',
      'Maharashtra', 'Pune', 'Baner', 'Baner High Street', '411045',
      'Near Balewadi High Street, Baner',
      'Plot 9, Green Valley Society, Baner, Pune',
      'Plot 9, Survey 241',
      18.5590000, 73.7868000, 1800.00, NULL, '30 x 60 ft', 'East', 30.00,
      'ready_to_move',
      '["Gated Entry", "Water Connection"]'::jsonb,
      '["Jupiter Hospital (1.8 km)"]'::jsonb,
      8200000.00, 7500000.00, 7700000.00, 500000.00,
      true, false, v_owner_1_id, false, NULL, NULL, v_prop_mgr_id
    ),
    (
      v_prop_6_id, 'PN-PROP-1006',
      'Lakeside Estate Plot in Hebbal',
      'Sold heritage lakeside estate plot.',
      'residential_plot', 'sold', 'sold',
      'Karnataka', 'Bengaluru', 'Hebbal', 'Hebbal Lakefront', '560024',
      'Near Hebbal Flyover',
      'Plot 12, Lakeside Estate, Hebbal, Bengaluru',
      'Plot 12',
      13.0358000, 77.5970000, 3000.00, NULL, '50 x 60 ft', 'North', 40.00,
      'ready_to_move',
      '["Lake View", "24x7 Security"]'::jsonb,
      '["Manyata Tech Park (3.1 km)"]'::jsonb,
      12500000.00, 11500000.00, 11800000.00, 700000.00,
      false, false, v_owner_1_id, false, v_super_admin_id, now() - interval '60 days', v_prop_mgr_id
    )
  ON CONFLICT (id) DO NOTHING;

  -- 10. Property Images (high-res placeholder architectural URLs)
  INSERT INTO public.property_images (property_id, image_url, caption, is_primary, sort_order)
  SELECT v_prop_1_id, 'https://images.unsplash.com/photo-1500382017468-9049fed747ef?w=1200', 'Gated Residential Plot View', true, 1
  WHERE NOT EXISTS (SELECT 1 FROM public.property_images WHERE property_id = v_prop_1_id);

  INSERT INTO public.property_images (property_id, image_url, caption, is_primary, sort_order)
  SELECT v_prop_2_id, 'https://images.unsplash.com/photo-1600596542815-ffad4c1539a9?w=1200', 'Skyview Residence Exterior', true, 1
  WHERE NOT EXISTS (SELECT 1 FROM public.property_images WHERE property_id = v_prop_2_id);

  INSERT INTO public.property_images (property_id, image_url, caption, is_primary, sort_order)
  SELECT v_prop_3_id, 'https://images.unsplash.com/photo-1613490493576-7fde63acd811?w=1200', 'Heritage Villa Facade', true, 1
  WHERE NOT EXISTS (SELECT 1 FROM public.property_images WHERE property_id = v_prop_3_id);

  INSERT INTO public.property_images (property_id, image_url, caption, is_primary, sort_order)
  SELECT v_prop_4_id, 'https://images.unsplash.com/photo-1486406146926-c627a92ad1ab?w=1200', 'BKC Commercial Tower', true, 1
  WHERE NOT EXISTS (SELECT 1 FROM public.property_images WHERE property_id = v_prop_4_id);

  -- 11. Property Assignments (Assign Broker C to Prop 1 & 2, Broker B to Prop 2 & 3, Broker A to Prop 4)
  INSERT INTO public.property_assignments (property_id, broker_id, assigned_by, can_view_owner_details, can_view_documents, is_active)
  VALUES
    (v_prop_1_id, v_broker_c_id, v_super_admin_id, true, true, true),
    (v_prop_2_id, v_broker_c_id, v_super_admin_id, false, true, true),
    (v_prop_2_id, v_broker_b_id, v_super_admin_id, false, true, true),
    (v_prop_3_id, v_broker_b_id, v_super_admin_id, true, true, true),
    (v_prop_4_id, v_broker_a_id, v_super_admin_id, false, true, true)
  ON CONFLICT (property_id, broker_id) DO NOTHING;

  -- 12. Commission Rules (Section 4.E Slab Structure for Prop 1 + Global Default)
  INSERT INTO public.commission_rules (
    property_id, name, calculation_basis, slabs,
    direct_broker_share_pct, level2_referrer_share_pct, level3_referrer_share_pct, company_reserve_pct,
    tds_tax_pct, gift_eligibility, payment_conditions, created_by
  ) VALUES
    (
      v_prop_1_id,
      'Whitefield Plot Tiered Slab Rule',
      'eligible_commission_base',
      '[{"min_price": 9000000, "max_price": 9500000, "rate_pct": 2.0}, {"min_price": 9500001, "max_price": null, "rate_pct": 3.0}]'::jsonb,
      70.00, 15.00, 5.00, 10.00, 5.00,
      '[{"min_closing_price": 9500000, "gift_name": "Gold Coin (5g)", "estimated_value": 38000}]'::jsonb,
      'Payable within 7 business days after registry completion and full token verification.',
      v_super_admin_id
    )
  ON CONFLICT (property_id) DO NOTHING;

  -- 13. Sample Enquiry & Assigned Lead
  INSERT INTO public.enquiries (id, property_id, buyer_id, enquiry_type, message, status)
  VALUES (v_enq_1_id, v_prop_1_id, v_buyer_1_id, 'schedule_site_visit', 'Interested in corner plot 2400 sqft. Requesting weekend visit.', 'assigned')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.leads (id, enquiry_id, property_id, buyer_id, assigned_broker_id, assigned_by, status, budget_min, budget_max, next_followup_at)
  VALUES (v_lead_1_id, v_enq_1_id, v_prop_1_id, v_buyer_1_id, v_broker_c_id, v_super_admin_id, 'interested', 9000000, 10500000, now() + interval '1 day')
  ON CONFLICT (id) DO NOTHING;

  -- 14. Seed sequence values cleanly past explicit codes if needed
  PERFORM setval('seq_property_code', 1007, false);
END $$;
