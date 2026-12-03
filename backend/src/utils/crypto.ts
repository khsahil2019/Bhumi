import crypto from 'crypto';
import { env } from '../config/env';

export function sha256(value: string): string {
  return crypto.createHash('sha256').update(value).digest('hex');
}

export function generateOtpCode(): string {
  if (env.nodeEnv !== 'production' && env.otpDemoCode) {
    return env.otpDemoCode;
  }
  const num = crypto.randomInt(100000, 999999);
  return String(num);
}

/**
 * Encrypts sensitive payloads (e.g., KYC document buffers or PII) using AES-256-GCM.
 */
export function encryptBuffer(plain: Buffer): Buffer {
  const key = Buffer.from(env.kycEncryptionKey.slice(0, 64), 'hex');
  const iv = crypto.randomBytes(12);
  const cipher = crypto.createCipheriv('aes-256-gcm', key, iv);
  const encrypted = Buffer.concat([cipher.update(plain), cipher.final()]);
  const authTag = cipher.getAuthTag();
  return Buffer.concat([iv, authTag, encrypted]);
}

export function decryptBuffer(payload: Buffer): Buffer {
  const key = Buffer.from(env.kycEncryptionKey.slice(0, 64), 'hex');
  const iv = payload.subarray(0, 12);
  const authTag = payload.subarray(12, 28);
  const ciphertext = payload.subarray(28);
  const decipher = crypto.createDecipheriv('aes-256-gcm', key, iv);
  decipher.setAuthTag(authTag);
  return Buffer.concat([decipher.update(ciphertext), decipher.final()]);
}

export function maskDocumentNumber(raw?: string | null): string | null {
  if (!raw) return null;
  const trimmed = raw.trim();
  if (trimmed.length <= 4) return '****';
  return `${'*'.repeat(trimmed.length - 4)}${trimmed.slice(-4)}`;
}
