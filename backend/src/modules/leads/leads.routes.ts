import bcrypt from 'bcryptjs';
import crypto from 'crypto';
import { Router } from 'express';
import { z } from 'zod';
import { query, withTransaction } from '../../db/pool';
import { authenticate, requireRoles } from '../../middleware/auth';
import { validateBody } from '../../middleware/validate';
import { writeAuditLog } from '../../middleware/audit';
import { BadRequestError, ForbiddenError, NotFoundError } from '../../utils/errors';
import { dispatchNotification, notifyAllAdmins } from '../notifications/notifications.service';

const router = Router();

const createEnquirySchema = z.object({
  propertyId: z.string().uuid(),
  enquiryType: z.enum(['enquire_now', 'request_callback', 'schedule_site_visit', 'more_info']),
  message: z.string().max(1000).optional(),
  preferredVisitDate: z.string().datetime().optional(),
  budgetMin: z.number().nonnegative().optional(),
  budgetMax: z.number().nonnegative().optional(),
  customerRequirements: z.record(z.any()).optional(),
});

const brokerCreateLeadSchema = z.object({
  propertyId: z.string().uuid(),
  buyerName: z.string().min(2).max(120),
  buyerPhone: z.string().min(8).max(20),
  buyerEmail: z.string().email().optional(),
  message: z.string().max(1000).optional(),
  preferredVisitDate: z.string().datetime().optional(),
});

// ============================================================================
// BUYER ENQUIRY SUBMISSION (LANDS IN ADMIN REVIEW FIRST) & TRACKING
// ============================================================================

router.post('/enquiries', authenticate, requireRoles('buyer'), validateBody(createEnquirySchema), async (req, res, next) => {
  try {
    const b = req.body;
    const data = await withTransaction(async (client) => {
      const propRes = await client.query(
        `SELECT id, property_code, title FROM public.public_properties_view WHERE id = $1`,
        [b.propertyId]
      );
      if (propRes.rowCount === 0) {
        throw new NotFoundError('Property not found or unavailable for enquiries');
      }
      const prop = propRes.rows[0];

      // Business Rule: Every buyer enquiry lands with Admin first (NO auto-assignment to broker).
      const enqRes = await client.query(
        `INSERT INTO public.enquiries (property_id, buyer_id, enquiry_type, message, preferred_visit_date, status)
         VALUES ($1, $2, $3, $4, $5, 'open')
         RETURNING *`,
        [
          b.propertyId,
          req.actor!.buyerId,
          b.enquiryType,
          b.message || null,
          b.preferredVisitDate || null,
        ]
      );
      const enquiry = enqRes.rows[0];

      const leadRes = await client.query(
        `INSERT INTO public.leads (
           enquiry_id, property_id, buyer_id, assigned_broker_id, source, status,
           customer_requirements, budget_min, budget_max
         ) VALUES ($1, $2, $3, NULL, 'buyer_enquiry', 'new_admin_review', $4::jsonb, $5, $6)
         RETURNING *`,
        [
          enquiry.id,
          b.propertyId,
          req.actor!.buyerId,
          JSON.stringify(b.customerRequirements || {}),
          b.budgetMin || null,
          b.budgetMax || null,
        ]
      );
      const lead = leadRes.rows[0];

      let siteVisit = null;
      if (b.enquiryType === 'schedule_site_visit' && b.preferredVisitDate) {
        const svRes = await client.query(
          `INSERT INTO public.site_visits (
             lead_id, property_id, buyer_id, broker_id, scheduled_at, requested_date,
             status, exact_location_released
           ) VALUES ($1, $2, $3, NULL, $4, $4, 'requested', false)
           RETURNING *`,
          [lead.id, b.propertyId, req.actor!.buyerId, b.preferredVisitDate]
        );
        siteVisit = svRes.rows[0];
      }

      await dispatchNotification(
        {
          userId: req.actor!.userId,
          recipientRole: 'buyer',
          title: 'Enquiry Received for Admin Review',
          body: `Your enquiry (${lead.lead_code}) for ${prop.title} is under review. Admin will assign a dedicated advisor shortly.`,
          eventType: 'enquiry_confirmation',
          metadata: { leadId: lead.id, leadCode: lead.lead_code, propertyId: prop.id },
        },
        client
      );

      await notifyAllAdmins(
        {
          title: 'New Lead Awaiting Admin Assignment',
          body: `${req.actor!.fullName} submitted ${b.enquiryType} on ${prop.property_code} (${lead.lead_code}). Assign a broker in Lead Inbox.`,
          eventType: 'new_enquiry',
          metadata: { leadId: lead.id, enquiryId: enquiry.id, status: 'new_admin_review' },
        },
        client
      );

      await writeAuditLog(
        {
          actorUserId: req.actor!.userId,
          actorRole: req.actor!.role,
          action: 'BUYER_ENQUIRY_CREATED',
          entityType: 'leads',
          entityId: lead.id,
          newValues: { propertyId: prop.id, leadCode: lead.lead_code, status: 'new_admin_review' },
        },
        client
      );

      return { enquiry, lead, siteVisit };
    });

    res.status(201).json({ success: true, data });
  } catch (err) {
    next(err);
  }
});

router.get('/enquiries/my', authenticate, requireRoles('buyer'), async (req, res, next) => {
  try {
    const result = await query(
      `SELECT e.*, l.id AS lead_id, l.lead_code, l.status AS lead_status, l.source,
              p.property_code, p.title AS property_title, p.city, p.locality, p.public_display_price AS asking_price,
              br.broker_code, up.full_name AS assigned_broker_name, u.phone AS assigned_broker_phone,
              COALESCE(
                (SELECT json_agg(json_build_object(
                   'id', sv.id,
                   'scheduled_at', sv.scheduled_at,
                   'requested_date', sv.requested_date,
                   'approved_date', sv.approved_date,
                   'admin_notes', sv.admin_notes,
                   'exact_location_released', sv.exact_location_released,
                   'approved_location', CASE
                     WHEN sv.exact_location_released AND sv.status IN ('approved','rescheduled','confirmed','completed')
                     THEN json_build_object(
                       'exact_address', p.exact_address,
                       'exact_plot_number', p.exact_plot_number,
                       'latitude', p.latitude,
                       'longitude', p.longitude
                     )
                     ELSE NULL
                   END,
                   'status', sv.status
                 ) ORDER BY sv.scheduled_at DESC)
                   FROM public.site_visits sv WHERE sv.lead_id = l.id),
                '[]'::json
              ) AS site_visits
         FROM public.enquiries e
         JOIN public.leads l ON l.enquiry_id = e.id
         JOIN public.properties p ON p.id = e.property_id
         LEFT JOIN public.brokers br ON br.id = l.assigned_broker_id
         LEFT JOIN public.user_profiles up ON up.user_id = br.user_id
         LEFT JOIN public.users u ON u.id = br.user_id
        WHERE e.buyer_id = $1
        ORDER BY e.created_at DESC`,
      [req.actor!.buyerId]
    );
    res.json({ success: true, data: result.rows });
  } catch (err) {
    next(err);
  }
});

// ============================================================================
// BROKER LEAD MANAGEMENT (ASSIGNED ONLY + BROKER WALK-IN CUSTOMER LEAD)
// ============================================================================

router.post(
  '/leads/broker',
  authenticate,
  requireRoles('broker'),
  validateBody(brokerCreateLeadSchema),
  async (req, res, next) => {
    try {
      const b = req.body;
      const data = await withTransaction(async (client) => {
        const assignRes = await client.query(
          `SELECT p.id, p.property_code, p.title
             FROM public.property_assignments pa
             JOIN public.properties p ON p.id = pa.property_id
            WHERE pa.property_id = $1 AND pa.broker_id = $2 AND pa.is_active = true`,
          [b.propertyId, req.actor!.brokerId]
        );
        if (assignRes.rowCount === 0) {
          throw new ForbiddenError('Property is not assigned to your broker account');
        }
        const prop = assignRes.rows[0];

        // Find or register buyer cleanly (never expose existing PII to broker unnecessarily)
        let buyerId: string;
        const existingUser = await client.query(
          `SELECT u.id, bu.id AS buyer_id
             FROM public.users u
             LEFT JOIN public.buyers bu ON bu.user_id = u.id
            WHERE u.phone = $1 OR ($2::text IS NOT NULL AND LOWER(u.email) = LOWER($2))`,
          [b.buyerPhone, b.buyerEmail || null]
        );
        if (existingUser.rowCount && existingUser.rowCount > 0) {
          if (existingUser.rows[0].buyer_id) {
            buyerId = existingUser.rows[0].buyer_id;
          } else {
            const newBuy = await client.query(
              `INSERT INTO public.buyers (user_id) VALUES ($1) RETURNING id`,
              [existingUser.rows[0].id]
            );
            buyerId = newBuy.rows[0].id;
          }
        } else {
          const tempHash = await bcrypt.hash(crypto.randomBytes(12).toString('hex'), 10);
          const uRes = await client.query(
            `INSERT INTO public.users (email, phone, password_hash, role, status, is_phone_verified)
             VALUES ($1, $2, $3, 'buyer', 'active', false) RETURNING id`,
            [b.buyerEmail || null, b.buyerPhone, tempHash]
          );
          await client.query(
            `INSERT INTO public.user_profiles (user_id, full_name) VALUES ($1, $2)`,
            [uRes.rows[0].id, b.buyerName]
          );
          const buyRes = await client.query(
            `INSERT INTO public.buyers (user_id) VALUES ($1) RETURNING id`,
            [uRes.rows[0].id]
          );
          buyerId = buyRes.rows[0].id;
        }

        const enqRes = await client.query(
          `INSERT INTO public.enquiries (property_id, buyer_id, enquiry_type, message, preferred_visit_date, status)
           VALUES ($1, $2, $3, $4, $5, 'assigned') RETURNING *`,
          [
            b.propertyId,
            buyerId,
            b.preferredVisitDate ? 'schedule_site_visit' : 'enquire_now',
            b.message || 'Broker-submitted client enquiry',
            b.preferredVisitDate || null,
          ]
        );
        const enquiry = enqRes.rows[0];

        const leadRes = await client.query(
          `INSERT INTO public.leads (
             enquiry_id, property_id, buyer_id, assigned_broker_id, source, status
           ) VALUES ($1, $2, $3, $4, 'broker_submitted', 'assigned') RETURNING *`,
          [enquiry.id, b.propertyId, buyerId, req.actor!.brokerId]
        );
        const lead = leadRes.rows[0];

        let siteVisit = null;
        if (b.preferredVisitDate) {
          const svRes = await client.query(
            `INSERT INTO public.site_visits (
               lead_id, property_id, buyer_id, broker_id, scheduled_at, requested_date,
               status, exact_location_released
             ) VALUES ($1, $2, $3, $4, $5, $5, 'requested', false) RETURNING *`,
            [lead.id, b.propertyId, buyerId, req.actor!.brokerId, b.preferredVisitDate]
          );
          siteVisit = svRes.rows[0];
        }

        await notifyAllAdmins(
          {
            title: 'Broker Added Customer Lead',
            body: `${req.actor!.fullName} registered lead ${lead.lead_code} for ${prop.property_code}.`,
            eventType: 'broker_lead_created',
            metadata: { leadId: lead.id, propertyId: prop.id },
          },
          client
        );

        await writeAuditLog(
          {
            actorUserId: req.actor!.userId,
            actorRole: req.actor!.role,
            action: 'BROKER_LEAD_CREATED',
            entityType: 'leads',
            entityId: lead.id,
            newValues: { propertyId: prop.id, buyerPhone: b.buyerPhone },
          },
          client
        );

        return { enquiry, lead, siteVisit };
      });
      res.status(201).json({ success: true, data });
    } catch (err) {
      next(err);
    }
  }
);

router.get('/leads/broker', authenticate, requireRoles('broker'), async (req, res, next) => {
  try {
    const status = req.query.status as string | undefined;
    const params: any[] = [req.actor!.brokerId];
    const whereExtra = status ? `AND l.status = $2` : '';
    if (status) params.push(status);

    const result = await query(
      `SELECT l.*, p.property_code, p.title AS property_title, p.city, p.locality, p.public_display_price,
              up.full_name AS buyer_name, u.phone AS buyer_phone, u.email AS buyer_email,
              e.enquiry_type, e.message AS initial_message,
              COALESCE(
                (SELECT json_agg(json_build_object('id', lf.id, 'note', lf.note, 'status_at_time', lf.status_at_time, 'reminder_at', lf.reminder_at, 'created_at', lf.created_at) ORDER BY lf.created_at DESC)
                   FROM public.lead_followups lf WHERE lf.lead_id = l.id),
                '[]'::json
              ) AS followups,
              COALESCE(
                (SELECT json_agg(json_build_object(
                   'id', sv.id,
                   'scheduled_at', sv.scheduled_at,
                   'requested_date', sv.requested_date,
                   'approved_date', sv.approved_date,
                   'admin_notes', sv.admin_notes,
                   'exact_location_released', sv.exact_location_released,
                   'approved_location', CASE
                     WHEN sv.exact_location_released AND sv.status IN ('approved','rescheduled','confirmed','completed')
                     THEN json_build_object('exact_address', p.exact_address, 'exact_plot_number', p.exact_plot_number, 'latitude', p.latitude, 'longitude', p.longitude)
                     ELSE NULL
                   END,
                   'status', sv.status,
                   'feedback', sv.feedback
                 ) ORDER BY sv.scheduled_at DESC)
                   FROM public.site_visits sv WHERE sv.lead_id = l.id),
                '[]'::json
              ) AS site_visits
         FROM public.leads l
         JOIN public.properties p ON p.id = l.property_id
         JOIN public.buyers bu ON bu.id = l.buyer_id
         JOIN public.users u ON u.id = bu.user_id
         JOIN public.user_profiles up ON up.user_id = bu.user_id
         LEFT JOIN public.enquiries e ON e.id = l.enquiry_id
        WHERE l.assigned_broker_id = $1 ${whereExtra}
        ORDER BY l.updated_at DESC`,
      params
    );
    res.json({ success: true, data: result.rows });
  } catch (err) {
    next(err);
  }
});

router.patch(
  '/leads/:id/status',
  authenticate,
  requireRoles('broker', 'super_admin', 'broker_manager'),
  validateBody(
    z.object({
      status: z.enum([
        'new_admin_review',
        'new',
        'assigned',
        'contacted',
        'interested',
        'site_visit_scheduled',
        'site_visit_completed',
        'negotiation',
        'booking_pending',
        'deal_closed',
        'won',
        'lost',
        'duplicate',
        'follow_up_required',
      ]),
      note: z.string().optional(),
      nextFollowupAt: z.string().datetime().optional(),
    })
  ),
  async (req, res, next) => {
    try {
      const leadRes = await query(`SELECT * FROM public.leads WHERE id = $1`, [req.params.id]);
      if (leadRes.rowCount === 0) throw new NotFoundError('Lead not found');
      const lead = leadRes.rows[0];

      if (req.actor!.role === 'broker' && lead.assigned_broker_id !== req.actor!.brokerId) {
        throw new ForbiddenError('Lead is not assigned to you');
      }

      if (req.actor!.role === 'broker' && ['deal_closed', 'won'].includes(req.body.status)) {
        const txnCheck = await query(
          `SELECT id FROM public.transactions WHERE property_id = $1 AND buyer_id = $2 AND evidence_verified = true AND stage IN ('registry_completion','commission_approval','commission_payout')`,
          [lead.property_id, lead.buyer_id]
        );
        if (txnCheck.rowCount === 0) {
          throw new ForbiddenError(
            'Deal closure requires admin verification and supporting transaction evidence'
          );
        }
      }

      const updated = await withTransaction(async (client) => {
        const uRes = await client.query(
          `UPDATE public.leads
              SET status = $2, next_followup_at = COALESCE($3, next_followup_at)
            WHERE id = $1
            RETURNING *`,
          [req.params.id, req.body.status, req.body.nextFollowupAt || null]
        );

        if (req.body.note && req.actor!.brokerId) {
          await client.query(
            `INSERT INTO public.lead_followups (lead_id, broker_id, note, status_at_time, reminder_at)
             VALUES ($1, $2, $3, $4, $5)`,
            [req.params.id, req.actor!.brokerId, req.body.note, req.body.status, req.body.nextFollowupAt || null]
          );
        }

        const buyerUser = await client.query(`SELECT user_id FROM public.buyers WHERE id = $1`, [lead.buyer_id]);
        if (buyerUser.rowCount && buyerUser.rowCount > 0) {
          await dispatchNotification(
            {
              userId: buyerUser.rows[0].user_id,
              recipientRole: 'buyer',
              title: 'Enquiry Status Updated',
              body: `Your enquiry ${lead.lead_code} is now "${req.body.status.replace(/_/g, ' ')}".`,
              eventType: 'broker_response',
              metadata: { leadId: lead.id, status: req.body.status },
            },
            client
          );
        }

        return uRes.rows[0];
      });

      res.json({ success: true, data: updated });
    } catch (err) {
      next(err);
    }
  }
);

router.post(
  '/leads/:id/followups',
  authenticate,
  requireRoles('broker'),
  validateBody(
    z.object({
      note: z.string().min(2),
      reminderAt: z.string().datetime().optional(),
      customerRequirements: z.record(z.any()).optional(),
    })
  ),
  async (req, res, next) => {
    try {
      const leadRes = await query(`SELECT * FROM public.leads WHERE id = $1`, [req.params.id]);
      if (leadRes.rowCount === 0) throw new NotFoundError('Lead not found');
      if (leadRes.rows[0].assigned_broker_id !== req.actor!.brokerId) {
        throw new ForbiddenError('Lead is not assigned to you');
      }

      const followup = await withTransaction(async (client) => {
        const fRes = await client.query(
          `INSERT INTO public.lead_followups (lead_id, broker_id, note, status_at_time, reminder_at)
           VALUES ($1, $2, $3, $4, $5)
           RETURNING *`,
          [req.params.id, req.actor!.brokerId, req.body.note, leadRes.rows[0].status, req.body.reminderAt || null]
        );
        if (req.body.reminderAt || req.body.customerRequirements) {
          await client.query(
            `UPDATE public.leads
                SET next_followup_at = COALESCE($2, next_followup_at),
                    customer_requirements = COALESCE($3::jsonb, customer_requirements)
              WHERE id = $1`,
            [
              req.params.id,
              req.body.reminderAt || null,
              req.body.customerRequirements ? JSON.stringify(req.body.customerRequirements) : null,
            ]
          );
        }
        return fRes.rows[0];
      });

      res.status(201).json({ success: true, data: followup });
    } catch (err) {
      next(err);
    }
  }
);

// Site visit request -> always lands in status='requested' until Admin approves
router.post(
  '/leads/:id/site-visits',
  authenticate,
  requireRoles('broker', 'buyer'),
  validateBody(z.object({ scheduledAt: z.string().datetime(), notes: z.string().optional() })),
  async (req, res, next) => {
    try {
      const leadRes = await query(`SELECT * FROM public.leads WHERE id = $1`, [req.params.id]);
      if (leadRes.rowCount === 0) throw new NotFoundError('Lead not found');
      const lead = leadRes.rows[0];

      if (req.actor!.role === 'broker' && lead.assigned_broker_id !== req.actor!.brokerId) {
        throw new ForbiddenError('Not authorized for this lead');
      }
      if (req.actor!.role === 'buyer' && lead.buyer_id !== req.actor!.buyerId) {
        throw new ForbiddenError('Not authorized for this lead');
      }

      const visit = await withTransaction(async (client) => {
        const sv = await client.query(
          `INSERT INTO public.site_visits (
             lead_id, property_id, buyer_id, broker_id, scheduled_at, requested_date,
             status, admin_notes, exact_location_released
           ) VALUES ($1, $2, $3, $4, $5, $5, 'requested', $6, false)
           RETURNING *`,
          [lead.id, lead.property_id, lead.buyer_id, lead.assigned_broker_id, req.body.scheduledAt, req.body.notes || null]
        );

        await notifyAllAdmins(
          {
            title: 'Site Visit Approval Required',
            body: `Visit requested for lead ${lead.lead_code} on ${new Date(req.body.scheduledAt).toLocaleDateString()}. Exact location remains locked until approved.`,
            eventType: 'site_visit_requested',
            metadata: { siteVisitId: sv.rows[0].id, leadId: lead.id },
          },
          client
        );

        await writeAuditLog(
          {
            actorUserId: req.actor!.userId,
            actorRole: req.actor!.role,
            action: 'SITE_VISIT_REQUESTED',
            entityType: 'site_visits',
            entityId: sv.rows[0].id,
            newValues: { leadId: lead.id, requestedDate: req.body.scheduledAt },
          },
          client
        );

        return sv.rows[0];
      });

      res.status(201).json({ success: true, data: visit });
    } catch (err) {
      next(err);
    }
  }
);

router.patch(
  '/site-visits/:id',
  authenticate,
  requireRoles('broker', 'buyer', 'super_admin', 'broker_manager'),
  validateBody(
    z.object({
      status: z.enum(['scheduled', 'confirmed', 'completed', 'cancelled', 'no_show']),
      feedback: z.string().optional(),
      buyerRating: z.number().int().min(1).max(5).optional(),
    })
  ),
  async (req, res, next) => {
    try {
      const svRes = await query(`SELECT * FROM public.site_visits WHERE id = $1`, [req.params.id]);
      if (svRes.rowCount === 0) throw new NotFoundError('Site visit not found');
      const sv = svRes.rows[0];

      if (req.actor!.role === 'broker' && sv.broker_id !== req.actor!.brokerId) {
        throw new ForbiddenError('Not authorized for this site visit');
      }
      if (req.actor!.role === 'buyer' && sv.buyer_id !== req.actor!.buyerId) {
        throw new ForbiddenError('Not authorized for this site visit');
      }
      if (req.body.status === 'completed' && !['approved', 'rescheduled', 'confirmed', 'scheduled'].includes(sv.status)) {
        throw new BadRequestError('Site visit must be approved by Admin before it can be marked completed');
      }

      const updated = await withTransaction(async (client) => {
        const resUpd = await client.query(
          `UPDATE public.site_visits
              SET status = $2,
                  feedback = COALESCE($3, feedback),
                  buyer_rating = COALESCE($4, buyer_rating),
                  completed_at = CASE WHEN $2 = 'completed' THEN now() ELSE completed_at END
            WHERE id = $1
            RETURNING *`,
          [req.params.id, req.body.status, req.body.feedback || null, req.body.buyerRating || null]
        );
        if (req.body.status === 'completed') {
          await client.query(`UPDATE public.leads SET status = 'site_visit_completed' WHERE id = $1`, [sv.lead_id]);
        }
        return resUpd.rows[0];
      });

      res.json({ success: true, data: updated });
    } catch (err) {
      next(err);
    }
  }
);

// ============================================================================
// ADMIN LEAD INBOX, ASSIGNMENT & SITE VISIT APPROVAL
// ============================================================================

router.get(
  '/leads/admin',
  authenticate,
  requireRoles('super_admin', 'broker_manager', 'property_manager'),
  async (_req, res, next) => {
    try {
      const result = await query(
        `SELECT l.*, p.property_code, p.title AS property_title,
                bu_up.full_name AS buyer_name, bu_u.phone AS buyer_phone,
                br.broker_code, br_up.full_name AS broker_name
           FROM public.leads l
           JOIN public.properties p ON p.id = l.property_id
           JOIN public.buyers bu ON bu.id = l.buyer_id
           JOIN public.users bu_u ON bu_u.id = bu.user_id
           JOIN public.user_profiles bu_up ON bu_up.user_id = bu.user_id
           LEFT JOIN public.brokers br ON br.id = l.assigned_broker_id
           LEFT JOIN public.user_profiles br_up ON br_up.user_id = br.user_id
          ORDER BY l.created_at DESC`
      );
      res.json({ success: true, data: result.rows });
    } catch (err) {
      next(err);
    }
  }
);

router.post(
  '/leads/admin/:id/assign',
  authenticate,
  requireRoles('super_admin', 'broker_manager'),
  validateBody(z.object({ brokerId: z.string().uuid() })),
  async (req, res, next) => {
    try {
      const brkRes = await query(
        `SELECT br.id, br.user_id, u.status FROM public.brokers br JOIN public.users u ON u.id = br.user_id WHERE br.id = $1`,
        [req.body.brokerId]
      );
      if (brkRes.rowCount === 0) throw new NotFoundError('Broker not found');
      if (brkRes.rows[0].status !== 'active') throw new BadRequestError('Broker is not active');

      const result = await withTransaction(async (client) => {
        const resL = await client.query(
          `UPDATE public.leads
              SET assigned_broker_id = $2,
                  assigned_by = $3,
                  status = CASE WHEN status IN ('new_admin_review', 'new') THEN 'assigned' ELSE status END
            WHERE id = $1
            RETURNING *`,
          [req.params.id, req.body.brokerId, req.actor!.userId]
        );
        if (resL.rowCount === 0) throw new NotFoundError('Lead not found');
        const lead = resL.rows[0];

        if (lead.enquiry_id) {
          await client.query(`UPDATE public.enquiries SET status = 'assigned' WHERE id = $1`, [lead.enquiry_id]);
        }

        // Also update any pending requested site visit on this lead with the assigned broker
        await client.query(
          `UPDATE public.site_visits SET broker_id = COALESCE(broker_id, $2) WHERE lead_id = $1 AND status = 'requested'`,
          [lead.id, req.body.brokerId]
        );

        await dispatchNotification(
          {
            userId: brkRes.rows[0].user_id,
            recipientRole: 'broker',
            title: 'Lead Assigned by Admin',
            body: `Lead ${lead.lead_code} has been assigned to you.`,
            eventType: 'new_lead_assignment',
            metadata: { leadId: lead.id },
          },
          client
        );

        await writeAuditLog(
          {
            actorUserId: req.actor!.userId,
            actorRole: req.actor!.role,
            action: 'LEAD_ASSIGNED',
            entityType: 'leads',
            entityId: String(req.params.id),
            newValues: { brokerId: req.body.brokerId, status: lead.status },
          },
          client
        );

        return lead;
      });

      res.json({ success: true, data: result });
    } catch (err) {
      next(err);
    }
  }
);

router.get(
  '/leads/admin/visits',
  authenticate,
  requireRoles('super_admin', 'property_manager', 'broker_manager'),
  async (_req, res, next) => {
    try {
      const result = await query(
        `SELECT sv.*, p.property_code, p.title AS property_title, p.exact_address, p.exact_plot_number,
                l.lead_code, bu_up.full_name AS buyer_name, bu_u.phone AS buyer_phone,
                br.broker_code, br_up.full_name AS broker_name
           FROM public.site_visits sv
           JOIN public.leads l ON l.id = sv.lead_id
           JOIN public.properties p ON p.id = sv.property_id
           JOIN public.buyers bu ON bu.id = sv.buyer_id
           JOIN public.users bu_u ON bu_u.id = bu.user_id
           JOIN public.user_profiles bu_up ON bu_up.user_id = bu.user_id
           LEFT JOIN public.brokers br ON br.id = sv.broker_id
           LEFT JOIN public.user_profiles br_up ON br_up.user_id = br.user_id
          ORDER BY sv.created_at DESC`
      );
      res.json({ success: true, data: result.rows });
    } catch (err) {
      next(err);
    }
  }
);

router.patch(
  '/leads/admin/visits/:id',
  authenticate,
  requireRoles('super_admin', 'property_manager', 'broker_manager'),
  validateBody(
    z.object({
      status: z.enum(['approved', 'rescheduled', 'rejected', 'completed', 'cancelled']),
      approvedDate: z.string().datetime().optional(),
      adminNotes: z.string().optional(),
    })
  ),
  async (req, res, next) => {
    try {
      const b = req.body;
      const updated = await withTransaction(async (client) => {
        const svRes = await client.query(`SELECT * FROM public.site_visits WHERE id = $1`, [req.params.id]);
        if (svRes.rowCount === 0) throw new NotFoundError('Site visit not found');
        const sv = svRes.rows[0];

        const releaseLocation = ['approved', 'rescheduled', 'completed'].includes(b.status);
        const updRes = await client.query(
          `UPDATE public.site_visits
              SET status = $2,
                  approved_date = CASE WHEN $2 IN ('approved','rescheduled') THEN COALESCE($3, scheduled_at) ELSE approved_date END,
                  scheduled_at = CASE WHEN $2 IN ('approved','rescheduled') THEN COALESCE($3, scheduled_at) ELSE scheduled_at END,
                  approved_by = $4,
                  admin_notes = COALESCE($5, admin_notes),
                  exact_location_released = $6,
                  completed_at = CASE WHEN $2 = 'completed' THEN now() ELSE completed_at END
            WHERE id = $1
            RETURNING *`,
          [sv.id, b.status, b.approvedDate || null, req.actor!.userId, b.adminNotes || null, releaseLocation]
        );
        const upd = updRes.rows[0];

        if (b.status === 'approved' || b.status === 'rescheduled') {
          await client.query(`UPDATE public.leads SET status = 'site_visit_scheduled' WHERE id = $1`, [sv.lead_id]);
        } else if (b.status === 'completed') {
          await client.query(`UPDATE public.leads SET status = 'site_visit_completed' WHERE id = $1`, [sv.lead_id]);
        }

        const participantsRes = await client.query(
          `SELECT p.title, p.exact_address, bu.user_id AS buyer_user_id, br.user_id AS broker_user_id
             FROM public.properties p
             JOIN public.buyers bu ON bu.id = $2
             LEFT JOIN public.brokers br ON br.id = $3
            WHERE p.id = $1`,
          [sv.property_id, sv.buyer_id, sv.broker_id]
        );
        const info = participantsRes.rows[0];
        if (info) {
          const msg = releaseLocation
            ? `Site visit for "${info.title}" is ${b.status}. Exact address unlocked: ${info.exact_address || 'Check app'}.`
            : `Site visit request for "${info.title}" was ${b.status}. ${b.adminNotes || ''}`;
          await dispatchNotification(
            {
              userId: info.buyer_user_id,
              recipientRole: 'buyer',
              title: `Site Visit ${b.status.toUpperCase()}`,
              body: msg,
              eventType: 'site_visit_reviewed',
              metadata: { siteVisitId: sv.id, status: b.status },
            },
            client
          );
          if (info.broker_user_id) {
            await dispatchNotification(
              {
                userId: info.broker_user_id,
                recipientRole: 'broker',
                title: `Site Visit ${b.status.toUpperCase()}`,
                body: msg,
                eventType: 'site_visit_reviewed',
                metadata: { siteVisitId: sv.id, status: b.status },
              },
              client
            );
          }
        }

        await writeAuditLog(
          {
            actorUserId: req.actor!.userId,
            actorRole: req.actor!.role,
            action: 'SITE_VISIT_REVIEWED',
            entityType: 'site_visits',
            entityId: sv.id,
            previousValues: { status: sv.status },
            newValues: { status: b.status, exactLocationReleased: releaseLocation, approvedDate: b.approvedDate || null },
            reason: b.adminNotes || null,
          },
          client
        );

        return upd;
      });
      res.json({ success: true, data: updated });
    } catch (err) {
      next(err);
    }
  }
);

export default router;
