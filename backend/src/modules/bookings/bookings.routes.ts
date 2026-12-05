import { Router } from 'express';
import { z } from 'zod';
import { query, withTransaction } from '../../db/pool';
import { authenticate, requireRoles } from '../../middleware/auth';
import { validateBody } from '../../middleware/validate';
import { writeAuditLog } from '../../middleware/audit';
import { BadRequestError, ConflictError, ForbiddenError, NotFoundError } from '../../utils/errors';
import { dispatchNotification, notifyAllAdmins } from '../notifications/notifications.service';
import {
  CommissionRuleSnapshot,
  generateCommissionLedgerForTransaction,
} from '../commissions/commission.engine';

const router = Router();
router.use(authenticate);

// Step 5 of Deal Flow: Broker or Buyer requests a booking
router.post(
  '/bookings',
  requireRoles('broker', 'buyer'),
  validateBody(
    z.object({
      propertyId: z.string().uuid(),
      buyerId: z.string().uuid().optional(),
      leadId: z.string().uuid().optional(),
      agreedSalePrice: z.number().positive(),
      bookingAmount: z.number().nonnegative(),
      supportingEvidenceUrl: z.string().optional(),
    })
  ),
  async (req, res, next) => {
    try {
      const b = req.body;
      const booking = await withTransaction(async (client) => {
        const propRes = await client.query(`SELECT * FROM public.properties WHERE id = $1`, [b.propertyId]);
        if (propRes.rowCount === 0) throw new NotFoundError('Property not found');
        const prop = propRes.rows[0];

        if (!['approved', 'active'].includes(prop.status) || prop.availability_status !== 'available') {
          throw new ConflictError('Property is not available for booking');
        }

        if (b.agreedSalePrice < Number(prop.min_acceptable_price)) {
          throw new BadRequestError(
            `Agreed sale price (₹${b.agreedSalePrice}) is below minimum acceptable price (₹${prop.min_acceptable_price})`
          );
        }

        let brokerId = req.actor!.brokerId;
        let buyerId = req.actor!.buyerId || b.buyerId;

        if (req.actor!.role === 'broker') {
          const assignCheck = await client.query(
            `SELECT id FROM public.property_assignments WHERE property_id = $1 AND broker_id = $2 AND is_active = true`,
            [b.propertyId, brokerId]
          );
          if (assignCheck.rowCount === 0) {
            throw new ForbiddenError('You are not assigned to this property');
          }
          if (!buyerId) throw new BadRequestError('buyerId is required when broker creates a booking');
        } else {
          // Buyer submitting booking: resolve broker from lead or assignment
          if (b.leadId) {
            const lRes = await client.query(`SELECT assigned_broker_id FROM public.leads WHERE id = $1`, [b.leadId]);
            brokerId = lRes.rows[0]?.assigned_broker_id;
          }
          if (!brokerId) {
            const paRes = await client.query(
              `SELECT broker_id FROM public.property_assignments WHERE property_id = $1 AND is_active = true LIMIT 1`,
              [b.propertyId]
            );
            if (paRes.rowCount === 0) {
              throw new BadRequestError('No broker assigned to this property yet');
            }
            brokerId = paRes.rows[0].broker_id;
          }
        }

        const bkgRes = await client.query(
          `INSERT INTO public.bookings (
             property_id, buyer_id, broker_id, lead_id,
             agreed_sale_price, booking_amount, status, supporting_evidence_url
           ) VALUES ($1,$2,$3,$4,$5,$6,'requested',$7)
           RETURNING *`,
          [
            b.propertyId,
            buyerId,
            brokerId,
            b.leadId || null,
            b.agreedSalePrice,
            b.bookingAmount,
            b.supportingEvidenceUrl || null,
          ]
        );
        const created = bkgRes.rows[0];

        if (b.leadId) {
          await client.query(`UPDATE public.leads SET status = 'booking_pending' WHERE id = $1`, [b.leadId]);
        }

        await notifyAllAdmins(
          {
            title: 'New Booking Request',
            body: `Booking ${created.booking_code} submitted for ${prop.property_code} at ₹${b.agreedSalePrice.toLocaleString('en-IN')}.`,
            eventType: 'booking_request',
            metadata: { bookingId: created.id, bookingCode: created.booking_code },
          },
          client
        );

        await writeAuditLog(
          {
            actorUserId: req.actor!.userId,
            actorRole: req.actor!.role,
            action: 'BOOKING_REQUESTED',
            entityType: 'bookings',
            entityId: created.id,
            newValues: created,
          },
          client
        );

        return created;
      });
      res.status(201).json({ success: true, data: booking });
    } catch (err) {
      next(err);
    }
  }
);

router.get('/bookings', async (req, res, next) => {
  try {
    let where = '';
    const params: any[] = [];
    if (req.actor!.role === 'buyer') {
      where = 'WHERE b.buyer_id = $1';
      params.push(req.actor!.buyerId);
    } else if (req.actor!.role === 'broker') {
      where = 'WHERE b.broker_id = $1';
      params.push(req.actor!.brokerId);
    }
    const result = await query(
      `SELECT b.*, p.property_code, p.title AS property_title,
              bu_up.full_name AS buyer_name, br.broker_code, br_up.full_name AS broker_name
         FROM public.bookings b
         JOIN public.properties p ON p.id = b.property_id
         JOIN public.buyers bu ON bu.id = b.buyer_id
         JOIN public.user_profiles bu_up ON bu_up.user_id = bu.user_id
         JOIN public.brokers br ON br.id = b.broker_id
         JOIN public.user_profiles br_up ON br_up.user_id = br.user_id
         ${where}
        ORDER BY b.created_at DESC`,
      params
    );
    res.json({ success: true, data: result.rows });
  } catch (err) {
    next(err);
  }
});

// Step 6: Admin verifies booking and converts it into a tracked Transaction (with price/rule snapshots)
router.post(
  '/bookings/:id/verify',
  requireRoles('super_admin', 'property_manager', 'finance_manager'),
  validateBody(
    z.object({
      approve: z.boolean(),
      rejectionReason: z.string().optional(),
    })
  ),
  async (req, res, next) => {
    try {
      const data = await withTransaction(async (client) => {
        const bRes = await client.query(`SELECT * FROM public.bookings WHERE id = $1`, [req.params.id]);
        if (bRes.rowCount === 0) throw new NotFoundError('Booking not found');
        const bkg = bRes.rows[0];
        if (bkg.status !== 'requested') {
          throw new BadRequestError(`Booking is already ${bkg.status}`);
        }

        if (!req.body.approve) {
          const rej = await client.query(
            `UPDATE public.bookings SET status = 'cancelled', rejection_reason = $2, verified_by = $3, verified_at = now() WHERE id = $1 RETURNING *`,
            [bkg.id, req.body.rejectionReason || 'Rejected by admin', req.actor!.userId]
          );
          return { booking: rej.rows[0], transaction: null };
        }

        const propRes = await client.query(`SELECT * FROM public.properties WHERE id = $1`, [bkg.property_id]);
        const prop = propRes.rows[0];

        const ruleRes = await client.query(
          `SELECT * FROM public.commission_rules WHERE property_id = $1 AND is_active = true`,
          [bkg.property_id]
        );
        const ruleRow = ruleRes.rows[0];
        const ruleSnapshot: CommissionRuleSnapshot = ruleRow
          ? {
              id: ruleRow.id,
              name: ruleRow.name,
              calculation_basis: ruleRow.calculation_basis,
              slabs: ruleRow.slabs,
              direct_broker_share_pct: Number(ruleRow.direct_broker_share_pct),
              level2_referrer_share_pct: Number(ruleRow.level2_referrer_share_pct),
              level3_referrer_share_pct: Number(ruleRow.level3_referrer_share_pct),
              company_reserve_pct: Number(ruleRow.company_reserve_pct),
              tds_tax_pct: Number(ruleRow.tds_tax_pct),
              gift_eligibility: ruleRow.gift_eligibility || [],
              payment_conditions: ruleRow.payment_conditions,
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

        await client.query(
          `UPDATE public.bookings
              SET status = 'converted_to_transaction', verified_by = $2, verified_at = now()
            WHERE id = $1`,
          [bkg.id, req.actor!.userId]
        );

        await client.query(
          `UPDATE public.properties SET status = 'reserved', availability_status = 'reserved' WHERE id = $1`,
          [bkg.property_id]
        );

        const txnRes = await client.query(
          `INSERT INTO public.transactions (
             booking_id, property_id, buyer_id, broker_id,
             agreed_sale_price, broker_base_price_snapshot, customer_display_price_snapshot,
             owner_brokerage_amount, brokerage_treatment,
             commission_rule_snapshot, stage, verified_by, verified_at
           ) VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10::jsonb,'admin_verification',$11,now())
           RETURNING *`,
          [
            bkg.id,
            bkg.property_id,
            bkg.buyer_id,
            bkg.broker_id,
            bkg.agreed_sale_price,
            prop.broker_base_price,
            prop.public_display_price,
            Number(prop.owner_brokerage_amount || 0),
            prop.brokerage_treatment || 'separate_from_margin',
            JSON.stringify(ruleSnapshot),
            req.actor!.userId,
          ]
        );
        const txn = txnRes.rows[0];

        if (Number(bkg.booking_amount) > 0) {
          await client.query(
            `INSERT INTO public.payments (transaction_id, booking_id, payment_type, amount, status)
             VALUES ($1, $2, 'token', $3, 'pending')`,
            [txn.id, bkg.id, bkg.booking_amount]
          );
        }

        await writeAuditLog(
          {
            actorUserId: req.actor!.userId,
            actorRole: req.actor!.role,
            action: 'BOOKING_VERIFIED_TO_TRANSACTION',
            entityType: 'transactions',
            entityId: txn.id,
            newValues: { bookingId: bkg.id, transactionCode: txn.transaction_code },
          },
          client
        );

        return { booking: { ...bkg, status: 'converted_to_transaction' }, transaction: txn };
      });
      res.json({ success: true, data });
    } catch (err) {
      next(err);
    }
  }
);

// List Transactions
router.get('/transactions', async (req, res, next) => {
  try {
    let where = '';
    const params: any[] = [];
    if (req.actor!.role === 'buyer') {
      where = 'WHERE t.buyer_id = $1';
      params.push(req.actor!.buyerId);
    } else if (req.actor!.role === 'broker') {
      where = 'WHERE t.broker_id = $1';
      params.push(req.actor!.brokerId);
    }
    const result = await query(
      `SELECT t.*, p.property_code, p.title AS property_title, p.city,
              bu_up.full_name AS buyer_name, br.broker_code, br_up.full_name AS broker_name,
              cl.id AS commission_ledger_id, cl.status AS commission_status,
              cl.commission_pool, cl.direct_broker_net_payable
         FROM public.transactions t
         JOIN public.properties p ON p.id = t.property_id
         JOIN public.buyers bu ON bu.id = t.buyer_id
         JOIN public.user_profiles bu_up ON bu_up.user_id = bu.user_id
         JOIN public.brokers br ON br.id = t.broker_id
         JOIN public.user_profiles br_up ON br_up.user_id = br.user_id
         LEFT JOIN public.commission_ledger cl ON cl.transaction_id = t.id
         ${where}
        ORDER BY t.created_at DESC`,
      params
    );
    res.json({ success: true, data: result.rows });
  } catch (err) {
    next(err);
  }
});

// Steps 7-9: Admin advances deal stage, confirms token payment, verifies registry & triggers Commission Ledger
router.patch(
  '/transactions/:id/stage',
  requireRoles('super_admin', 'property_manager', 'finance_manager'),
  validateBody(
    z.object({
      stage: z.enum([
        'admin_verification',
        'token_payment_confirmation',
        'agreement_processing',
        'registry_completion',
        'cancelled',
      ]),
      evidenceVerified: z.boolean().optional(),
      dealDocuments: z.array(z.record(z.any())).optional(),
      paymentReference: z.string().optional(),
      approvedExpenses: z.number().nonnegative().optional(),
      ownerBrokerageAmount: z.number().nonnegative().optional(),
      brokerageTreatment: z.enum(['within_margin', 'separate_from_margin']).optional(),
      manualCommissionOverride: z.number().nonnegative().nullable().optional(),
      manualOverrideReason: z.string().optional(),
      reason: z.string().optional(),
    })
  ),
  async (req, res, next) => {
    try {
      const b = req.body;
      if (
        b.manualCommissionOverride !== null &&
        b.manualCommissionOverride !== undefined &&
        (!b.manualOverrideReason || b.manualOverrideReason.trim().length < 3)
      ) {
        throw new BadRequestError('A mandatory audit reason is required for manual commission override');
      }
      const result = await withTransaction(async (client) => {
        const tRes = await client.query(`SELECT * FROM public.transactions WHERE id = $1`, [req.params.id]);
        if (tRes.rowCount === 0) throw new NotFoundError('Transaction not found');
        const txn = tRes.rows[0];

        if (b.stage === 'registry_completion' && !b.evidenceVerified && !txn.evidence_verified) {
          throw new BadRequestError(
            'Supporting evidence verification (evidenceVerified=true) is mandatory before registry completion'
          );
        }

        if (b.stage === 'token_payment_confirmation') {
          await client.query(
            `UPDATE public.payments
                SET status = 'confirmed',
                    reference_number = COALESCE($2, reference_number),
                    confirmed_by = $3,
                    confirmed_at = now()
              WHERE transaction_id = $1 AND payment_type = 'token' AND status = 'pending'`,
            [txn.id, b.paymentReference || null, req.actor!.userId]
          );
        }

        const updRes = await client.query(
          `UPDATE public.transactions
              SET stage = $2,
                  evidence_verified = COALESCE($3, evidence_verified),
                  deal_documents = COALESCE($4::jsonb, deal_documents),
                  approved_expenses = COALESCE($5, approved_expenses),
                  owner_brokerage_amount = COALESCE($6, owner_brokerage_amount),
                  brokerage_treatment = COALESCE($7, brokerage_treatment),
                  manual_commission_override = COALESCE($8, manual_commission_override),
                  manual_override_reason = COALESCE($9, manual_override_reason),
                  closed_at = CASE WHEN $2 = 'registry_completion' THEN now() ELSE closed_at END
            WHERE id = $1
            RETURNING *`,
          [
            txn.id,
            b.stage,
            b.evidenceVerified ?? null,
            b.dealDocuments ? JSON.stringify(b.dealDocuments) : null,
            b.approvedExpenses ?? null,
            b.ownerBrokerageAmount ?? null,
            b.brokerageTreatment ?? null,
            b.manualCommissionOverride ?? null,
            b.manualOverrideReason ?? null,
          ]
        );
        const updatedTxn = updRes.rows[0];

        let ledger = null;
        if (b.stage === 'registry_completion') {
          await client.query(
            `UPDATE public.properties SET status = 'sold', availability_status = 'sold' WHERE id = $1`,
            [txn.property_id]
          );
          await client.query(
            `UPDATE public.leads SET status = 'deal_closed' WHERE property_id = $1 AND buyer_id = $2`,
            [txn.property_id, txn.buyer_id]
          );
          ledger = await generateCommissionLedgerForTransaction(client, txn.id);

          // Notify broker and buyer
          const brkUser = await client.query(`SELECT user_id FROM public.brokers WHERE id = $1`, [txn.broker_id]);
          if (brkUser.rowCount && brkUser.rowCount > 0) {
            await dispatchNotification(
              {
                userId: brkUser.rows[0].user_id,
                recipientRole: 'broker',
                title: 'Deal Completed & Commission Calculated',
                body: `Deal ${txn.transaction_code} verified & closed. Commission pool: ₹${Number(ledger.commission_pool).toLocaleString('en-IN')}.`,
                eventType: 'deal_closed',
                metadata: { transactionId: txn.id, ledgerId: ledger.id },
              },
              client
            );
          }
        } else if (b.stage === 'cancelled') {
          await client.query(
            `UPDATE public.properties SET status = 'active', availability_status = 'available' WHERE id = $1`,
            [txn.property_id]
          );
          await client.query(`UPDATE public.bookings SET status = 'cancelled' WHERE id = $1`, [txn.booking_id]);
        }

        await writeAuditLog(
          {
            actorUserId: req.actor!.userId,
            actorRole: req.actor!.role,
            action: 'TRANSACTION_STAGE_UPDATED',
            entityType: 'transactions',
            entityId: txn.id,
            previousValues: { stage: txn.stage },
            newValues: { stage: b.stage, evidenceVerified: b.evidenceVerified },
            reason: b.reason || null,
          },
          client
        );

        return { transaction: updatedTxn, commissionLedger: ledger };
      });
      res.json({ success: true, data: result });
    } catch (err) {
      next(err);
    }
  }
);

export default router;
