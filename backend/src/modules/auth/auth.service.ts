import bcrypt from 'bcryptjs';
import jwt, { SignOptions } from 'jsonwebtoken';
import crypto from 'crypto';
import { env } from '../../config/env';
import { query, withTransaction } from '../../db/pool';
import { ADMIN_ROLES, UserRole } from '../../middleware/auth';
import { writeAuditLog } from '../../middleware/audit';
import {
  BadRequestError,
  ConflictError,
  ForbiddenError,
  NotFoundError,
  UnauthorizedError,
} from '../../utils/errors';
import { generateOtpCode, sha256 } from '../../utils/crypto';
import { notifyAllAdmins } from '../notifications/notifications.service';

function signAccessToken(userId: string, role: UserRole, type: 'access' | '2fa_pending' = 'access') {
  return jwt.sign({ sub: userId, role, type }, env.jwtAccessSecret, {
    expiresIn: type === '2fa_pending' ? '5m' : (env.jwtAccessExpiresIn as SignOptions['expiresIn']),
  });
}

function signRefreshToken(userId: string, sessionId: string) {
  return jwt.sign({ sub: userId, sid: sessionId, type: 'refresh' }, env.jwtRefreshSecret, {
    expiresIn: env.jwtRefreshExpiresIn as SignOptions['expiresIn'],
  });
}

export async function issueOtp(params: {
  target: string;
  channel: 'sms' | 'email' | '2fa';
  purpose: 'register' | 'login' | 'reset_password' | 'admin_2fa' | 'broker_activation';
}) {
  const code = generateOtpCode();
  const expiresAt = new Date(Date.now() + 10 * 60 * 1000);
  await query(
    `INSERT INTO public.otp_verifications (target, channel, purpose, otp_hash, expires_at)
     VALUES ($1, $2, $3, $4, $5)`,
    [params.target, params.channel, params.purpose, sha256(code), expiresAt]
  );

  return {
    target: params.target,
    purpose: params.purpose,
    expiresAt,
    // Exposed only when OTP_DEMO_CODE is explicitly active for MVP/demo testing
    ...(env.otpDemoCode ? { devOtp: code } : {}),
  };
}

export async function verifyOtp(params: {
  target: string;
  purpose: 'register' | 'login' | 'reset_password' | 'admin_2fa' | 'broker_activation';
  otpCode: string;
}) {
  const res = await query(
    `SELECT * FROM public.otp_verifications
      WHERE target = $1 AND purpose = $2 AND verified_at IS NULL
      ORDER BY created_at DESC LIMIT 1`,
    [params.target, params.purpose]
  );
  if (res.rowCount === 0) {
    throw new BadRequestError('No pending OTP found for this target');
  }
  const row = res.rows[0];
  if (new Date(row.expires_at) < new Date()) {
    throw new BadRequestError('OTP has expired. Please request a new code.');
  }
  if (row.attempts >= 5) {
    throw new BadRequestError('Maximum OTP verification attempts exceeded');
  }
  if (sha256(params.otpCode) !== row.otp_hash) {
    await query(`UPDATE public.otp_verifications SET attempts = attempts + 1 WHERE id = $1`, [row.id]);
    throw new BadRequestError('Invalid OTP code');
  }
  await query(`UPDATE public.otp_verifications SET verified_at = now() WHERE id = $1`, [row.id]);
  return true;
}

export async function registerBuyer(input: {
  fullName: string;
  phone: string;
  email?: string;
  password: string;
  city?: string;
  state?: string;
  otpCode?: string;
}) {
  const existing = await query(
    `SELECT id FROM public.users WHERE phone = $1 OR ($2::text IS NOT NULL AND email = $2)`,
    [input.phone, input.email || null]
  );
  if (existing.rowCount && existing.rowCount > 0) {
    throw new ConflictError('A user with this phone number or email already exists');
  }

  if (input.otpCode) {
    await verifyOtp({ target: input.phone, purpose: 'register', otpCode: input.otpCode });
  }

  const passwordHash = await bcrypt.hash(input.password, 10);

  return withTransaction(async (client) => {
    const userRes = await client.query(
      `INSERT INTO public.users (email, phone, password_hash, role, status, is_phone_verified)
       VALUES ($1, $2, $3, 'buyer', 'active', $4)
       RETURNING id, email, phone, role, status, is_phone_verified, created_at`,
      [input.email || null, input.phone, passwordHash, Boolean(input.otpCode)]
    );
    const user = userRes.rows[0];

    await client.query(
      `INSERT INTO public.user_profiles (user_id, full_name, city, state)
       VALUES ($1, $2, $3, $4)`,
      [user.id, input.fullName, input.city || null, input.state || null]
    );

    const buyerRes = await client.query(
      `INSERT INTO public.buyers (user_id) VALUES ($1) RETURNING id, buyer_code`,
      [user.id]
    );

    await client.query(
      `INSERT INTO public.consents (user_id, purpose, policy_version)
       VALUES ($1, 'buyer_registration_and_communication', '2025.1')`,
      [user.id]
    );

    await notifyAllAdmins(
      {
        title: 'New Buyer Registered',
        body: `${input.fullName} (${input.phone}) joined Property Network.`,
        eventType: 'new_buyer_registration',
        metadata: { userId: user.id, buyerId: buyerRes.rows[0].id },
      },
      client
    );

    await writeAuditLog(
      {
        actorUserId: user.id,
        actorRole: 'buyer',
        action: 'BUYER_REGISTERED',
        entityType: 'users',
        entityId: user.id,
        newValues: { phone: input.phone, email: input.email || null },
      },
      client
    );

    const tokens = await createSessionTokens(user.id, 'buyer', undefined, undefined, client);
    return {
      user: {
        ...user,
        fullName: input.fullName,
        buyerId: buyerRes.rows[0].id,
        buyerCode: buyerRes.rows[0].buyer_code,
      },
      ...tokens,
    };
  });
}

async function createSessionTokens(
  userId: string,
  role: UserRole,
  deviceInfo?: string,
  ipAddress?: string,
  client?: any
) {
  const runner = client ? client.query.bind(client) : query;
  const sessionId = crypto.randomUUID();
  const refreshToken = signRefreshToken(userId, sessionId);
  const accessToken = signAccessToken(userId, role, 'access');
  const expiresAt = new Date(Date.now() + 7 * 24 * 60 * 60 * 1000);

  await runner(
    `INSERT INTO public.user_sessions (id, user_id, refresh_token_hash, device_info, ip_address, expires_at)
     VALUES ($1, $2, $3, $4, $5, $6)`,
    [sessionId, userId, sha256(refreshToken), deviceInfo || 'API Client', ipAddress || null, expiresAt]
  );

  return { accessToken, refreshToken, sessionId };
}

export async function loginWithCredentials(input: {
  identifier: string; // email, phone, or broker username
  password: string;
  portal?: 'buyer' | 'broker' | 'admin';
  deviceInfo?: string;
  ipAddress?: string;
}) {
  const res = await query(
    `SELECT u.id, u.email, u.phone, u.password_hash, u.role, u.status,
            u.must_change_password, u.two_factor_enabled, u.is_phone_verified,
            up.full_name,
            b.id AS buyer_id, b.buyer_code,
            br.id AS broker_id, br.broker_code, br.username AS broker_username,
            au.permission_group AS admin_group
       FROM public.users u
       LEFT JOIN public.user_profiles up ON up.user_id = u.id
       LEFT JOIN public.buyers b ON b.user_id = u.id
       LEFT JOIN public.brokers br ON br.user_id = u.id
       LEFT JOIN public.admin_users au ON au.user_id = u.id
      WHERE LOWER(u.email) = LOWER($1)
         OR u.phone = $1
         OR LOWER(br.username) = LOWER($1)
      LIMIT 1`,
    [input.identifier.trim()]
  );

  if (res.rowCount === 0) {
    throw new UnauthorizedError('Invalid login credentials');
  }
  const user = res.rows[0];

  const match = await bcrypt.compare(input.password, user.password_hash);
  if (!match) {
    throw new UnauthorizedError('Invalid login credentials');
  }

  // Enforce portal isolation
  if (input.portal === 'buyer' && user.role !== 'buyer') {
    throw new ForbiddenError('Please use the Buyer account to sign in to the Buyer App');
  }
  if (input.portal === 'broker' && user.role !== 'broker') {
    throw new ForbiddenError('Broker credentials required for the Broker App');
  }
  if (input.portal === 'admin' && !ADMIN_ROLES.includes(user.role)) {
    throw new ForbiddenError('Administrative role required for the Admin Dashboard');
  }

  if (user.status !== 'active') {
    throw new ForbiddenError(`Account status is "${user.status}". Contact administrator.`);
  }

  if (user.two_factor_enabled && ADMIN_ROLES.includes(user.role)) {
    const otpTarget = user.email || user.phone;
    const otpInfo = await issueOtp({ target: otpTarget, channel: '2fa', purpose: 'admin_2fa' });
    const tempToken = signAccessToken(user.id, user.role, '2fa_pending');
    return {
      requiresTwoFactor: true,
      tempToken,
      otpTarget,
      ...(otpInfo.devOtp ? { devOtp: otpInfo.devOtp } : {}),
    };
  }

  await query(`UPDATE public.users SET last_login_at = now() WHERE id = $1`, [user.id]);
  const tokens = await createSessionTokens(
    user.id,
    user.role,
    input.deviceInfo,
    input.ipAddress
  );

  await writeAuditLog({
    actorUserId: user.id,
    actorRole: user.role,
    action: 'USER_LOGIN',
    entityType: 'users',
    entityId: user.id,
    ipAddress: input.ipAddress,
  });

  return {
    requiresTwoFactor: false,
    user: {
      id: user.id,
      email: user.email,
      phone: user.phone,
      role: user.role,
      status: user.status,
      fullName: user.full_name,
      mustChangePassword: user.must_change_password,
      isPhoneVerified: user.is_phone_verified,
      buyerId: user.buyer_id,
      buyerCode: user.buyer_code,
      brokerId: user.broker_id,
      brokerCode: user.broker_code,
      brokerUsername: user.broker_username,
      adminGroup: user.admin_group,
    },
    ...tokens,
  };
}

export async function verifyAdminTwoFactor(input: {
  tempToken: string;
  otpCode: string;
  deviceInfo?: string;
  ipAddress?: string;
}) {
  let decoded: { sub: string; role: UserRole; type: string };
  try {
    decoded = jwt.verify(input.tempToken, env.jwtAccessSecret) as any;
  } catch {
    throw new UnauthorizedError('Two-factor session expired. Please sign in again.');
  }
  if (decoded.type !== '2fa_pending') {
    throw new BadRequestError('Invalid 2FA token type');
  }

  const res = await query(
    `SELECT u.id, u.email, u.phone, u.role, u.status, up.full_name, au.permission_group AS admin_group
       FROM public.users u
       LEFT JOIN public.user_profiles up ON up.user_id = u.id
       LEFT JOIN public.admin_users au ON au.user_id = u.id
      WHERE u.id = $1`,
    [decoded.sub]
  );
  if (res.rowCount === 0) throw new NotFoundError('Admin user not found');
  const user = res.rows[0];

  await verifyOtp({
    target: user.email || user.phone,
    purpose: 'admin_2fa',
    otpCode: input.otpCode,
  });

  await query(`UPDATE public.users SET last_login_at = now() WHERE id = $1`, [user.id]);
  const tokens = await createSessionTokens(
    user.id,
    user.role,
    input.deviceInfo,
    input.ipAddress
  );

  await writeAuditLog({
    actorUserId: user.id,
    actorRole: user.role,
    action: 'ADMIN_2FA_VERIFIED',
    entityType: 'users',
    entityId: user.id,
    ipAddress: input.ipAddress,
  });

  return {
    user: {
      id: user.id,
      email: user.email,
      phone: user.phone,
      role: user.role,
      fullName: user.full_name,
      adminGroup: user.admin_group,
    },
    ...tokens,
  };
}

export async function changePassword(input: {
  userId: string;
  currentPassword: string;
  newPassword: string;
}) {
  const res = await query(`SELECT password_hash, role FROM public.users WHERE id = $1`, [input.userId]);
  if (res.rowCount === 0) throw new NotFoundError('User not found');

  const ok = await bcrypt.compare(input.currentPassword, res.rows[0].password_hash);
  if (!ok) throw new BadRequestError('Current password is incorrect');

  const newHash = await bcrypt.hash(input.newPassword, 10);
  await query(
    `UPDATE public.users
        SET password_hash = $1, must_change_password = false
      WHERE id = $2`,
    [newHash, input.userId]
  );

  await writeAuditLog({
    actorUserId: input.userId,
    actorRole: res.rows[0].role,
    action: 'PASSWORD_CHANGED',
    entityType: 'users',
    entityId: input.userId,
  });
}

export async function resetPasswordWithOtp(input: {
  target: string;
  otpCode: string;
  newPassword: string;
}) {
  await verifyOtp({ target: input.target, purpose: 'reset_password', otpCode: input.otpCode });
  const newHash = await bcrypt.hash(input.newPassword, 10);
  const res = await query(
    `UPDATE public.users
        SET password_hash = $1, must_change_password = false
      WHERE phone = $2 OR LOWER(email) = LOWER($2)
      RETURNING id, role`,
    [newHash, input.target]
  );
  if (res.rowCount === 0) {
    throw new NotFoundError('No user matched this phone or email');
  }
  await writeAuditLog({
    actorUserId: res.rows[0].id,
    actorRole: res.rows[0].role,
    action: 'PASSWORD_RESET_OTP',
    entityType: 'users',
    entityId: res.rows[0].id,
  });
}

export async function refreshSession(refreshToken: string) {
  let decoded: { sub: string; sid: string; type: string };
  try {
    decoded = jwt.verify(refreshToken, env.jwtRefreshSecret) as any;
  } catch {
    throw new UnauthorizedError('Invalid or expired refresh token');
  }

  const sessRes = await query(
    `SELECT s.*, u.role, u.status
       FROM public.user_sessions s
       JOIN public.users u ON u.id = s.user_id
      WHERE s.id = $1 AND s.user_id = $2`,
    [decoded.sid, decoded.sub]
  );
  if (sessRes.rowCount === 0) throw new UnauthorizedError('Session not found');
  const sess = sessRes.rows[0];

  if (sess.revoked_at || new Date(sess.expires_at) < new Date()) {
    throw new UnauthorizedError('Session expired or revoked');
  }
  if (sess.refresh_token_hash !== sha256(refreshToken)) {
    throw new UnauthorizedError('Refresh token mismatch');
  }
  if (sess.status !== 'active') {
    throw new ForbiddenError('Account is no longer active');
  }

  const accessToken = signAccessToken(sess.user_id, sess.role, 'access');
  return { accessToken };
}
