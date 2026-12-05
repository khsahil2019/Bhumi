import bcrypt from 'bcryptjs';
import { Router } from 'express';
import { z } from 'zod';
import { query, withTransaction } from '../../db/pool';
import { authenticate, requireAnyAdmin, requireRoles } from '../../middleware/auth';
import { validateBody } from '../../middleware/validate';
import { writeAuditLog } from '../../middleware/audit';
import { BadRequestError, ConflictError } from '../../utils/errors';

const router = Router();
router.use(authenticate, requireAnyAdmin);

router.get('/dashboard', async (_req, res, next) => {
  try {
    const [props, buyers, brokers, leads, deals, comm, monthlyRev] = await Promise.all([
      query(`
        SELECT
          COUNT(*)::int AS total_properties,
          COUNT(*) FILTER (WHERE status IN ('approved','active'))::int AS active_properties,
          COUNT(*) FILTER (WHERE status = 'sold')::int AS sold_properties,
          COUNT(*) FILTER (WHERE status = 'pending_verification')::int AS pending_verification
        FROM public.properties
      `),
      query(`SELECT COUNT(*)::int AS total_buyers FROM public.buyers`),
      query(`
        SELECT
          COUNT(*)::int AS total_brokers,
          COUNT(*) FILTER (WHERE u.status = 'active')::int AS active_brokers,
          COUNT(*) FILTER (WHERE u.status = 'pending_approval')::int AS pending_brokers
        FROM public.brokers br JOIN public.users u ON u.id = br.user_id
      `),
      query(`
        SELECT
          COUNT(*)::int AS total_leads,
          COUNT(*) FILTER (WHERE status NOT IN ('deal_closed','lost'))::int AS pending_leads
        FROM public.leads
      `),
      query(`
        SELECT
          COUNT(*) FILTER (WHERE stage IN ('registry_completion','commission_approval','commission_payout'))::int AS completed_deals,
          COALESCE(SUM(agreed_sale_price) FILTER (WHERE stage IN ('registry_completion','commission_approval','commission_payout')), 0)::numeric(14,2) AS total_sales_volume
        FROM public.transactions
      `),
      query(`
        SELECT
          COALESCE(SUM(commission_pool), 0)::numeric(14,2) AS total_commissions,
          COALESCE(SUM(direct_broker_net_payable) FILTER (WHERE status IN ('calculated','pending_approval','approved')), 0)::numeric(14,2) AS pending_payouts,
          COALESCE(SUM(referral_rewards_total), 0)::numeric(14,2) AS referral_rewards,
          COALESCE(SUM(company_revenue), 0)::numeric(14,2) AS company_revenue
        FROM public.commission_ledger
      `),
      query(`
        SELECT TO_CHAR(date_trunc('month', created_at), 'YYYY-MM') AS month,
               COALESCE(SUM(company_revenue), 0)::numeric(14,2) AS monthly_revenue,
               COALESCE(SUM(commission_pool), 0)::numeric(14,2) AS commission_pool
          FROM public.commission_ledger
         GROUP BY 1 ORDER BY 1 DESC LIMIT 6
      `),
    ]);

    res.json({
      success: true,
      data: {
        ...props.rows[0],
        ...buyers.rows[0],
        ...brokers.rows[0],
        ...leads.rows[0],
        ...deals.rows[0],
        ...comm.rows[0],
        monthlyRevenueSeries: monthlyRev.rows,
      },
    });
  } catch (err) {
    next(err);
  }
});

router.get('/audit-logs', async (req, res, next) => {
  try {
    const limit = Math.min(200, Number(req.query.limit || 50));
    const result = await query(
      `SELECT al.*, up.full_name AS actor_name, u.email AS actor_email
         FROM public.audit_logs al
         LEFT JOIN public.users u ON u.id = al.actor_user_id
         LEFT JOIN public.user_profiles up ON up.user_id = al.actor_user_id
        ORDER BY al.created_at DESC
        LIMIT $1`,
      [limit]
    );
    res.json({ success: true, data: result.rows });
  } catch (err) {
    next(err);
  }
});

router.get('/users', requireRoles('super_admin'), async (_req, res, next) => {
  try {
    const result = await query(
      `SELECT au.*, u.email, u.phone, u.role, u.status, u.two_factor_enabled, up.full_name
         FROM public.admin_users au
         JOIN public.users u ON u.id = au.user_id
         JOIN public.user_profiles up ON up.user_id = au.user_id
        ORDER BY au.created_at DESC`
    );
    res.json({ success: true, data: result.rows });
  } catch (err) {
    next(err);
  }
});

router.post(
  '/users',
  requireRoles('super_admin'),
  validateBody(
    z.object({
      fullName: z.string().min(2),
      email: z.string().email(),
      phone: z.string().min(8),
      password: z.string().min(8),
      permissionGroup: z.enum(['super_admin', 'property_manager', 'finance_manager', 'broker_manager']),
      department: z.string().default('Operations'),
    })
  ),
  async (req, res, next) => {
    try {
      const b = req.body;
      const dup = await query(`SELECT id FROM public.users WHERE LOWER(email) = LOWER($1) OR phone = $2`, [
        b.email,
        b.phone,
      ]);
      if (dup.rowCount && dup.rowCount > 0) throw new ConflictError('Email or phone already in use');

      const hash = await bcrypt.hash(b.password, 10);
      const created = await withTransaction(async (client) => {
        const uRes = await client.query(
          `INSERT INTO public.users (email, phone, password_hash, role, status, is_email_verified, is_phone_verified)
           VALUES ($1,$2,$3,$4,'active',true,true) RETURNING id, email, phone, role`,
          [b.email, b.phone, hash, b.permissionGroup]
        );
        const u = uRes.rows[0];
        await client.query(`INSERT INTO public.user_profiles (user_id, full_name) VALUES ($1,$2)`, [
          u.id,
          b.fullName,
        ]);
        const admRes = await client.query(
          `INSERT INTO public.admin_users (user_id, department, permission_group, is_super_admin, created_by)
           VALUES ($1,$2,$3,$4,$5) RETURNING *`,
          [u.id, b.department, b.permissionGroup, b.permissionGroup === 'super_admin', req.actor!.userId]
        );
        await writeAuditLog(
          {
            actorUserId: req.actor!.userId,
            actorRole: req.actor!.role,
            action: 'ADMIN_USER_CREATED',
            entityType: 'admin_users',
            entityId: admRes.rows[0].id,
            newValues: { email: b.email, permissionGroup: b.permissionGroup },
          },
          client
        );
        return { ...admRes.rows[0], email: u.email, fullName: b.fullName };
      });
      res.status(201).json({ success: true, data: created });
    } catch (err) {
      next(err);
    }
  }
);

router.get('/settings', async (_req, res, next) => {
  try {
    const resSet = await query(`SELECT * FROM public.platform_settings WHERE id = 1`);
    res.json({ success: true, data: resSet.rows[0] || null });
  } catch (err) {
    next(err);
  }
});

router.patch(
  '/settings',
  requireRoles('super_admin', 'finance_manager'),
  validateBody(
    z.object({
      defaultDirectBrokerPct: z.number().min(0).max(100),
      defaultAdminSharePct: z.number().min(0).max(100),
      defaultLevel1ReferralPct: z.number().min(0).max(100),
      defaultLevel2ReferralPct: z.number().min(0).max(100),
      defaultTdsPct: z.number().min(0).max(100).default(5),
      expenseTreatment: z.enum(['deduct_before_distribution', 'company_account']),
      payoutTiming: z.enum(['after_admin_approval', 'after_registration_and_payment', 'after_full_owner_settlement']),
      reason: z.string().min(3).default('Commercial settings update'),
    })
  ),
  async (req, res, next) => {
    try {
      const b = req.body;
      const sum =
        b.defaultDirectBrokerPct +
        b.defaultAdminSharePct +
        b.defaultLevel1ReferralPct +
        b.defaultLevel2ReferralPct;
      if (sum > 100.001) {
        throw new BadRequestError('Total proposed distribution percentages cannot exceed 100%');
      }
      const prev = await query(`SELECT * FROM public.platform_settings WHERE id = 1`);
      const upd = await query(
        `UPDATE public.platform_settings
            SET default_direct_broker_pct = $1,
                default_admin_share_pct = $2,
                default_level1_referral_pct = $3,
                default_level2_referral_pct = $4,
                default_tds_pct = $5,
                expense_treatment = $6,
                payout_timing = $7,
                updated_by = $8
          WHERE id = 1 RETURNING *`,
        [
          b.defaultDirectBrokerPct,
          b.defaultAdminSharePct,
          b.defaultLevel1ReferralPct,
          b.defaultLevel2ReferralPct,
          b.defaultTdsPct,
          b.expenseTreatment,
          b.payoutTiming,
          req.actor!.userId,
        ]
      );
      await writeAuditLog({
        actorUserId: req.actor!.userId,
        actorRole: req.actor!.role,
        action: 'PLATFORM_COMMERCIAL_SETTINGS_UPDATED',
        entityType: 'platform_settings',
        entityId: undefined,
        previousValues: prev.rows[0] || null,
        newValues: upd.rows[0],
        reason: b.reason,
      });
      res.json({ success: true, data: upd.rows[0] });
    } catch (err) {
      next(err);
    }
  }
);

export default router;
