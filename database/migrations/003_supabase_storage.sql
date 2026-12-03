-- ============================================================================
-- PROPERTY NETWORK - Supabase Storage Buckets & Policies (Migration 003)
-- Apply this file on Supabase PostgreSQL projects (where `storage` schema exists)
-- ============================================================================

INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES
  ('property-images', 'property-images', true, 10485760, ARRAY['image/jpeg', 'image/png', 'image/webp']),
  ('property-documents', 'property-documents', false, 20971520, ARRAY['application/pdf', 'image/jpeg', 'image/png']),
  ('kyc-documents', 'kyc-documents', false, 10485760, ARRAY['application/pdf', 'image/jpeg', 'image/png']),
  ('deal-documents', 'deal-documents', false, 20971520, ARRAY['application/pdf', 'image/jpeg', 'image/png'])
ON CONFLICT (id) DO NOTHING;

-- Property Images: public read, admin write/update/delete
CREATE POLICY "property_images_public_read"
  ON storage.objects FOR SELECT
  USING (bucket_id = 'property-images');

CREATE POLICY "property_images_admin_insert"
  ON storage.objects FOR INSERT
  TO authenticated
  WITH CHECK (bucket_id = 'property-images' AND (SELECT private.is_admin()));

CREATE POLICY "property_images_admin_update"
  ON storage.objects FOR UPDATE
  TO authenticated
  USING (bucket_id = 'property-images' AND (SELECT private.is_admin()));

CREATE POLICY "property_images_admin_delete"
  ON storage.objects FOR DELETE
  TO authenticated
  USING (bucket_id = 'property-images' AND (SELECT private.is_admin()));

-- KYC Documents: strict owner or authorized compliance admin only (upsert requires SELECT + INSERT + UPDATE)
CREATE POLICY "kyc_docs_owner_or_admin_select"
  ON storage.objects FOR SELECT
  TO authenticated
  USING (
    bucket_id = 'kyc-documents'
    AND (
      (storage.foldername(name))[1] = (SELECT auth.uid()::text)
      OR (SELECT private.current_user_role()) IN ('super_admin', 'broker_manager', 'finance_manager')
    )
  );

CREATE POLICY "kyc_docs_owner_insert"
  ON storage.objects FOR INSERT
  TO authenticated
  WITH CHECK (
    bucket_id = 'kyc-documents'
    AND (storage.foldername(name))[1] = (SELECT auth.uid()::text)
  );

CREATE POLICY "kyc_docs_owner_update"
  ON storage.objects FOR UPDATE
  TO authenticated
  USING (
    bucket_id = 'kyc-documents'
    AND (storage.foldername(name))[1] = (SELECT auth.uid()::text)
  );

-- Property & Deal Documents: admin-managed, signed URLs issued by backend to authorized brokers/buyers
CREATE POLICY "property_deal_docs_admin_all"
  ON storage.objects FOR ALL
  TO authenticated
  USING (bucket_id IN ('property-documents', 'deal-documents') AND (SELECT private.is_admin()))
  WITH CHECK (bucket_id IN ('property-documents', 'deal-documents') AND (SELECT private.is_admin()));
