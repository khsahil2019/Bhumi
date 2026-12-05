import { Router } from 'express';
import { z } from 'zod';
import { query, withTransaction } from '../../db/pool';
import { authenticate, requireRoles } from '../../middleware/auth';
import { validateBody } from '../../middleware/validate';
import { writeAuditLog } from '../../middleware/audit';
import { BadRequestError, NotFoundError } from '../../utils/errors';
import { dispatchNotification } from '../notifications/notifications.service';
import { computeCommissionBreakdown, CommissionRuleSnapshot } from './commission.engine';

const router = Router();
router.use(authenticate);

// Preview calculator for brokers/admins (read-only simulation)
router.post(
  '/simulate',
  requireRoles('broker', 'super_admin', 'finance_manager', 'property_manager'),
  validateBody(
    z.object({
      propertyId: z.string().uuid(),
      closingPrice: z.number().positive(),
      approvedExpenses: z.number().nonnegative().default(0),
    })
  ),
  async (req, res, next) => {
    try {
      const propRes = await query(
        `SELECT p.id, p.property_code, p.title, p.public_display_price, p.broker_base_price,
                p.min_acceptable_price, p.owner_brokerage_amount, p.brokerage_treatment, cr.*
           FROM public.properties p
           LEFT JOIN public.commission_rules cr ON cr.property_id = p.id
          WHERE p.id = $1`,
        [req.body.propertyId]
      );
      if (propRes.rowCount === 0) throw new NotFoundError('Property not found');
      const row = propRes.rows[0];

      const rule: CommissionRuleSnapshot = row.slabs
        ? {
            name: row.name,
            calculation_basis: row.calculation_basis,
            slabs: row.slabs,
            direct_broker_share_pct: Number(row.direct_broker_share_pct),
            level2_referrer_share_pct: Number(row.level2_referrer_share_pct),
            level3_referrer_share_pct: Number(row.level3_referrer_share_pct),
            company_reserve_pct: Number(row.company_reserve_pct),
            tds_tax_pct: Number(row.tds_tax_pct),
            gift_eligibility: row.gift_eligibility || [],
          }
        : {
            name: 'Default Standard Rule',
            calculation_basis: 'eligible_commission_base',
            slabs: [{ min_price: 0, max_price: null, rate_pct: 100 }],
            direct_broker_share_pct: 70,
            level2_referrer_share_pct: 15,
            level3_referrer_share_pct: 5,
            company_reserve_pct: 10,
            tds_tax_pct: 5,
          };

      const breakdown = computeCommissionBreakdown({
        closingPrice: req.body.closingPrice,
        brokerBasePrice: Number(row.broker_base_price),
        customerDisplayPrice: Number(row.public_display_price),
        approvedExpenses: Number(req.body.approvedExpenses || 0),
        ownerBrokerageAmount: Number(row.owner_brokerage_amount || 0),
        brokerageTreatment: row.brokerage_treatment || 'separate_from_margin',
        rule,
        rankBonusPct: 0,
        hasLevel1Referrer: true,
        hasLevel2Referrer: true,
      });

      res.json({ success: true, data: breakdown });
    } catch (err) {
      next(err);
    }
  }
);

// Broker views their own commission ledger + referral earnings
router.get('/broker', requireRoles('broker'), async (req, res, next) => {
  try {
    const [direct, referrals, summary] = await Promise.all([
      query(
        `SELECT cl.*, t.transaction_code, p.property_code, p.title AS property_title
           FROM public.commission_ledger cl
           JOIN public.transactions t ON t.id = cl.transaction_id
           JOIN public.properties p ON p.id = cl.property_id
          WHERE cl.broker_id = $1
          ORDER BY cl.created_at DESC`,
        [req.actor!.brokerId]
      ),
      query(
        `SELECT rr.*, t.transaction_code, p.title AS property_title,
                src_up.full_name AS source_broker_name, src.broker_code AS source_broker_code
           FROM public.referral_rewards rr
           JOIN public.transactions t ON t.id = rr.transaction_id
           JOIN public.properties p ON p.id = t.property_id
           JOIN public.brokers src ON src.id = rr.source_broker_id
           JOIN public.user_profiles src_up ON src_up.user_id = src.user_id
          WHERE rr.beneficiary_broker_id = $1
          ORDER BY rr.created_at DESC`,
        [req.actor!.brokerId]
      ),
      query(
        `SELECT
           COALESCE(SUM(direct_broker_net_payable) FILTER (WHERE status IN ('approved','paid')), 0)::numeric(14,2) AS total_earned,
           COALESCE(SUM(direct_broker_net_payable) FILTER (WHERE status IN ('calculated','pending_approval','approved')), 0)::numeric(14,2) AS pending_commission,
           COALESCE(SUM(direct_broker_net_payable) FILTER (WHERE status = 'paid'), 0)::numeric(14,2) AS paid_commission
           FROM public.commission_ledger WHERE broker_id = $1`,
        [req.actor!.brokerId]
      ),
    ]);

    const refTotal = await query(
      `SELECT
         COALESCE(SUM(net_amount) FILTER (WHERE status IN ('approved','paid')), 0)::numeric(14,2) AS referral_earned,
         COALESCE(SUM(net_amount) FILTER (WHERE status = 'pending_approval'), 0)::numeric(14,2) AS referral_pending
         FROM public.referral_rewards WHERE beneficiary_broker_id = $1`,
      [req.actor!.brokerId]
    );

    res.json({
      success: true,
      data: {
        summary: { ...summary.rows[0], ...refTotal.rows[0] },
        directCommissions: direct.rows,
        referralEarnings: referrals.rows,
      },
    });
  } catch (err) {
    next(err);
  }
});

// Admin views all commission ledgers & referral rewards
router.get(
  '/admin',
  requireRoles('super_admin', 'finance_manager', 'broker_manager'),
  async (req, res, next) => {
    try {
      const status = req.query.status as string | undefined;
      const params: any[] = [];
      const where = status ? `WHERE cl.status = $1` : '';
      if (status) params.push(status);

      const ledgers = await query(
        `SELECT cl.*, t.transaction_code, p.property_code, p.title AS property_title,
                br.broker_code, up.full_name AS broker_name,
                COALESCE(
                  (SELECT json_agg(json_build_object(
                    'id', rr.id, 'beneficiary_broker_id', rr.beneficiary_broker_id,
                    'beneficiary_name', r_up.full_name, 'referral_level', rr.referral_level,
                    'share_pct', rr.share_pct, 'gross_amount', rr.gross_amount,

                    'tax_deduction', rr.tax_deduction, 'net_amount', rr.net_amount,
                    'status', rr.status, 'hold_reason', rr.hold_reason
                  ))
                     FROM public.referral_rewards rr
                     JOIN public.brokers r_br ON r_br.id = rr.beneficiary_broker_id
                     JOIN public.user_profiles r_up ON r_up.user_id = r_br.user_id
                    WHERE rr.commission_ledger_id = cl.id),
                  '[]'::json
                ) AS referral_rewards
           FROM public.commission_ledger cl
           JOIN public.transactions t ON t.id = cl.transaction_id
           JOIN public.properties p ON p.id = cl.property_id
           JOIN public.brokers br ON br.id = cl.broker_id
           JOIN public.user_profiles up ON up.user_id = br.user_id
          ${where}
          ORDER BY cl.created_at DESC`,
        params
      );
      res.json({ success: true, data: ledgers.rows });
    } catch (err) {
      next(err);
    }
  }
);

router.post(
  '/admin/:id/approve',
  requireRoles('super_admin', 'finance_manager'),
  async (req, res, next) => {
    try {
      const updated = await withTransaction(async (client) => {
        const resL = await client.query(
          `UPDATE public.commission_ledger
              SET status = 'approved', approved_by = $2, approved_at = now()
            WHERE id = $1 AND status IN ('calculated', 'pending_approval')
            RETURNING *`,
          [req.params.id, req.actor!.userId]
        );
        if (resL.rowCount === 0) {
          throw new BadRequestError('Commission ledger not found or already approved/paid');
        }
        const ledger = resL.rows[0];

        await client.query(
          `UPDATE public.referral_rewards
              SET status = 'approved', approved_by = $2, approved_at = now()
            WHERE commission_ledger_id = $1 AND status = 'pending_approval'`,
          [ledger.id, req.actor!.userId]
        );

        await client.query(
          `UPDATE public.transactions SET stage = 'commission_approval' WHERE id = $1`,
          [ledger.transaction_id]
        );

        const brkUser = await client.query(`SELECT user_id FROM public.brokers WHERE id = $1`, [ledger.broker_id]);
        if (brkUser.rowCount && brkUser.rowCount > 0) {
          await dispatchNotification(
            {
              userId: brkUser.rows[0].user_id,
              recipientRole: 'broker',
              title: 'Commission Approved',
              body: `Your commission of ₹${Number(ledger.direct_broker_net_payable).toLocaleString('en-IN')} has been approved for payout.`,
              eventType: 'commission_approval',
              metadata: { ledgerId: ledger.id },
            },
            client
          );
        }

        await writeAuditLog(
          {
            actorUserId: req.actor!.userId,
            actorRole: req.actor!.role,
            action: 'COMMISSION_APPROVED',
            entityType: 'commission_ledger',
            entityId: ledger.id,
          },
          client
        );

        return ledger;
      });
      res.json({ success: true, data: updated });
    } catch (err) {
      next(err);
    }
  }
);

router.post(
  '/admin/:id/payout',
  requireRoles('super_admin', 'finance_manager'),
  validateBody(
    z.object({
      payoutReference: z.string().min(3),
      paymentMethod: z.string().default('neft_rtgs'),
    })
  ),
  async (req, res, next) => {
    try {
      const result = await withTransaction(async (client) => {
        const resL = await client.query(
          `UPDATE public.commission_ledger
              SET status = 'paid', paid_at = now(), payout_reference = $2
            WHERE id = $1 AND status = 'approved'
            RETURNING *`,
          [req.params.id, req.body.payoutReference]
        );
        if (resL.rowCount === 0) {
          throw new BadRequestError('Commission must be approved before payout');
        }
        const ledger = resL.rows[0];

        // Record payment for direct broker
        await client.query(
          `INSERT INTO public.payments (transaction_id, payment_type, amount, payment_method, reference_number, status, confirmed_by, confirmed_at)
           VALUES ($1, 'commission_payout', $2, $3, $4, 'confirmed', $5, now())`,
          [
            ledger.transaction_id,
            ledger.direct_broker_net_payable,
            req.body.paymentMethod,
            req.body.payoutReference,
            req.actor!.userId,
          ]
        );

        // Mark approved referral rewards paid & record payout payments
        const refPaid = await client.query(
          `UPDATE public.referral_rewards
              SET status = 'paid', paid_at = now()
            WHERE commission_ledger_id = $1 AND status = 'approved'
            RETURNING *`,
          [ledger.id]
        );
        for (const rr of refPaid.rows) {
          await client.query(
            `INSERT INTO public.payments (transaction_id, payment_type, amount, payment_method, reference_number, status, confirmed_by, confirmed_at)
             VALUES ($1, 'referral_payout', $2, $3, $4, 'confirmed', $5, now())`,
            [
              ledger.transaction_id,
              rr.net_amount,
              req.body.paymentMethod,
              `${req.body.payoutReference}-L${rr.referral_level}`,
              req.actor!.userId,
            ]
          );
        }

        await client.query(
          `UPDATE public.transactions SET stage = 'commission_payout' WHERE id = $1`,
          [ledger.transaction_id]
        );

        await writeAuditLog(
          {
            actorUserId: req.actor!.userId,
            actorRole: req.actor!.role,
            action: 'COMMISSION_PAID',
            entityType: 'commission_ledger',
            entityId: ledger.id,
            newValues: { payoutReference: req.body.payoutReference },
          },
          client
        );

        return ledger;
      });
      res.json({ success: true, data: result });
    } catch (err) {
      next(err);
    }
  }
);

router.patch(
  '/admin/referrals/:id/status',
  requireRoles('super_admin', 'finance_manager', 'broker_manager'),
  validateBody(
    z.object({
      status: z.enum(['approved', 'on_hold', 'forfeited']),
      reason: z.string().min(3),
    })
  ),
  async (req, res, next) => {
    try {
      const updated = await withTransaction(async (client) => {
        const prev = await client.query(`SELECT * FROM public.referral_rewards WHERE id = $1`, [req.params.id]);
        if (prev.rowCount === 0) throw new NotFoundError('Referral reward not found');
        const upd = await client.query(
          `UPDATE public.referral_rewards
              SET status = $2,
                  hold_reason = CASE WHEN $2 IN ('on_hold','forfeited') THEN $3 ELSE NULL END,
                  approved_by = CASE WHEN $2 = 'approved' THEN $4 ELSE approved_by END,
                  approved_at = CASE WHEN $2 = 'approved' THEN now() ELSE approved_at END
            WHERE id = $1 RETURNING *`,
          [req.params.id, req.body.status, req.body.reason, req.actor!.userId]
        );
        await writeAuditLog(
          {
            actorUserId: req.actor!.userId,
            actorRole: req.actor!.role,
            action: 'REFERRAL_REWARD_STATUS_UPDATED',
            entityType: 'referral_rewards',
            entityId: String(req.params.id),
            previousValues: { status: prev.rows[0].status },
            newValues: { status: req.body.status },
            reason: req.body.reason,
          },
          client
        );
        return upd.rows[0];
      });
      res.json({ success: true, data: updated });
    } catch (err) {
      next(err);
    }
  }
);

export default router;
