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

// ============================================================================
// BUYER ENQUIRY SUBMISSION & TRACKING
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

      // Auto-select an active assigned broker (least open leads) if available
      const brokerRes = await client.query(
        `SELECT pa.broker_id, br.user_id, up.full_name AS broker_name,
                (SELECT COUNT(*)::int FROM public.leads l WHERE l.assigned_broker_id = pa.broker_id AND l.status NOT IN ('deal_closed','lost')) AS active_leads
           FROM public.property_assignments pa
           JOIN public.brokers br ON br.id = pa.broker_id
           JOIN public.users u ON u.id = br.user_id
           JOIN public.user_profiles up ON up.user_id = br.user_id
          WHERE pa.property_id = $1 AND pa.is_active = true AND u.status = 'active'
          ORDER BY active_leads ASC, pa.assigned_at ASC
          LIMIT 1`,
        [b.propertyId]
      );
      const assignedBroker = brokerRes.rows[0] || null;

      const enqRes = await client.query(
        `INSERT INTO public.enquiries (property_id, buyer_id, enquiry_type, message, preferred_visit_date, status)
         VALUES ($1, $2, $3, $4, $5, $6)
         RETURNING *`,
        [
          b.propertyId,
          req.actor!.buyerId,
          b.enquiryType,
          b.message || null,
          b.preferredVisitDate || null,
          assignedBroker ? 'assigned' : 'open',
        ]
      );
      const enquiry = enqRes.rows[0];

      const leadStatus =
        b.enquiryType === 'schedule_site_visit' && b.preferredVisitDate
          ? 'site_visit_scheduled'
          : 'new';

      const leadRes = await client.query(
        `INSERT INTO public.leads (
           enquiry_id, property_id, buyer_id, assigned_broker_id, status,
           customer_requirements, budget_min, budget_max
         ) VALUES ($1, $2, $3, $4, $5, $6::jsonb, $7, $8)
         RETURNING *`,
        [
          enquiry.id,
          b.propertyId,
          req.actor!.buyerId,
          assignedBroker ? assignedBroker.broker_id : null,
          leadStatus,
          JSON.stringify(b.customerRequirements || {}),
          b.budgetMin || null,
          b.budgetMax || null,
        ]
      );
      const lead = leadRes.rows[0];

      let siteVisit = null;
      if (b.enquiryType === 'schedule_site_visit' && b.preferredVisitDate) {
        const svRes = await client.query(
          `INSERT INTO public.site_visits (lead_id, property_id, buyer_id, broker_id, scheduled_at, status)
           VALUES ($1, $2, $3, $4, $5, 'scheduled')
           RETURNING *`,
          [lead.id, b.propertyId, req.actor!.buyerId, assignedBroker?.broker_id || null, b.preferredVisitDate]
        );
        siteVisit = svRes.rows[0];
      }

      // Notify buyer, assigned broker, and admins
      await dispatchNotification(
        {
          userId: req.actor!.userId,
          recipientRole: 'buyer',
          title: 'Enquiry Confirmed',
          body: `Your enquiry (${lead.lead_code}) for ${prop.title} has been received.`,
          eventType: 'enquiry_confirmation',
          metadata: { leadId: lead.id, leadCode: lead.lead_code, propertyId: prop.id },
        },
        client
      );

      if (assignedBroker) {
        await dispatchNotification(
          {
            userId: assignedBroker.user_id,
            recipientRole: 'broker',
            title: 'New Lead Assigned',
            body: `Lead ${lead.lead_code} from ${req.actor!.fullName} for ${prop.title}.`,
            eventType: 'new_lead_assignment',
            channels: ['in_app', 'push', 'whatsapp'],
            metadata: { leadId: lead.id, leadCode: lead.lead_code },
          },
          client
        );
      }

      await notifyAllAdmins(
        {
          title: 'New Property Enquiry',
          body: `${req.actor!.fullName} submitted ${b.enquiryType} on ${prop.property_code} (${lead.lead_code}).`,
          eventType: 'new_enquiry',
          metadata: { leadId: lead.id, enquiryId: enquiry.id },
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
      `SELECT e.*, l.id AS lead_id, l.lead_code, l.status AS lead_status,
              p.property_code, p.title AS property_title, p.city, p.locality, p.public_display_price AS asking_price,
              br.broker_code, up.full_name AS assigned_broker_name, u.phone AS assigned_broker_phone,
              COALESCE(
                (SELECT json_agg(json_build_object('id', sv.id, 'scheduled_at', sv.scheduled_at, 'status', sv.status) ORDER BY sv.scheduled_at DESC)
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
// BROKER LEAD MANAGEMENT
// ============================================================================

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
                (SELECT json_agg(json_build_object('id', sv.id, 'scheduled_at', sv.scheduled_at, 'status', sv.status, 'feedback', sv.feedback) ORDER BY sv.scheduled_at DESC)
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
        'new',
        'contacted',
        'interested',
        'site_visit_scheduled',
        'site_visit_completed',
        'negotiation',
        'booking_pending',
        'deal_closed',
        'lost',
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

      // Section 8: Never mark a deal as closed based only on a broker's claim
      if (req.actor!.role === 'broker' && req.body.status === 'deal_closed') {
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

        // Notify buyer of broker progress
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

router.post(
  '/leads/:id/site-visits',
  authenticate,
  requireRoles('broker', 'buyer'),
  validateBody(z.object({ scheduledAt: z.string().datetime() })),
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
          `INSERT INTO public.site_visits (lead_id, property_id, buyer_id, broker_id, scheduled_at, status)
           VALUES ($1, $2, $3, $4, $5, 'scheduled')
           RETURNING *`,
          [lead.id, lead.property_id, lead.buyer_id, lead.assigned_broker_id, req.body.scheduledAt]
        );
        await client.query(`UPDATE public.leads SET status = 'site_visit_scheduled' WHERE id = $1`, [lead.id]);

        const buyerUser = await client.query(`SELECT user_id FROM public.buyers WHERE id = $1`, [lead.buyer_id]);
        if (buyerUser.rowCount && buyerUser.rowCount > 0) {
          await dispatchNotification(
            {
              userId: buyerUser.rows[0].user_id,
              recipientRole: 'buyer',
              title: 'Site Visit Scheduled',
              body: `Site visit for lead ${lead.lead_code} scheduled on ${new Date(req.body.scheduledAt).toLocaleString()}.`,
              eventType: 'site_visit_confirmation',
              metadata: { siteVisitId: sv.rows[0].id },
            },
            client
          );
        }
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
// ADMIN LEAD OVERSIGHT & ASSIGNMENT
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

      const result = await query(
        `UPDATE public.leads
            SET assigned_broker_id = $2, assigned_by = $3
          WHERE id = $1
          RETURNING *`,
        [req.params.id, req.body.brokerId, req.actor!.userId]
      );
      if (result.rowCount === 0) throw new NotFoundError('Lead not found');

      await dispatchNotification({
        userId: brkRes.rows[0].user_id,
        recipientRole: 'broker',
        title: 'Lead Assigned by Admin',
        body: `Lead ${result.rows[0].lead_code} has been assigned to you.`,
        eventType: 'new_lead_assignment',
        metadata: { leadId: result.rows[0].id },
      });

      await writeAuditLog({
        actorUserId: req.actor!.userId,
        actorRole: req.actor!.role,
        action: 'LEAD_ASSIGNED',
        entityType: 'leads',
        entityId: String(req.params.id),
        newValues: { brokerId: req.body.brokerId },
      });

      res.json({ success: true, data: result.rows[0] });
    } catch (err) {
      next(err);
    }
  }
);

export default router;
