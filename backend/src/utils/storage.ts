import fs from 'fs';
import path from 'path';
import { createClient, SupabaseClient } from '@supabase/supabase-js';
import { env } from '../config/env';
import { decryptBuffer, encryptBuffer } from './crypto';
import crypto from 'crypto';

let supabaseAdmin: SupabaseClient | null = null;
if (env.supabaseUrl && env.supabaseServiceRoleKey && !env.supabaseUrl.includes('your-project-ref')) {
  supabaseAdmin = createClient(env.supabaseUrl, env.supabaseServiceRoleKey);
}

export interface StoredFileResult {
  storagePath: string;
  publicUrl: string;
  encrypted: boolean;
}

export async function storeFile(params: {
  bucket: 'property-images' | 'property-documents' | 'kyc-documents' | 'deal-documents';
  fileName: string;
  mimeType: string;
  buffer: Buffer;
  encrypt?: boolean;
}): Promise<StoredFileResult> {
  const safeName = `${Date.now()}-${crypto.randomUUID()}-${params.fileName.replace(/[^a-zA-Z0-9._-]/g, '_')}`;
  const storagePath = `${params.bucket}/${safeName}`;
  const payload = params.encrypt ? encryptBuffer(params.buffer) : params.buffer;

  if (env.storageMode === 'supabase' && supabaseAdmin) {
    const { error } = await supabaseAdmin.storage
      .from(params.bucket)
      .upload(safeName, payload, { contentType: params.mimeType, upsert: false });
    if (error) throw new Error(`Supabase Storage upload failed: ${error.message}`);

    if (params.bucket === 'property-images') {
      const { data } = supabaseAdmin.storage.from(params.bucket).getPublicUrl(safeName);
      return { storagePath: safeName, publicUrl: data.publicUrl, encrypted: Boolean(params.encrypt) };
    }
    return { storagePath: safeName, publicUrl: `supabase://${params.bucket}/${safeName}`, encrypted: Boolean(params.encrypt) };
  }

  // Local secure disk storage
  const targetDir = path.join(env.localUploadDir, params.bucket);
  fs.mkdirSync(targetDir, { recursive: true });
  fs.writeFileSync(path.join(targetDir, safeName), payload);

  const publicUrl =
    params.bucket === 'property-images'
      ? `/uploads/property-images/${safeName}`
      : `/api/v1/files/${params.bucket}/${safeName}`;

  return { storagePath, publicUrl, encrypted: Boolean(params.encrypt) };
}

export async function readStoredFile(params: {
  bucket: string;
  fileName: string;
  encrypted?: boolean;
}): Promise<Buffer> {
  if (env.storageMode === 'supabase' && supabaseAdmin) {
    const { data, error } = await supabaseAdmin.storage.from(params.bucket).download(params.fileName);
    if (error || !data) throw new Error('File not found in storage');
    const buf = Buffer.from(await data.arrayBuffer());
    return params.encrypted ? decryptBuffer(buf) : buf;
  }

  const filePath = path.join(env.localUploadDir, params.bucket, path.basename(params.fileName));
  if (!fs.existsSync(filePath)) {
    throw new Error('File not found');
  }
  const buf = fs.readFileSync(filePath);
  return params.encrypted ? decryptBuffer(buf) : buf;
}
