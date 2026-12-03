import bcrypt from 'bcryptjs';
import { Router } from 'express';
import { z } from 'zod';
import { query, withTransaction } from '../../db/pool';
import { authenticate, requireRoles } from '../../middleware/auth';
import { validateBody } from '../../middleware/validate';
import { writeAuditLog } from '../../middleware/audit';
import { BadRequestError, ConflictError, NotFoundError } from '../../utils/errors';
import { dispatchNotification } from '../notifications/notifications.service';

const router = Router();
router.use(authenticate);

// ============================================================================
// BROKER DASHBOARD & SELF VIEWS
// ============================================================================

router.get('/dashboard', requireRoles('broker'), async (req, res, next) => {
  try {
    const brokerId = req.actor!.brokerId!;
    const [
      propCount,
      leadStats,
      visitCount,
      followupsDue,
      dealCount,
      commStats,
      refStats,
      monthlyPerf,
      brokerInfo,
    ] = await Promise.all([
      query(`SELECT COUNT(*)::int AS count FROM public.property_assignments WHERE broker_id = $1 AND is_active = true`, [brokerId]),
      query(
        `SELECT
           COUNT(*) FILTER (WHERE status = 'new')::int AS new_leads,
           COUNT(*) FILTER (WHERE status IN ('new','contacted','interested','follow_up_required'))::int AS pending_enquiries,
           COUNT(*) FILTER (WHERE status = 'negotiation')::int AS negotiations,
           COUNT(*)::int AS total_leads
           FROM public.leads WHERE assigned_broker_id = $1`,
        [brokerId]
      ),
      query(`SELECT COUNT(*)::int AS count FROM public.site_visits WHERE broker_id = $1 AND status IN ('scheduled','confirmed')`, [brokerId]),
      query(`SELECT COUNT(*)::int AS count FROM public.lead_followups WHERE broker_id = $1 AND reminder_at IS NOT NULL AND is_reminder_sent = false`, [brokerId]),
      query(`SELECT COUNT(*)::int AS count FROM public.transactions WHERE broker_id = $1 AND stage IN ('registry_completion','commission_approval','commission_payout')`, [brokerId]),
      query(
        `SELECT
           COALESCE(SUM(direct_broker_net_payable) FILTER (WHERE status IN ('approved','paid')), 0)::numeric(14,2) AS total_commission_earned,
           COALESCE(SUM(direct_broker_net_payable) FILTER (WHERE status IN ('calculated','pending_approval','approved')), 0)::numeric(14,2) AS pending_commission,
           COALESCE(SUM(direct_broker_net_payable) FILTER (WHERE status = 'paid'), 0)::numeric(14,2) AS paid_commission
           FROM public.commission_ledger WHERE broker_id = $1`,
        [brokerId]
      ),
      query(
        `SELECT COALESCE(SUM(net_amount) FILTER (WHERE status IN ('approved','paid')), 0)::numeric(14,2) AS referral_earnings
           FROM public.referral_rewards WHERE beneficiary_broker_id = $1`,
        [brokerId]
      ),
      query(
        `SELECT TO_CHAR(date_trunc('month', created_at), 'YYYY-MM') AS month,
                COUNT(*)::int AS deals,
                COALESCE(SUM(agreed_sale_price), 0)::numeric(14,2) AS sales_volume
           FROM public.transactions
          WHERE broker_id = $1 AND stage <> 'cancelled'
          GROUP BY 1 ORDER BY 1 DESC LIMIT 6`,
        [brokerId]
      ),
      query(
        `SELECT br.broker_code, br.username, br.kyc_status, br.compliance_score, br.customer_satisfaction,
                rk.name AS rank_name, rk.commission_bonus_pct, rk.monthly_target_deals, rk.monthly_target_volume
           FROM public.brokers br
           LEFT JOIN public.broker_ranks rk ON rk.id = br.rank_id
          WHERE br.id = $1`,
        [brokerId]
      ),
    ]);

    res.json({
      success: true,
      data: {
        profile: brokerInfo.rows[0],
        kpis: {
          totalAssignedProperties: propCount.rows[0].count,
          newLeads: leadStats.rows[0].new_leads,
          pendingEnquiries: leadStats.rows[0].pending_enquiries,
          followUps: followupsDue.rows[0].count,
          siteVisits: visitCount.rows[0].count,
          negotiations: leadStats.rows[0].negotiations,
          successfulDeals: dealCount.rows[0].count,
          totalCommissionEarned: commStats.rows[0].total_commission_earned,
          pendingCommission: commStats.rows[0].pending_commission,
          paidCommission: commStats.rows[0].paid_commission,
          referralEarnings: refStats.rows[0].referral_earnings,
        },
        monthlyPerformance: monthlyPerf.rows,
      },
    });
  } catch (err) {
    next(err);
  }
});

// Broker views their own 3-level referral network (downline + upline)
router.get('/referrals/my', requireRoles('broker'), async (req, res, next) => {
  try {
    const brokerId = req.actor!.brokerId!;
    const [upline, downline] = await Promise.all([
      query(
        `WITH RECURSIVE up_chain AS (
           SELECT r.referrer_broker_id, r.referred_broker_id, r.status, 1 AS hop
             FROM public.broker_referrals r
            WHERE r.referred_broker_id = $1
           UNION ALL
           SELECT r.referrer_broker_id, r.referred_broker_id, r.status, u.hop + 1
             FROM public.broker_referrals r
             JOIN up_chain u ON r.referred_broker_id = u.referrer_broker_id
            WHERE u.hop < 3
         )
         SELECT uc.hop, uc.status, br.id AS broker_id, br.broker_code, up.full_name
           FROM up_chain uc
           JOIN public.brokers br ON br.id = uc.referrer_broker_id
           JOIN public.user_profiles up ON up.user_id = br.user_id`,
        [brokerId]
      ),
      query(
        `WITH RECURSIVE down_chain AS (
           SELECT r.referrer_broker_id, r.referred_broker_id, r.status, 2 AS earning_level
             FROM public.broker_referrals r
            WHERE r.referrer_broker_id = $1
           UNION ALL
           SELECT r.referrer_broker_id, r.referred_broker_id, r.status, dc.earning_level + 1
             FROM public.broker_referrals r
             JOIN down_chain dc ON r.referrer_broker_id = dc.referred_broker_id
            WHERE dc.earning_level < 3
         )
         SELECT dc.earning_level, dc.status, br.id AS broker_id, br.broker_code, up.full_name,
                rk.name AS rank_name
           FROM down_chain dc
           JOIN public.brokers br ON br.id = dc.referred_broker_id
           JOIN public.user_profiles up ON up.user_id = br.user_id
           LEFT JOIN public.broker_ranks rk ON rk.id = br.rank_id
          ORDER BY dc.earning_level, br.broker_code`,
        [brokerId]
      ),
    ]);
    res.json({ success: true, data: { upline: upline.rows, downline: downline.rows } });
  } catch (err) {
    next(err);
  }
});

// ============================================================================
// ADMIN BROKER & REFERRAL MANAGEMENT
// ============================================================================

router.get(
  '/admin',
  requireRoles('super_admin', 'broker_manager', 'finance_manager', 'property_manager'),
  async (_req, res, next) => {
    try {
      const result = await query(
        `SELECT br.*, u.email, u.phone, u.status AS user_status, u.must_change_password,
                up.full_name, rk.name AS rank_name,
                ref_br.broker_code AS referrer_code, ref_up.full_name AS referrer_name,
                (SELECT COUNT(*)::int FROM public.property_assignments pa WHERE pa.broker_id = br.id AND pa.is_active = true) AS assigned_properties_count,
                (SELECT COUNT(*)::int FROM public.transactions t WHERE t.broker_id = br.id AND t.stage IN ('registry_completion','commission_approval','commission_payout')) AS closed_deals_count,
                (SELECT COALESCE(SUM(direct_broker_net_payable), 0)::numeric(14,2) FROM public.commission_ledger cl WHERE cl.broker_id = br.id) AS total_commission
           FROM public.brokers br
           JOIN public.users u ON u.id = br.user_id
           JOIN public.user_profiles up ON up.user_id = br.user_id
           LEFT JOIN public.broker_ranks rk ON rk.id = br.rank_id
           LEFT JOIN public.broker_referrals r ON r.referred_broker_id = br.id AND r.status = 'approved'
           LEFT JOIN public.brokers ref_br ON ref_br.id = r.referrer_broker_id
           LEFT JOIN public.user_profiles ref_up ON ref_up.user_id = ref_br.user_id
          ORDER BY br.created_at DESC`
      );
      res.json({ success: true, data: result.rows });
    } catch (err) {
      next(err);
    }
  }
);

router.post(
  '/admin',
  requireRoles('super_admin', 'broker_manager'),
  validateBody(
    z.object({
      fullName: z.string().min(2),
      username: z.string().min(3).max(40),
      email: z.string().email(),
      phone: z.string().min(8),
      temporaryPassword: z.string().min(8),
      licenseNumber: z.string().optional(),
      city: z.string().optional(),
      state: z.string().optional(),
      status: z.enum(['active', 'pending_approval']).default('active'),
      referrerBrokerId: z.string().uuid().optional(),
      approveReferralImmediately: z.boolean().default(false),
    })
  ),
  async (req, res, next) => {
    try {
      const b = req.body;
      const dup = await query(
        `SELECT id FROM public.users WHERE LOWER(email) = LOWER($1) OR phone = $2`,
        [b.email, b.phone]
      );
      if (dup.rowCount && dup.rowCount > 0) {
        throw new ConflictError('User with this email or phone already exists');
      }

      const pwHash = await bcrypt.hash(b.temporaryPassword, 10);

      const created = await withTransaction(async (client) => {
        const bronzeRes = await client.query(`SELECT id FROM public.broker_ranks WHERE name = 'Bronze' LIMIT 1`);
        const bronzeId = bronzeRes.rows[0]?.id || null;

        const userRes = await client.query(
          `INSERT INTO public.users (email, phone, password_hash, role, status, is_email_verified, must_change_password)
           VALUES ($1, $2, $3, 'broker', $4, true, true)
           RETURNING id, email, phone, role, status, must_change_password`,
          [b.email, b.phone, pwHash, b.status]
        );
        const user = userRes.rows[0];

        await client.query(
          `INSERT INTO public.user_profiles (user_id, full_name, city, state) VALUES ($1,$2,$3,$4)`,
          [user.id, b.fullName, b.city || null, b.state || null]
        );

        const brkRes = await client.query(
          `INSERT INTO public.brokers (
             user_id, username, license_number, city, state, rank_id, approved_by, approved_at
           ) VALUES ($1,$2,$3,$4,$5,$6,$7,$8)
           RETURNING *`,
          [
            user.id,
            b.username,
            b.licenseNumber || null,
            b.city || null,
            b.state || null,
            bronzeId,
            b.status === 'active' ? req.actor!.userId : null,
            b.status === 'active' ? new Date() : null,
          ]
        );
        const broker = brkRes.rows[0];

        if (b.referrerBrokerId) {
          const refStatus = b.approveReferralImmediately ? 'approved' : 'pending';
          await client.query(
            `INSERT INTO public.broker_referrals (
               referrer_broker_id, referred_broker_id, status, approved_by, approved_at
             ) VALUES ($1,$2,$3,$4,$5)`,
            [
              b.referrerBrokerId,
              broker.id,
              refStatus,
              b.approveReferralImmediately ? req.actor!.userId : null,
              b.approveReferralImmediately ? new Date() : null,
            ]
          );
        }

        await writeAuditLog(
          {
            actorUserId: req.actor!.userId,
            actorRole: req.actor!.role,
            action: 'BROKER_CREATED',
            entityType: 'brokers',
            entityId: broker.id,
            newValues: { username: b.username, status: b.status, referrerBrokerId: b.referrerBrokerId || null },
          },
          client
        );

        return { ...broker, email: user.email, phone: user.phone, status: user.status, fullName: b.fullName };
      });

      res.status(201).json({ success: true, data: created });
    } catch (err) {
      next(err);
    }
  }
);

router.patch(
  '/admin/:id/status',
  requireRoles('super_admin', 'broker_manager'),
  validateBody(
    z.object({
      status: z.enum(['active', 'inactive', 'suspended', 'pending_approval']),
      commissionEligible: z.boolean().optional(),
      reason: z.string().optional(),
    })
  ),
  async (req, res, next) => {
    try {
      const updated = await withTransaction(async (client) => {
        const brRes = await client.query(`SELECT * FROM public.brokers WHERE id = $1`, [req.params.id]);
        if (brRes.rowCount === 0) throw new NotFoundError('Broker not found');
        const br = brRes.rows[0];

        await client.query(`UPDATE public.users SET status = $2 WHERE id = $1`, [br.user_id, req.body.status]);
        const resB = await client.query(
          `UPDATE public.brokers
              SET commission_eligible = COALESCE($2, commission_eligible),
                  approved_by = CASE WHEN $3 = 'active' AND approved_by IS NULL THEN $4 ELSE approved_by END,
                  approved_at = CASE WHEN $3 = 'active' AND approved_at IS NULL THEN now() ELSE approved_at END
            WHERE id = $1
            RETURNING *`,
          [br.id, req.body.commissionEligible ?? null, req.body.status, req.actor!.userId]
        );

        await dispatchNotification(
          {
            userId: br.user_id,
            recipientRole: 'broker',
            title: 'Broker Account Status Updated',
            body: `Your broker account status is now "${req.body.status}".`,
            eventType: 'broker_status_changed',
          },
          client
        );

        await writeAuditLog(
          {
            actorUserId: req.actor!.userId,
            actorRole: req.actor!.role,
            action: 'BROKER_STATUS_UPDATED',
            entityType: 'brokers',
            entityId: br.id,
            newValues: req.body,
            reason: req.body.reason || null,
          },
          client
        );

        return resB.rows[0];
      });
      res.json({ success: true, data: updated });
    } catch (err) {
      next(err);
    }
  }
);

// Admin Referral Management (List tree, create, approve/revoke)
router.get(
  '/referrals/admin',
  requireRoles('super_admin', 'broker_manager', 'finance_manager'),
  async (_req, res, next) => {
    try {
      const result = await query(
        `SELECT r.*,
                ref_b.broker_code AS referrer_code, ref_up.full_name AS referrer_name,
                sub_b.broker_code AS referred_code, sub_up.full_name AS referred_name
           FROM public.broker_referrals r
           JOIN public.brokers ref_b ON ref_b.id = r.referrer_broker_id
           JOIN public.user_profiles ref_up ON ref_up.user_id = ref_b.user_id
           JOIN public.brokers sub_b ON sub_b.id = r.referred_broker_id
           JOIN public.user_profiles sub_up ON sub_up.user_id = sub_b.user_id
          ORDER BY r.created_at DESC`
      );
      res.json({ success: true, data: result.rows });
    } catch (err) {
      next(err);
    }
  }
);

router.post(
  '/referrals/admin',
  requireRoles('super_admin', 'broker_manager'),
  validateBody(
    z.object({
      referrerBrokerId: z.string().uuid(),
      referredBrokerId: z.string().uuid(),
      status: z.enum(['pending', 'approved']).default('approved'),
      notes: z.string().optional(),
    })
  ),
  async (req, res, next) => {
    try {
      const b = req.body;
      if (b.referrerBrokerId === b.referredBrokerId) {
        throw new BadRequestError('A broker cannot refer themselves');
      }
      const result = await query(
        `INSERT INTO public.broker_referrals (
           referrer_broker_id, referred_broker_id, status, approved_by, approved_at, notes
         ) VALUES ($1,$2,$3,$4,$5,$6)
         RETURNING *`,
        [
          b.referrerBrokerId,
          b.referredBrokerId,
          b.status,
          b.status === 'approved' ? req.actor!.userId : null,
          b.status === 'approved' ? new Date() : null,
          b.notes || null,
        ]
      );
      await writeAuditLog({
        actorUserId: req.actor!.userId,
        actorRole: req.actor!.role,
        action: 'REFERRAL_LINK_CREATED',
        entityType: 'broker_referrals',
        entityId: result.rows[0].id,
        newValues: b,
      });
      res.status(201).json({ success: true, data: result.rows[0] });
    } catch (err) {
      next(err);
    }
  }
);

router.patch(
  '/referrals/admin/:id',
  requireRoles('super_admin', 'broker_manager'),
  validateBody(
    z.object({
      status: z.enum(['approved', 'rejected', 'revoked']),
      notes: z.string().optional(),
    })
  ),
  async (req, res, next) => {
    try {
      const result = await query(
        `UPDATE public.broker_referrals
            SET status = $2,
                notes = COALESCE($3, notes),
                approved_by = CASE WHEN $2 = 'approved' THEN $4 ELSE approved_by END,
                approved_at = CASE WHEN $2 = 'approved' THEN now() ELSE approved_at END
          WHERE id = $1
          RETURNING *`,
        [req.params.id, req.body.status, req.body.notes || null, req.actor!.userId]
      );
      if (result.rowCount === 0) throw new NotFoundError('Referral relationship not found');
      res.json({ success: true, data: result.rows[0] });
    } catch (err) {
      next(err);
    }
  }
);

// ============================================================================
// BROKER RANKS & GIFT REWARDS
// ============================================================================

router.get('/ranks', async (_req, res, next) => {
  try {
    const result = await query(`SELECT * FROM public.broker_ranks ORDER BY display_order ASC`);
    res.json({ success: true, data: result.rows });
  } catch (err) {
    next(err);
  }
});

router.put(
  '/ranks/admin/:id',
  requireRoles('super_admin', 'broker_manager', 'finance_manager'),
  validateBody(
    z.object({
      minCompletedDeals: z.number().int().nonnegative(),
      minSalesVolume: z.number().nonnegative(),
      minSatisfactionScore: z.number().min(0).max(5),
      minValidConversionPct: z.number().min(0).max(100),
      commissionBonusPct: z.number().min(0).max(20),
      monthlyTargetDeals: z.number().int().nonnegative(),
      monthlyTargetVolume: z.number().nonnegative(),
      renewalPeriodDays: z.number().int().positive(),
      giftEligibilityRules: z.record(z.any()),
    })
  ),
  async (req, res, next) => {
    try {
      const b = req.body;
      const result = await query(
        `UPDATE public.broker_ranks
            SET min_completed_deals = $2,
                min_sales_volume = $3,
                min_satisfaction_score = $4,
                min_valid_conversion_pct = $5,
                commission_bonus_pct = $6,
                monthly_target_deals = $7,
                monthly_target_volume = $8,
                renewal_period_days = $9,
                gift_eligibility_rules = $10::jsonb
          WHERE id = $1
          RETURNING *`,
        [
          req.params.id,
          b.minCompletedDeals,
          b.minSalesVolume,
          b.minSatisfactionScore,
          b.minValidConversionPct,
          b.commissionBonusPct,
          b.monthlyTargetDeals,
          b.monthlyTargetVolume,
          b.renewalPeriodDays,
          JSON.stringify(b.giftEligibilityRules),
        ]
      );
      if (result.rowCount === 0) throw new NotFoundError('Rank not found');
      res.json({ success: true, data: result.rows[0] });
    } catch (err) {
      next(err);
    }
  }
);

router.post(
  '/ranks/evaluate/:brokerId',
  requireRoles('super_admin', 'broker_manager'),
  async (req, res, next) => {
    try {
      const metricsRes = await query(
        `SELECT br.id, br.user_id, br.rank_id, br.customer_satisfaction,
                COUNT(t.id) FILTER (WHERE t.stage IN ('registry_completion','commission_approval','commission_payout'))::int AS completed_deals,
                COALESCE(SUM(t.agreed_sale_price) FILTER (WHERE t.stage IN ('registry_completion','commission_approval','commission_payout')), 0)::numeric(14,2) AS sales_volume
           FROM public.brokers br
           LEFT JOIN public.transactions t ON t.broker_id = br.id
          WHERE br.id = $1
          GROUP BY br.id`,
        [req.params.brokerId]
      );
      if (metricsRes.rowCount === 0) throw new NotFoundError('Broker not found');
      const m = metricsRes.rows[0];

      const rankRes = await query(
        `SELECT * FROM public.broker_ranks
          WHERE is_active = true
            AND min_completed_deals <= $1
            AND min_sales_volume <= $2
            AND min_satisfaction_score <= $3
          ORDER BY display_order DESC LIMIT 1`,
        [m.completed_deals, m.sales_volume, m.customer_satisfaction]
      );
      const targetRank = rankRes.rows[0];
      if (targetRank && targetRank.id !== m.rank_id) {
        await query(`UPDATE public.brokers SET rank_id = $2 WHERE id = $1`, [m.id, targetRank.id]);
        await dispatchNotification({
          userId: m.user_id,
          recipientRole: 'broker',
          title: `Rank Upgraded to ${targetRank.name}!`,
          body: `Congratulations! You qualified for ${targetRank.name} rank (${targetRank.commission_bonus_pct}% bonus).`,
          eventType: 'rank_upgrade',
        });
      }

      res.json({
        success: true,
        data: { metrics: m, currentRank: targetRank || null },
      });
    } catch (err) {
      next(err);
    }
  }
);

router.get('/gifts', async (req, res, next) => {
  try {
    const where = req.actor!.role === 'broker' ? `WHERE gr.broker_id = $1` : '';
    const params = req.actor!.role === 'broker' ? [req.actor!.brokerId] : [];
    const result = await query(
      `SELECT gr.*, br.broker_code, up.full_name AS broker_name, t.transaction_code
         FROM public.gift_rewards gr
         JOIN public.brokers br ON br.id = gr.broker_id
         JOIN public.user_profiles up ON up.user_id = br.user_id
         LEFT JOIN public.transactions t ON t.id = gr.transaction_id
         ${where}
        ORDER BY gr.created_at DESC`,
      params
    );
    res.json({ success: true, data: result.rows });
  } catch (err) {
    next(err);
  }
});

router.patch(
  '/gifts/admin/:id',
  requireRoles('super_admin', 'finance_manager', 'broker_manager'),
  validateBody(
    z.object({
      status: z.enum(['pending_approval', 'approved', 'dispatched', 'delivered', 'rejected']),
      budgetApproved: z.boolean().optional(),
      taxCompliant: z.boolean().optional(),
    })
  ),
  async (req, res, next) => {
    try {
      const b = req.body;
      const result = await query(
        `UPDATE public.gift_rewards
            SET status = $2,
                budget_approved = COALESCE($3, budget_approved),
                tax_compliant = COALESCE($4, tax_compliant),
                approved_by = CASE WHEN $2 = 'approved' THEN $5 ELSE approved_by END,
                approved_at = CASE WHEN $2 = 'approved' THEN now() ELSE approved_at END,
                delivered_at = CASE WHEN $2 = 'delivered' THEN now() ELSE delivered_at END
          WHERE id = $1
          RETURNING *`,
        [req.params.id, b.status, b.budgetApproved ?? null, b.taxCompliant ?? null, req.actor!.userId]
      );
      if (result.rowCount === 0) throw new NotFoundError('Gift reward not found');
      res.json({ success: true, data: result.rows[0] });
    } catch (err) {
      next(err);
    }
  }
);

export default router;
