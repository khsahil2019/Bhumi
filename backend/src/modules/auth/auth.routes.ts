import { Router } from 'express';
import { z } from 'zod';
import { query } from '../../db/pool';
import { authenticate, requireAnyAdmin } from '../../middleware/auth';
import { validateBody } from '../../middleware/validate';
import * as authService from './auth.service';
import { sha256 } from '../../utils/crypto';

const router = Router();

const otpRequestSchema = z.object({
  target: z.string().min(5),
  channel: z.enum(['sms', 'email', '2fa']).default('sms'),
  purpose: z.enum(['register', 'login', 'reset_password', 'admin_2fa', 'broker_activation']),
});

const otpVerifySchema = z.object({
  target: z.string().min(5),
  purpose: z.enum(['register', 'login', 'reset_password', 'admin_2fa', 'broker_activation']),
  otpCode: z.string().length(6),
});

const buyerRegisterSchema = z.object({
  fullName: z.string().min(2).max(120),
  phone: z.string().min(8).max(20),
  email: z.string().email().optional(),
  password: z.string().min(8),
  city: z.string().optional(),
  state: z.string().optional(),
  otpCode: z.string().length(6).optional(),
});

const loginSchema = z.object({
  identifier: z.string().min(3),
  password: z.string().min(1),
  portal: z.enum(['buyer', 'broker', 'admin']).optional(),
});

const changePasswordSchema = z.object({
  currentPassword: z.string().min(1),
  newPassword: z.string().min(8),
});

const resetPasswordSchema = z.object({
  target: z.string().min(5),
  otpCode: z.string().length(6),
  newPassword: z.string().min(8),
});

const profileUpdateSchema = z.object({
  fullName: z.string().min(2).max(120).optional(),
  addressLine: z.string().max(300).optional(),
  city: z.string().max(100).optional(),
  state: z.string().max(100).optional(),
  pinCode: z.string().max(15).optional(),
  preferredLanguage: z.string().max(10).optional(),
  notificationPreferences: z.record(z.boolean()).optional(),
});

router.post('/otp/send', validateBody(otpRequestSchema), async (req, res, next) => {
  try {
    const result = await authService.issueOtp(req.body);
    res.json({ success: true, data: result });
  } catch (err) {
    next(err);
  }
});

router.post('/otp/verify', validateBody(otpVerifySchema), async (req, res, next) => {
  try {
    await authService.verifyOtp(req.body);
    await query(
      `UPDATE public.users SET is_phone_verified = true WHERE phone = $1`,
      [req.body.target]
    );
    res.json({ success: true, message: 'OTP verified successfully' });
  } catch (err) {
    next(err);
  }
});

router.post('/register/buyer', validateBody(buyerRegisterSchema), async (req, res, next) => {
  try {
    const data = await authService.registerBuyer(req.body);
    res.status(201).json({ success: true, data });
  } catch (err) {
    next(err);
  }
});

router.post('/login', validateBody(loginSchema), async (req, res, next) => {
  try {
    const result = await authService.loginWithCredentials({
      ...req.body,
      deviceInfo: req.headers['user-agent'],
      ipAddress: req.ip,
    });
    res.json({ success: true, data: result });
  } catch (err) {
    next(err);
  }
});

router.post(
  '/admin/verify-2fa',
  validateBody(z.object({ tempToken: z.string().min(10), otpCode: z.string().length(6) })),
  async (req, res, next) => {
    try {
      const result = await authService.verifyAdminTwoFactor({
        ...req.body,
        deviceInfo: req.headers['user-agent'],
        ipAddress: req.ip,
      });
      res.json({ success: true, data: result });
    } catch (err) {
      next(err);
    }
  }
);

router.post(
  '/refresh',
  validateBody(z.object({ refreshToken: z.string().min(10) })),
  async (req, res, next) => {
    try {
      const data = await authService.refreshSession(req.body.refreshToken);
      res.json({ success: true, data });
    } catch (err) {
      next(err);
    }
  }
);

router.post('/logout', authenticate, async (req, res, next) => {
  try {
    const { refreshToken } = req.body || {};
    if (refreshToken) {
      await query(
        `UPDATE public.user_sessions
            SET revoked_at = now()
          WHERE user_id = $1 AND refresh_token_hash = $2`,
        [req.actor!.userId, sha256(refreshToken)]
      );
    } else {
      await query(
        `UPDATE public.user_sessions SET revoked_at = now() WHERE user_id = $1 AND revoked_at IS NULL`,
        [req.actor!.userId]
      );
    }
    res.json({ success: true, message: 'Logged out successfully' });
  } catch (err) {
    next(err);
  }
});

router.post('/change-password', authenticate, validateBody(changePasswordSchema), async (req, res, next) => {
  try {
    await authService.changePassword({ userId: req.actor!.userId, ...req.body });
    res.json({ success: true, message: 'Password updated successfully' });
  } catch (err) {
    next(err);
  }
});

router.post('/forgot-password', validateBody(z.object({ target: z.string().min(5) })), async (req, res, next) => {
  try {
    const channel = req.body.target.includes('@') ? 'email' : 'sms';
    const data = await authService.issueOtp({
      target: req.body.target,
      channel,
      purpose: 'reset_password',
    });
    res.json({ success: true, data });
  } catch (err) {
    next(err);
  }
});

router.post('/reset-password', validateBody(resetPasswordSchema), async (req, res, next) => {
  try {
    await authService.resetPasswordWithOtp(req.body);
    res.json({ success: true, message: 'Password has been reset successfully' });
  } catch (err) {
    next(err);
  }
});

router.get('/me', authenticate, async (req, res, next) => {
  try {
    const resUser = await query(
      `SELECT u.id, u.email, u.phone, u.role, u.status, u.is_phone_verified, u.is_email_verified,
              u.must_change_password, u.two_factor_enabled, u.last_login_at, u.created_at,
              up.full_name, up.avatar_url, up.address_line, up.city, up.state, up.pin_code,
              up.preferred_language, up.notification_preferences,
              b.id AS buyer_id, b.buyer_code, b.kyc_status AS buyer_kyc_status,
              br.id AS broker_id, br.broker_code, br.username AS broker_username,
              br.license_number, br.kyc_status AS broker_kyc_status,
              rk.name AS rank_name,
              au.admin_code, au.permission_group
         FROM public.users u
         LEFT JOIN public.user_profiles up ON up.user_id = u.id
         LEFT JOIN public.buyers b ON b.user_id = u.id
         LEFT JOIN public.brokers br ON br.user_id = u.id
         LEFT JOIN public.broker_ranks rk ON rk.id = br.rank_id
         LEFT JOIN public.admin_users au ON au.user_id = u.id
        WHERE u.id = $1`,
      [req.actor!.userId]
    );
    res.json({ success: true, data: resUser.rows[0] });
  } catch (err) {
    next(err);
  }
});

router.patch('/profile', authenticate, validateBody(profileUpdateSchema), async (req, res, next) => {
  try {
    const b = req.body;
    const result = await query(
      `UPDATE public.user_profiles
          SET full_name = COALESCE($2, full_name),
              address_line = COALESCE($3, address_line),
              city = COALESCE($4, city),
              state = COALESCE($5, state),
              pin_code = COALESCE($6, pin_code),
              preferred_language = COALESCE($7, preferred_language),
              notification_preferences = COALESCE($8::jsonb, notification_preferences)
        WHERE user_id = $1
        RETURNING *`,
      [
        req.actor!.userId,
        b.fullName || null,
        b.addressLine || null,
        b.city || null,
        b.state || null,
        b.pinCode || null,
        b.preferredLanguage || null,
        b.notificationPreferences ? JSON.stringify(b.notificationPreferences) : null,
      ]
    );
    res.json({ success: true, data: result.rows[0] });
  } catch (err) {
    next(err);
  }
});

router.post(
  '/admin/toggle-2fa',
  authenticate,
  requireAnyAdmin,
  validateBody(z.object({ enabled: z.boolean() })),
  async (req, res, next) => {
    try {
      await query(`UPDATE public.users SET two_factor_enabled = $1 WHERE id = $2`, [
        req.body.enabled,
        req.actor!.userId,
      ]);
      res.json({ success: true, data: { twoFactorEnabled: req.body.enabled } });
    } catch (err) {
      next(err);
    }
  }
);

router.get('/sessions', authenticate, async (req, res, next) => {
  try {
    const result = await query(
      `SELECT id, device_info, ip_address, expires_at, revoked_at, created_at
         FROM public.user_sessions
        WHERE user_id = $1
        ORDER BY created_at DESC LIMIT 20`,
      [req.actor!.userId]
    );
    res.json({ success: true, data: result.rows });
  } catch (err) {
    next(err);
  }
});

router.delete('/sessions/:id', authenticate, async (req, res, next) => {
  try {
    await query(
      `UPDATE public.user_sessions SET revoked_at = now() WHERE id = $1 AND user_id = $2`,
      [req.params.id, req.actor!.userId]
    );
    res.json({ success: true, message: 'Session revoked' });
  } catch (err) {
    next(err);
  }
});

router.get('/consents', authenticate, async (req, res, next) => {
  try {
    const result = await query(
      `SELECT id, purpose, policy_version, consented_at, withdrawn_at
         FROM public.consents
        WHERE user_id = $1
        ORDER BY consented_at DESC`,
      [req.actor!.userId]
    );
    res.json({ success: true, data: result.rows });
  } catch (err) {
    next(err);
  }
});

router.post(
  '/consents/withdraw',
  authenticate,
  validateBody(z.object({ id: z.string().uuid() })),
  async (req, res, next) => {
    try {
      const upd = await query(
        `UPDATE public.consents SET withdrawn_at = now()
          WHERE id = $1 AND user_id = $2 AND withdrawn_at IS NULL
          RETURNING *`,
        [req.body.id, req.actor!.userId]
      );
      res.json({ success: true, data: upd.rows[0] || null });
    } catch (err) {
      next(err);
    }
  }
);

export default router;
