import { Router } from 'express';
import multer from 'multer';
import { z } from 'zod';
import { query, withTransaction } from '../../db/pool';
import { authenticate, optionalAuth, requireRoles } from '../../middleware/auth';
import { validateBody } from '../../middleware/validate';
import { writeAuditLog } from '../../middleware/audit';
import { BadRequestError, ForbiddenError, NotFoundError } from '../../utils/errors';
import { storeFile } from '../../utils/storage';
import { dispatchNotification } from '../notifications/notifications.service';

const router = Router();
const upload = multer({ storage: multer.memoryStorage(), limits: { fileSize: 15 * 1024 * 1024 } });

const createPropertySchema = z.object({
  title: z.string().min(4).max(200),
  description: z.string().min(10),
  category: z.enum(['residential_plot', 'flat_apartment', 'independent_house', 'commercial']),
  status: z
    .enum(['draft', 'pending_verification', 'approved', 'active', 'reserved', 'sold', 'inactive', 'rejected'])
    .default('draft'),
  availabilityStatus: z.enum(['available', 'reserved', 'sold', 'hold']).default('available'),
  state: z.string().min(2),
  city: z.string().min(2),
  locality: z.string().min(2),
  areaName: z.string().optional(),
  pinCode: z.string().min(4).max(12),
  approximateLocation: z.string().min(3),
  exactAddress: z.string().optional(),
  exactPlotNumber: z.string().optional(),
  latitude: z.number().optional(),
  longitude: z.number().optional(),
  plotSizeSqft: z.number().nonnegative().optional(),
  builtUpAreaSqft: z.number().nonnegative().optional(),
  dimensions: z.string().optional(),
  facingDirection: z
    .enum(['North', 'South', 'East', 'West', 'North-East', 'North-West', 'South-East', 'South-West'])
    .optional(),
  roadWidthFt: z.number().nonnegative().optional(),
  constructionStatus: z.enum(['ready_to_move', 'under_construction']).default('ready_to_move'),
  amenities: z.array(z.string()).default([]),
  nearbyFacilities: z.array(z.string()).default([]),
  publicDisplayPrice: z.number().positive(),
  brokerBasePrice: z.number().positive(),
  minAcceptablePrice: z.number().positive(),
  maxNegotiationLimit: z.number().nonnegative().default(0),
  isNegotiable: z.boolean().default(true),
  isFeatured: z.boolean().default(false),
  ownerId: z.string().uuid().optional(),
  showOwnerToAssignedBroker: z.boolean().default(false),
  ownerBrokerageAmount: z.number().nonnegative().default(0),
  brokerageTreatment: z.enum(['within_margin', 'separate_from_margin']).default('separate_from_margin'),
});

const pricingUpdateSchema = z.object({
  publicDisplayPrice: z.number().positive().optional(),
  brokerBasePrice: z.number().positive().optional(),
  minAcceptablePrice: z.number().positive().optional(),
  maxNegotiationLimit: z.number().nonnegative().optional(),
  isNegotiable: z.boolean().optional(),
  ownerBrokerageAmount: z.number().nonnegative().optional(),
  brokerageTreatment: z.enum(['within_margin', 'separate_from_margin']).optional(),
  commissionRule: z
    .object({
      name: z.string().min(2),
      calculationBasis: z.enum([
        'gross_price_difference',
        'eligible_commission_base',
        'sale_price_percentage',
        'fixed',
      ]),
      slabs: z.array(
        z.object({
          min_price: z.number().nonnegative(),
          max_price: z.number().nullable(),
          rate_pct: z.number().nonnegative(),
        })
      ),
      directBrokerSharePct: z.number().min(0).max(100),
      level2ReferrerSharePct: z.number().min(0).max(100),
      level3ReferrerSharePct: z.number().min(0).max(100),
      companyReservePct: z.number().min(0).max(100),
      tdsTaxPct: z.number().min(0).max(100).default(5),
      giftEligibility: z.array(z.record(z.any())).default([]),
      paymentConditions: z.string().optional(),
    })
    .optional(),
  reason: z.string().min(3, 'Reason for price or commission change is mandatory'),
});

// ============================================================================
// PUBLIC / BUYER DISCOVERY ENDPOINTS (STRICTLY PRIVACY-FILTERED)
// ============================================================================

router.get('/home', optionalAuth, async (req, res, next) => {
  try {
    const baseSelect = `
      SELECT v.*,
             COALESCE(
               (SELECT json_agg(json_build_object('id', pi.id, 'image_url', pi.image_url, 'caption', pi.caption, 'is_primary', pi.is_primary) ORDER BY pi.sort_order)
                  FROM public.property_images pi WHERE pi.property_id = v.id),
               '[]'::json
             ) AS images
        FROM public.public_properties_view v
    `;

    const [featured, latest, popularLocations] = await Promise.all([
      query(`${baseSelect} WHERE v.is_featured = true ORDER BY v.created_at DESC LIMIT 6`),
      query(`${baseSelect} ORDER BY v.created_at DESC LIMIT 10`),
      query(`
        SELECT city, state, COUNT(*)::int AS property_count
          FROM public.public_properties_view
         GROUP BY city, state
         ORDER BY property_count DESC
         LIMIT 8
      `),
    ]);

    let recentlyViewed: any[] = [];
    if (req.actor?.buyerId) {
      const rv = await query(
        `SELECT v.*, rv.viewed_at,
                COALESCE(
                  (SELECT json_agg(json_build_object('id', pi.id, 'image_url', pi.image_url, 'is_primary', pi.is_primary) ORDER BY pi.sort_order)
                     FROM public.property_images pi WHERE pi.property_id = v.id),
                  '[]'::json
                ) AS images
           FROM public.recently_viewed rv
           JOIN public.public_properties_view v ON v.id = rv.property_id
          WHERE rv.buyer_id = $1
          ORDER BY rv.viewed_at DESC LIMIT 6`,
        [req.actor.buyerId]
      );
      recentlyViewed = rv.rows;
    }

    res.json({
      success: true,
      data: {
        featured: featured.rows,
        latest: latest.rows,
        popularLocations: popularLocations.rows,
        recentlyViewed,
      },
    });
  } catch (err) {
    next(err);
  }
});

router.get('/public', optionalAuth, async (req, res, next) => {
  try {
    const conditions: string[] = [];
    const params: any[] = [];
    const addParam = (val: unknown) => {
      params.push(val);
      return `$${params.length}`;
    };

    const q = req.query as Record<string, string | undefined>;
    if (q.state) conditions.push(`LOWER(v.state) = LOWER(${addParam(q.state)})`);
    if (q.city) conditions.push(`LOWER(v.city) = LOWER(${addParam(q.city)})`);
    if (q.locality) conditions.push(`LOWER(v.locality) ILIKE '%' || LOWER(${addParam(q.locality)}) || '%'`);
    if (q.areaName) conditions.push(`LOWER(COALESCE(v.area_name, '')) ILIKE '%' || LOWER(${addParam(q.areaName)}) || '%'`);
    if (q.pinCode) conditions.push(`v.pin_code = ${addParam(q.pinCode)}`);
    if (q.category) conditions.push(`v.category = ${addParam(q.category)}`);
    if (q.minBudget) conditions.push(`v.asking_price >= ${addParam(Number(q.minBudget))}`);
    if (q.maxBudget) conditions.push(`v.asking_price <= ${addParam(Number(q.maxBudget))}`);
    if (q.minPlotSize) conditions.push(`COALESCE(v.plot_size_sqft, 0) >= ${addParam(Number(q.minPlotSize))}`);
    if (q.maxPlotSize) conditions.push(`COALESCE(v.plot_size_sqft, 0) <= ${addParam(Number(q.maxPlotSize))}`);
    if (q.minBuiltUpArea) conditions.push(`COALESCE(v.built_up_area_sqft, 0) >= ${addParam(Number(q.minBuiltUpArea))}`);
    if (q.maxBuiltUpArea) conditions.push(`COALESCE(v.built_up_area_sqft, 0) <= ${addParam(Number(q.maxBuiltUpArea))}`);
    if (q.facingDirection) conditions.push(`v.facing_direction = ${addParam(q.facingDirection)}`);
    if (q.constructionStatus) conditions.push(`v.construction_status = ${addParam(q.constructionStatus)}`);
    if (q.isNegotiable !== undefined && q.isNegotiable !== '') {
      conditions.push(`v.is_negotiable = ${addParam(q.isNegotiable === 'true')}`);
    }
    if (q.featured === 'true') conditions.push(`v.is_featured = true`);
    if (q.q) {
      const pRef = addParam(q.q);
      conditions.push(
        `(v.title ILIKE '%' || ${pRef} || '%' OR v.city ILIKE '%' || ${pRef} || '%' OR v.locality ILIKE '%' || ${pRef} || '%' OR v.property_code ILIKE '%' || ${pRef} || '%')`
      );
    }

    const whereClause = conditions.length > 0 ? `WHERE ${conditions.join(' AND ')}` : '';
    let orderBy = 'v.is_featured DESC, v.created_at DESC';
    if (q.sort === 'price_asc') orderBy = 'v.asking_price ASC';
    else if (q.sort === 'price_desc') orderBy = 'v.asking_price DESC';
    else if (q.sort === 'latest') orderBy = 'v.created_at DESC';
    else if (q.sort === 'featured') orderBy = 'v.is_featured DESC, v.created_at DESC';

    const page = Math.max(1, Number(q.page || 1));
    const limit = Math.min(50, Math.max(1, Number(q.limit || 20)));
    const offset = (page - 1) * limit;

    const sql = `
      SELECT v.*,
             COALESCE(
               (SELECT json_agg(json_build_object('id', pi.id, 'image_url', pi.image_url, 'caption', pi.caption, 'is_primary', pi.is_primary) ORDER BY pi.sort_order)
                  FROM public.property_images pi WHERE pi.property_id = v.id),
               '[]'::json
             ) AS images
        FROM public.public_properties_view v
        ${whereClause}
        ORDER BY ${orderBy}
        LIMIT ${limit} OFFSET ${offset}
    `;

    const result = await query(sql, params);
    res.json({ success: true, data: result.rows, page, limit });
  } catch (err) {
    next(err);
  }
});

router.get('/public/:id', optionalAuth, async (req, res, next) => {
  try {
    const result = await query(
      `SELECT v.*,
              COALESCE(
                (SELECT json_agg(json_build_object('id', pi.id, 'image_url', pi.image_url, 'caption', pi.caption, 'is_primary', pi.is_primary) ORDER BY pi.sort_order)
                   FROM public.property_images pi WHERE pi.property_id = v.id),
                '[]'::json
              ) AS images,
              COALESCE(
                (SELECT json_agg(json_build_object('id', pd.id, 'document_type', pd.document_type, 'title', pd.title, 'file_url', pd.file_url))
                   FROM public.property_documents pd WHERE pd.property_id = v.id AND pd.visibility = 'public_approved'),
                '[]'::json
              ) AS public_documents
         FROM public.public_properties_view v
        WHERE v.id::text = $1 OR v.property_code = $1`,
      [req.params.id]
    );
    if (result.rowCount === 0) {
      throw new NotFoundError('Property not found or not currently available');
    }
    const property = result.rows[0];

    if (req.actor?.buyerId) {
      await query(
        `INSERT INTO public.recently_viewed (buyer_id, property_id, viewed_at)
         VALUES ($1, $2, now())
         ON CONFLICT (buyer_id, property_id) DO UPDATE SET viewed_at = now()`,
        [req.actor.buyerId, property.id]
      );
    }

    res.json({ success: true, data: property });
  } catch (err) {
    next(err);
  }
});

router.get('/compare', optionalAuth, async (req, res, next) => {
  try {
    const rawIds = String(req.query.ids || '')
      .split(',')
      .map((s) => s.trim())
      .filter(Boolean)
      .slice(0, 4);
    if (rawIds.length === 0) {
      return res.json({ success: true, data: [] });
    }
    const result = await query(
      `SELECT v.*,
              COALESCE(
                (SELECT json_agg(json_build_object('id', pi.id, 'image_url', pi.image_url, 'is_primary', pi.is_primary) ORDER BY pi.sort_order)
                   FROM public.property_images pi WHERE pi.property_id = v.id),
                '[]'::json
              ) AS images
         FROM public.public_properties_view v
        WHERE v.id = ANY($1::uuid[])`,
      [rawIds]
    );
    res.json({ success: true, data: result.rows });
  } catch (err) {
    next(err);
  }
});

// ============================================================================
// WISHLIST ENDPOINTS (BUYER)
// ============================================================================

router.get('/wishlist', authenticate, requireRoles('buyer'), async (req, res, next) => {
  try {
    const result = await query(
      `SELECT w.id AS wishlist_id, w.last_known_price, w.created_at AS saved_at,
              v.*,
              COALESCE(
                (SELECT json_agg(json_build_object('id', pi.id, 'image_url', pi.image_url, 'is_primary', pi.is_primary) ORDER BY pi.sort_order)
                   FROM public.property_images pi WHERE pi.property_id = v.id),
                '[]'::json
              ) AS images
         FROM public.wishlists w
         JOIN public.public_properties_view v ON v.id = w.property_id
        WHERE w.buyer_id = $1
        ORDER BY w.created_at DESC`,
      [req.actor!.buyerId]
    );
    res.json({ success: true, data: result.rows });
  } catch (err) {
    next(err);
  }
});

router.post('/wishlist/:propertyId', authenticate, requireRoles('buyer'), async (req, res, next) => {
  try {
    const propRes = await query(
      `SELECT id, asking_price FROM public.public_properties_view WHERE id = $1`,
      [req.params.propertyId]
    );
    if (propRes.rowCount === 0) throw new NotFoundError('Approved property not found');

    const result = await query(
      `INSERT INTO public.wishlists (buyer_id, property_id, last_known_price)
       VALUES ($1, $2, $3)
       ON CONFLICT (buyer_id, property_id) DO UPDATE SET last_known_price = EXCLUDED.last_known_price
       RETURNING *`,
      [req.actor!.buyerId, propRes.rows[0].id, propRes.rows[0].asking_price]
    );
    res.status(201).json({ success: true, data: result.rows[0] });
  } catch (err) {
    next(err);
  }
});

router.delete('/wishlist/:propertyId', authenticate, requireRoles('buyer'), async (req, res, next) => {
  try {
    await query(
      `DELETE FROM public.wishlists WHERE buyer_id = $1 AND property_id = $2`,
      [req.actor!.buyerId, req.params.propertyId]
    );
    res.json({ success: true, message: 'Removed from wishlist' });
  } catch (err) {
    next(err);
  }
});

// ============================================================================
// BROKER ASSIGNED PROPERTIES (RESTRICTED TO ASSIGNED ONLY)
// ============================================================================

router.get('/assigned', authenticate, requireRoles('broker'), async (req, res, next) => {
  try {
    const result = await query(
      `SELECT p.id, p.property_code, p.title, p.description, p.category, p.status,
              p.availability_status, p.state, p.city, p.locality, p.pin_code,
              p.approximate_location,
              EXISTS (
                SELECT 1 FROM public.site_visits sv
                 WHERE sv.property_id = p.id
                   AND sv.broker_id = $1
                   AND sv.exact_location_released = true
                   AND sv.status IN ('approved', 'rescheduled', 'confirmed', 'completed')
              ) AS exact_location_unlocked,
              CASE
                WHEN EXISTS (
                  SELECT 1 FROM public.site_visits sv
                   WHERE sv.property_id = p.id
                     AND sv.broker_id = $1
                     AND sv.exact_location_released = true
                     AND sv.status IN ('approved', 'rescheduled', 'confirmed', 'completed')
                )
                THEN p.exact_address ELSE NULL
              END AS exact_address,
              CASE
                WHEN EXISTS (
                  SELECT 1 FROM public.site_visits sv
                   WHERE sv.property_id = p.id
                     AND sv.broker_id = $1
                     AND sv.exact_location_released = true
                     AND sv.status IN ('approved', 'rescheduled', 'confirmed', 'completed')
                )
                THEN p.exact_plot_number ELSE NULL
              END AS exact_plot_number,
              CASE
                WHEN EXISTS (
                  SELECT 1 FROM public.site_visits sv
                   WHERE sv.property_id = p.id
                     AND sv.broker_id = $1
                     AND sv.exact_location_released = true
                     AND sv.status IN ('approved', 'rescheduled', 'confirmed', 'completed')
                )
                THEN p.latitude ELSE NULL
              END AS latitude,
              CASE
                WHEN EXISTS (
                  SELECT 1 FROM public.site_visits sv
                   WHERE sv.property_id = p.id
                     AND sv.broker_id = $1
                     AND sv.exact_location_released = true
                     AND sv.status IN ('approved', 'rescheduled', 'confirmed', 'completed')
                )
                THEN p.longitude ELSE NULL
              END AS longitude,
              p.plot_size_sqft, p.built_up_area_sqft, p.dimensions, p.facing_direction,
              p.road_width_ft, p.construction_status, p.amenities, p.nearby_facilities,
              p.public_display_price, p.broker_base_price, p.min_acceptable_price,
              p.max_negotiation_limit, p.owner_brokerage_amount, p.brokerage_treatment,
              p.is_negotiable, p.is_featured,
              (oag.id IS NOT NULL) AS can_view_owner_details, pa.can_view_documents, pa.assigned_at,
              oag.expires_at AS owner_grant_expires_at,
              CASE
                WHEN oag.id IS NOT NULL AND po.id IS NOT NULL
                THEN json_strip_nulls(json_build_object(
                  'full_name', CASE WHEN 'full_name' = ANY(oag.fields_allowed) THEN po.full_name ELSE NULL END,
                  'phone', CASE WHEN 'phone' = ANY(oag.fields_allowed) THEN po.phone ELSE NULL END,
                  'email', CASE WHEN 'email' = ANY(oag.fields_allowed) THEN po.email ELSE NULL END
                ))
                ELSE NULL
              END AS owner_details,
              cr.name AS commission_rule_name, cr.calculation_basis, cr.slabs,
              cr.direct_broker_share_pct, cr.level2_referrer_share_pct, cr.level3_referrer_share_pct,
              cr.company_reserve_pct, cr.gift_eligibility, cr.payment_conditions,
              COALESCE(
                (SELECT json_agg(json_build_object('id', pi.id, 'image_url', pi.image_url, 'is_primary', pi.is_primary) ORDER BY pi.sort_order)
                   FROM public.property_images pi WHERE pi.property_id = p.id),
                '[]'::json
              ) AS images
         FROM public.property_assignments pa
         JOIN public.properties p ON p.id = pa.property_id
         LEFT JOIN public.owner_access_grants oag
           ON oag.property_id = p.id
          AND oag.broker_id = $1
          AND oag.revoked_at IS NULL
          AND (oag.expires_at IS NULL OR oag.expires_at > now())
         LEFT JOIN public.property_owners po ON po.id = p.owner_id
         LEFT JOIN public.commission_rules cr ON cr.property_id = p.id AND cr.is_active = true
        WHERE pa.broker_id = $1 AND pa.is_active = true
        ORDER BY pa.assigned_at DESC`,
      [req.actor!.brokerId]
    );
    res.json({ success: true, data: result.rows });
  } catch (err) {
    next(err);
  }
});

router.get('/assigned/:id', authenticate, requireRoles('broker'), async (req, res, next) => {
  try {
    const result = await query(
      `SELECT p.id, p.property_code, p.title, p.description, p.category, p.status,
              p.availability_status, p.state, p.city, p.locality, p.pin_code,
              p.approximate_location,
              EXISTS (
                SELECT 1 FROM public.site_visits sv
                 WHERE sv.property_id = p.id
                   AND sv.broker_id = $1
                   AND sv.exact_location_released = true
                   AND sv.status IN ('approved', 'rescheduled', 'confirmed', 'completed')
              ) AS exact_location_unlocked,
              CASE
                WHEN EXISTS (
                  SELECT 1 FROM public.site_visits sv
                   WHERE sv.property_id = p.id
                     AND sv.broker_id = $1
                     AND sv.exact_location_released = true
                     AND sv.status IN ('approved', 'rescheduled', 'confirmed', 'completed')
                )
                THEN p.exact_address ELSE NULL
              END AS exact_address,
              CASE
                WHEN EXISTS (
                  SELECT 1 FROM public.site_visits sv
                   WHERE sv.property_id = p.id
                     AND sv.broker_id = $1
                     AND sv.exact_location_released = true
                     AND sv.status IN ('approved', 'rescheduled', 'confirmed', 'completed')
                )
                THEN p.exact_plot_number ELSE NULL
              END AS exact_plot_number,
              CASE
                WHEN EXISTS (
                  SELECT 1 FROM public.site_visits sv
                   WHERE sv.property_id = p.id
                     AND sv.broker_id = $1
                     AND sv.exact_location_released = true
                     AND sv.status IN ('approved', 'rescheduled', 'confirmed', 'completed')
                )
                THEN p.latitude ELSE NULL
              END AS latitude,
              CASE
                WHEN EXISTS (
                  SELECT 1 FROM public.site_visits sv
                   WHERE sv.property_id = p.id
                     AND sv.broker_id = $1
                     AND sv.exact_location_released = true
                     AND sv.status IN ('approved', 'rescheduled', 'confirmed', 'completed')
                )
                THEN p.longitude ELSE NULL
              END AS longitude,
              p.plot_size_sqft, p.built_up_area_sqft, p.dimensions, p.facing_direction,
              p.road_width_ft, p.construction_status, p.amenities, p.nearby_facilities,
              p.public_display_price, p.broker_base_price, p.min_acceptable_price,
              p.max_negotiation_limit, p.owner_brokerage_amount, p.brokerage_treatment, p.is_negotiable,
              (oag.id IS NOT NULL) AS can_view_owner_details, pa.can_view_documents, pa.assigned_at,
              oag.expires_at AS owner_grant_expires_at,
              CASE
                WHEN oag.id IS NOT NULL AND po.id IS NOT NULL
                THEN json_strip_nulls(json_build_object(
                  'full_name', CASE WHEN 'full_name' = ANY(oag.fields_allowed) THEN po.full_name ELSE NULL END,
                  'phone', CASE WHEN 'phone' = ANY(oag.fields_allowed) THEN po.phone ELSE NULL END,
                  'email', CASE WHEN 'email' = ANY(oag.fields_allowed) THEN po.email ELSE NULL END
                ))
                ELSE NULL
              END AS owner_details,
              cr.slabs, cr.calculation_basis, cr.direct_broker_share_pct,
              cr.level2_referrer_share_pct, cr.level3_referrer_share_pct, cr.company_reserve_pct,
              cr.gift_eligibility, cr.payment_conditions,
              CASE
                WHEN pa.can_view_documents THEN COALESCE(
                  (SELECT json_agg(json_build_object('id', pd.id, 'document_type', pd.document_type, 'title', pd.title, 'file_url', pd.file_url))
                     FROM public.property_documents pd
                    WHERE pd.property_id = p.id AND pd.visibility IN ('public_approved', 'broker_authorized')),
                  '[]'::json
                )
                ELSE '[]'::json
              END AS authorized_documents,
              COALESCE(
                (SELECT json_agg(json_build_object('id', pi.id, 'image_url', pi.image_url, 'is_primary', pi.is_primary) ORDER BY pi.sort_order)
                   FROM public.property_images pi WHERE pi.property_id = p.id),
                '[]'::json
              ) AS images
         FROM public.property_assignments pa
         JOIN public.properties p ON p.id = pa.property_id
         LEFT JOIN public.owner_access_grants oag
           ON oag.property_id = p.id
          AND oag.broker_id = $1
          AND oag.revoked_at IS NULL
          AND (oag.expires_at IS NULL OR oag.expires_at > now())
         LEFT JOIN public.property_owners po ON po.id = p.owner_id
         LEFT JOIN public.commission_rules cr ON cr.property_id = p.id AND cr.is_active = true
        WHERE pa.broker_id = $1 AND pa.is_active = true AND (p.id::text = $2 OR p.property_code = $2)`,
      [req.actor!.brokerId, req.params.id]
    );
    if (result.rowCount === 0) {
      throw new ForbiddenError('Property is not assigned to your broker account');
    }
    const prop = result.rows[0];
    if (prop.owner_details) {
      await writeAuditLog({
        actorUserId: req.actor!.userId,
        actorRole: req.actor!.role,
        action: 'OWNER_DETAILS_ACCESSED',
        entityType: 'properties',
        entityId: prop.id,
        newValues: { brokerId: req.actor!.brokerId },
      });
    }
    res.json({ success: true, data: prop });
  } catch (err) {
    next(err);
  }
});

// ============================================================================
// ADMIN PROPERTY & OWNER MANAGEMENT
// ============================================================================

router.get(
  '/admin/owners',
  authenticate,
  requireRoles('super_admin', 'property_manager'),
  async (_req, res, next) => {
    try {
      const result = await query(`SELECT * FROM public.property_owners ORDER BY created_at DESC`);
      res.json({ success: true, data: result.rows });
    } catch (err) {
      next(err);
    }
  }
);

router.post(
  '/admin/owners',
  authenticate,
  requireRoles('super_admin', 'property_manager'),
  validateBody(
    z.object({
      fullName: z.string().min(2),
      phone: z.string().min(8),
      alternatePhone: z.string().optional(),
      email: z.string().email().optional(),
      address: z.string().optional(),
      panNumber: z.string().optional(),
      notes: z.string().optional(),
    })
  ),
  async (req, res, next) => {
    try {
      const b = req.body;
      const result = await query(
        `INSERT INTO public.property_owners (full_name, phone, alternate_phone, email, address, pan_number, notes, created_by)
         VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
         RETURNING *`,
        [
          b.fullName,
          b.phone,
          b.alternatePhone || null,
          b.email || null,
          b.address || null,
          b.panNumber || null,
          b.notes || null,
          req.actor!.userId,
        ]
      );
      await writeAuditLog({
        actorUserId: req.actor!.userId,
        actorRole: req.actor!.role,
        action: 'OWNER_CREATED',
        entityType: 'property_owners',
        entityId: result.rows[0].id,
      });
      res.status(201).json({ success: true, data: result.rows[0] });
    } catch (err) {
      next(err);
    }
  }
);

router.get(
  '/admin',
  authenticate,
  requireRoles('super_admin', 'property_manager', 'finance_manager', 'broker_manager'),
  async (req, res, next) => {
    try {
      const status = req.query.status as string | undefined;
      const params: any[] = [];
      const where = status ? `WHERE p.status = $1` : '';
      if (status) params.push(status);

      const result = await query(
        `SELECT p.*,
                po.full_name AS owner_name, po.phone AS owner_phone, po.email AS owner_email,
                cr.id AS commission_rule_id, cr.name AS commission_rule_name,
                cr.slabs, cr.calculation_basis, cr.direct_broker_share_pct,
                cr.level2_referrer_share_pct, cr.level3_referrer_share_pct, cr.company_reserve_pct,
                COALESCE(
                  (SELECT json_agg(json_build_object('broker_id', pa.broker_id, 'broker_code', br.broker_code, 'full_name', up.full_name, 'can_view_owner_details', pa.can_view_owner_details))
                     FROM public.property_assignments pa
                     JOIN public.brokers br ON br.id = pa.broker_id
                     JOIN public.user_profiles up ON up.user_id = br.user_id
                    WHERE pa.property_id = p.id AND pa.is_active = true),
                  '[]'::json
                ) AS assigned_brokers,
                COALESCE(
                  (SELECT json_agg(json_build_object('id', pi.id, 'image_url', pi.image_url, 'is_primary', pi.is_primary) ORDER BY pi.sort_order)
                     FROM public.property_images pi WHERE pi.property_id = p.id),
                  '[]'::json
                ) AS images
           FROM public.properties p
           LEFT JOIN public.property_owners po ON po.id = p.owner_id
           LEFT JOIN public.commission_rules cr ON cr.property_id = p.id
          ${where}
          ORDER BY p.created_at DESC`,
        params
      );
      res.json({ success: true, data: result.rows });
    } catch (err) {
      next(err);
    }
  }
);

router.post(
  '/admin',
  authenticate,
  requireRoles('super_admin', 'property_manager'),
  validateBody(createPropertySchema),
  async (req, res, next) => {
    try {
      const b = req.body;
      const property = await withTransaction(async (client) => {
        const resProp = await client.query(
          `INSERT INTO public.properties (
             title, description, category, status, availability_status,
             state, city, locality, area_name, pin_code, approximate_location,
             exact_address, exact_plot_number, latitude, longitude,
             plot_size_sqft, built_up_area_sqft, dimensions, facing_direction, road_width_ft,
             construction_status, amenities, nearby_facilities,
             public_display_price, broker_base_price, min_acceptable_price, max_negotiation_limit,
             is_negotiable, is_featured, owner_id, show_owner_to_assigned_broker,
             owner_brokerage_amount, brokerage_treatment,
             verified_by, verified_at, created_by
           ) VALUES (
             $1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15,$16,$17,$18,$19,$20,
             $21,$22::jsonb,$23::jsonb,$24,$25,$26,$27,$28,$29,$30,$31,$32,$33,$34,$35,$36
           ) RETURNING *`,
          [
            b.title,
            b.description,
            b.category,
            b.status,
            b.availabilityStatus,
            b.state,
            b.city,
            b.locality,
            b.areaName || null,
            b.pinCode,
            b.approximateLocation,
            b.exactAddress || null,
            b.exactPlotNumber || null,
            b.latitude || null,
            b.longitude || null,
            b.plotSizeSqft || null,
            b.builtUpAreaSqft || null,
            b.dimensions || null,
            b.facingDirection || null,
            b.roadWidthFt || null,
            b.constructionStatus,
            JSON.stringify(b.amenities),
            JSON.stringify(b.nearbyFacilities),
            b.publicDisplayPrice,
            b.brokerBasePrice,
            b.minAcceptablePrice,
            b.maxNegotiationLimit,
            b.isNegotiable,
            b.isFeatured,
            b.ownerId || null,
            b.showOwnerToAssignedBroker,
            b.ownerBrokerageAmount,
            b.brokerageTreatment,
            ['approved', 'active'].includes(b.status) ? req.actor!.userId : null,
            ['approved', 'active'].includes(b.status) ? new Date() : null,
            req.actor!.userId,
          ]
        );
        await writeAuditLog(
          {
            actorUserId: req.actor!.userId,
            actorRole: req.actor!.role,
            action: 'PROPERTY_CREATED',
            entityType: 'properties',
            entityId: resProp.rows[0].id,
            newValues: { propertyCode: resProp.rows[0].property_code, status: b.status },
          },
          client
        );
        return resProp.rows[0];
      });
      res.status(201).json({ success: true, data: property });
    } catch (err) {
      next(err);
    }
  }
);

router.patch(
  '/admin/:id',
  authenticate,
  requireRoles('super_admin', 'property_manager'),
  async (req, res, next) => {
    try {
      const existing = await query(`SELECT * FROM public.properties WHERE id = $1`, [req.params.id]);
      if (existing.rowCount === 0) throw new NotFoundError('Property not found');
      const prev = existing.rows[0];
      const b = req.body;

      const updated = await withTransaction(async (client) => {
        const resProp = await client.query(
          `UPDATE public.properties
              SET title = COALESCE($2, title),
                  description = COALESCE($3, description),
                  category = COALESCE($4, category),
                  status = COALESCE($5, status),
                  availability_status = COALESCE($6, availability_status),
                  is_featured = COALESCE($7, is_featured),
                  is_negotiable = COALESCE($8, is_negotiable),
                  approximate_location = COALESCE($9, approximate_location),
                  exact_address = COALESCE($10, exact_address),
                  exact_plot_number = COALESCE($11, exact_plot_number),
                  verified_by = CASE WHEN $5 IN ('approved','active') AND verified_by IS NULL THEN $12 ELSE verified_by END,
                  verified_at = CASE WHEN $5 IN ('approved','active') AND verified_at IS NULL THEN now() ELSE verified_at END
            WHERE id = $1
            RETURNING *`,
          [
            req.params.id,
            b.title || null,
            b.description || null,
            b.category || null,
            b.status || null,
            b.availabilityStatus || null,
            b.isFeatured ?? null,
            b.isNegotiable ?? null,
            b.approximateLocation || null,
            b.exactAddress || null,
            b.exactPlotNumber || null,
            req.actor!.userId,
          ]
        );
        await writeAuditLog(
          {
            actorUserId: req.actor!.userId,
            actorRole: req.actor!.role,
            action: 'PROPERTY_UPDATED',
            entityType: 'properties',
            entityId: String(req.params.id),
            previousValues: { status: prev.status, availability_status: prev.availability_status },
            newValues: b,
          },
          client
        );
        return resProp.rows[0];
      });

      res.json({ success: true, data: updated });
    } catch (err) {
      next(err);
    }
  }
);

router.patch(
  '/admin/:id/pricing-commission',
  authenticate,
  requireRoles('super_admin', 'property_manager', 'finance_manager'),
  validateBody(pricingUpdateSchema),
  async (req, res, next) => {
    try {
      const b = req.body;
      if (b.commissionRule) {
        const sum =
          b.commissionRule.directBrokerSharePct +
          b.commissionRule.level2ReferrerSharePct +
          b.commissionRule.level3ReferrerSharePct +
          b.commissionRule.companyReservePct;
        if (sum > 100.001) {
          throw new BadRequestError('Total allocated shares (Direct + Level 1 Ref + Level 2 Ref + Admin) cannot exceed 100%');
        }
      }

      const result = await withTransaction(async (client) => {
        const prevPropRes = await client.query(`SELECT * FROM public.properties WHERE id = $1`, [req.params.id]);
        if (prevPropRes.rowCount === 0) throw new NotFoundError('Property not found');
        const prevProp = prevPropRes.rows[0];

        const prevRuleRes = await client.query(
          `SELECT * FROM public.commission_rules WHERE property_id = $1`,
          [req.params.id]
        );
        const prevRule = prevRuleRes.rows[0] || null;

        const updPropRes = await client.query(
          `UPDATE public.properties
              SET public_display_price = COALESCE($2, public_display_price),
                  broker_base_price = COALESCE($3, broker_base_price),
                  min_acceptable_price = COALESCE($4, min_acceptable_price),
                  max_negotiation_limit = COALESCE($5, max_negotiation_limit),
                  is_negotiable = COALESCE($6, is_negotiable),
                  owner_brokerage_amount = COALESCE($7, owner_brokerage_amount),
                  brokerage_treatment = COALESCE($8, brokerage_treatment)
            WHERE id = $1
            RETURNING *`,
          [
            req.params.id,
            b.publicDisplayPrice ?? null,
            b.brokerBasePrice ?? null,
            b.minAcceptablePrice ?? null,
            b.maxNegotiationLimit ?? null,
            b.isNegotiable ?? null,
            b.ownerBrokerageAmount ?? null,
            b.brokerageTreatment ?? null,
          ]
        );
        const newProp = updPropRes.rows[0];

        await client.query(
          `INSERT INTO public.price_commission_history (
             property_id, admin_user_id, field_changed, previous_value, new_value, reason
           ) VALUES ($1, $2, $3, $4::jsonb, $5::jsonb, $6)`,
          [
            req.params.id,
            req.actor!.userId,
            b.commissionRule ? 'pricing_and_commission' : 'pricing',
            JSON.stringify({
              publicDisplayPrice: prevProp.public_display_price,
              brokerBasePrice: prevProp.broker_base_price,
              minAcceptablePrice: prevProp.min_acceptable_price,
              commissionRule: prevRule,
            }),
            JSON.stringify({
              publicDisplayPrice: newProp.public_display_price,
              brokerBasePrice: newProp.broker_base_price,
              minAcceptablePrice: newProp.min_acceptable_price,
              commissionRule: b.commissionRule || prevRule,
            }),
            b.reason,
          ]
        );

        let updatedRule = prevRule;
        if (b.commissionRule) {
          const r = b.commissionRule;
          const ruleRes = await client.query(
            `INSERT INTO public.commission_rules (
               property_id, name, calculation_basis, slabs,
               direct_broker_share_pct, level2_referrer_share_pct, level3_referrer_share_pct,
               company_reserve_pct, tds_tax_pct, gift_eligibility, payment_conditions, created_by
             ) VALUES ($1,$2,$3,$4::jsonb,$5,$6,$7,$8,$9,$10::jsonb,$11,$12)
             ON CONFLICT (property_id) DO UPDATE SET
               name = EXCLUDED.name,
               calculation_basis = EXCLUDED.calculation_basis,
               slabs = EXCLUDED.slabs,
               direct_broker_share_pct = EXCLUDED.direct_broker_share_pct,
               level2_referrer_share_pct = EXCLUDED.level2_referrer_share_pct,
               level3_referrer_share_pct = EXCLUDED.level3_referrer_share_pct,
               company_reserve_pct = EXCLUDED.company_reserve_pct,
               tds_tax_pct = EXCLUDED.tds_tax_pct,
               gift_eligibility = EXCLUDED.gift_eligibility,
               payment_conditions = EXCLUDED.payment_conditions
             RETURNING *`,
            [
              req.params.id,
              r.name,
              r.calculationBasis,
              JSON.stringify(r.slabs),
              r.directBrokerSharePct,
              r.level2ReferrerSharePct,
              r.level3ReferrerSharePct,
              r.companyReservePct,
              r.tdsTaxPct,
              JSON.stringify(r.giftEligibility),
              r.paymentConditions || null,
              req.actor!.userId,
            ]
          );
          updatedRule = ruleRes.rows[0];
        }

        // Notify wishlisted buyers if public asking price changed
        if (
          b.publicDisplayPrice !== undefined &&
          Number(b.publicDisplayPrice) !== Number(prevProp.public_display_price)
        ) {
          const wishBuyers = await client.query(
            `SELECT bu.user_id FROM public.wishlists w JOIN public.buyers bu ON bu.id = w.buyer_id WHERE w.property_id = $1`,
            [req.params.id]
          );
          for (const wb of wishBuyers.rows) {
            await dispatchNotification(
              {
                userId: wb.user_id,
                recipientRole: 'buyer',
                title: 'Price Update on Saved Property',
                body: `${newProp.title} asking price updated to ₹${Number(newProp.public_display_price).toLocaleString('en-IN')}.`,
                eventType: 'property_price_changed',
                metadata: { propertyId: newProp.id, newPrice: newProp.public_display_price },
              },
              client
            );
          }
        }

        await writeAuditLog(
          {
            actorUserId: req.actor!.userId,
            actorRole: req.actor!.role,
            action: 'PRICE_COMMISSION_UPDATED',
            entityType: 'properties',
            entityId: String(req.params.id),
            previousValues: { public_display_price: prevProp.public_display_price, broker_base_price: prevProp.broker_base_price },
            newValues: { public_display_price: newProp.public_display_price, broker_base_price: newProp.broker_base_price },
            reason: b.reason,
          },
          client
        );

        return { property: newProp, commissionRule: updatedRule };
      });

      res.json({ success: true, data: result });
    } catch (err) {
      next(err);
    }
  }
);

router.get(
  '/admin/:id/price-history',
  authenticate,
  requireRoles('super_admin', 'property_manager', 'finance_manager'),
  async (req, res, next) => {
    try {
      const result = await query(
        `SELECT h.*, up.full_name AS admin_name
           FROM public.price_commission_history h
           LEFT JOIN public.user_profiles up ON up.user_id = h.admin_user_id
          WHERE h.property_id = $1
          ORDER BY h.changed_at DESC`,
        [req.params.id]
      );
      res.json({ success: true, data: result.rows });
    } catch (err) {
      next(err);
    }
  }
);

router.post(
  '/admin/:id/assign-broker',
  authenticate,
  requireRoles('super_admin', 'property_manager', 'broker_manager'),
  validateBody(
    z.object({
      brokerId: z.string().uuid(),
      canViewOwnerDetails: z.boolean().default(false),
      canViewDocuments: z.boolean().default(true),
      isActive: z.boolean().default(true),
    })
  ),
  async (req, res, next) => {
    try {
      const b = req.body;
      const brkRes = await query(
        `SELECT br.id, br.user_id, u.status, p.title AS prop_title
           FROM public.brokers br
           JOIN public.users u ON u.id = br.user_id
           JOIN public.properties p ON p.id = $2
          WHERE br.id = $1`,
        [b.brokerId, req.params.id]
      );
      if (brkRes.rowCount === 0) throw new NotFoundError('Broker or property not found');
      if (brkRes.rows[0].status !== 'active') {
        throw new BadRequestError('Cannot assign property to an inactive or unapproved broker');
      }

      const result = await query(
        `INSERT INTO public.property_assignments (
           property_id, broker_id, assigned_by, can_view_owner_details, can_view_documents, is_active, revoked_at
         ) VALUES ($1, $2, $3, $4, $5, $6, CASE WHEN $6 = false THEN now() ELSE NULL END)
         ON CONFLICT (property_id, broker_id) DO UPDATE SET
           can_view_owner_details = EXCLUDED.can_view_owner_details,
           can_view_documents = EXCLUDED.can_view_documents,
           is_active = EXCLUDED.is_active,
           revoked_at = EXCLUDED.revoked_at,
           assigned_by = EXCLUDED.assigned_by
         RETURNING *`,
        [req.params.id, b.brokerId, req.actor!.userId, b.canViewOwnerDetails, b.canViewDocuments, b.isActive]
      );

      if (b.isActive && b.canViewOwnerDetails) {
        await query(
          `INSERT INTO public.owner_access_grants (property_id, broker_id, granted_by, fields_allowed, reason)
           VALUES ($1, $2, $3, ARRAY['full_name','phone','email']::text[], 'Granted during broker assignment')
           ON CONFLICT (property_id, broker_id) WHERE revoked_at IS NULL
           DO UPDATE SET revoked_at = NULL, expires_at = NULL, granted_by = EXCLUDED.granted_by`,
          [req.params.id, b.brokerId, req.actor!.userId]
        );
      } else {
        await query(
          `UPDATE public.owner_access_grants
              SET revoked_at = now()
            WHERE property_id = $1 AND broker_id = $2 AND revoked_at IS NULL`,
          [req.params.id, b.brokerId]
        );
      }

      if (b.isActive) {
        await dispatchNotification({
          userId: brkRes.rows[0].user_id,
          recipientRole: 'broker',
          title: 'New Property Assigned',
          body: `You have been assigned to "${brkRes.rows[0].prop_title}".`,
          eventType: 'new_property_assignment',
          metadata: { propertyId: req.params.id },
        });
      }

      await writeAuditLog({
        actorUserId: req.actor!.userId,
        actorRole: req.actor!.role,
        action: 'PROPERTY_BROKER_ASSIGNED',
        entityType: 'property_assignments',
        entityId: result.rows[0].id,
        newValues: b,
      });

      res.json({ success: true, data: result.rows[0] });
    } catch (err) {
      next(err);
    }
  }
);

router.get(
  '/admin/:id/owner-grants',
  authenticate,
  requireRoles('super_admin', 'property_manager', 'broker_manager'),
  async (req, res, next) => {
    try {
      const result = await query(
        `SELECT g.*, br.broker_code, up.full_name AS broker_name, g_up.full_name AS granted_by_name
           FROM public.owner_access_grants g
           JOIN public.brokers br ON br.id = g.broker_id
           JOIN public.user_profiles up ON up.user_id = br.user_id
           LEFT JOIN public.user_profiles g_up ON g_up.user_id = g.granted_by
          WHERE g.property_id = $1
          ORDER BY g.created_at DESC`,
        [req.params.id]
      );
      res.json({ success: true, data: result.rows });
    } catch (err) {
      next(err);
    }
  }
);

router.post(
  '/admin/:id/owner-grants',
  authenticate,
  requireRoles('super_admin', 'property_manager', 'broker_manager'),
  validateBody(
    z.object({
      brokerId: z.string().uuid(),
      fieldsAllowed: z.array(z.enum(['full_name', 'phone', 'email'])).min(1).default(['full_name', 'phone']),
      expiresInHours: z.number().positive().max(8760).optional(),
      expiresAt: z.string().datetime().optional(),
      reason: z.string().optional(),
    })
  ),
  async (req, res, next) => {
    try {
      const b = req.body;
      const exp = b.expiresAt
        ? new Date(b.expiresAt)
        : b.expiresInHours
          ? new Date(Date.now() + b.expiresInHours * 3600 * 1000)
          : null;

      const grant = await withTransaction(async (client) => {
        await client.query(
          `UPDATE public.owner_access_grants SET revoked_at = now()
            WHERE property_id = $1 AND broker_id = $2 AND revoked_at IS NULL`,
          [req.params.id, b.brokerId]
        );
        const ins = await client.query(
          `INSERT INTO public.owner_access_grants (
             property_id, broker_id, granted_by, fields_allowed, expires_at, reason
           ) VALUES ($1,$2,$3,$4,$5,$6) RETURNING *`,
          [req.params.id, b.brokerId, req.actor!.userId, b.fieldsAllowed, exp, b.reason || 'Admin explicit owner access grant']
        );
        await client.query(
          `UPDATE public.property_assignments SET can_view_owner_details = true
            WHERE property_id = $1 AND broker_id = $2`,
          [req.params.id, b.brokerId]
        );
        await writeAuditLog(
          {
            actorUserId: req.actor!.userId,
            actorRole: req.actor!.role,
            action: 'OWNER_ACCESS_GRANTED',
            entityType: 'owner_access_grants',
            entityId: ins.rows[0].id,
            newValues: { propertyId: req.params.id, brokerId: b.brokerId, fieldsAllowed: b.fieldsAllowed, expiresAt: exp },
            reason: b.reason || null,
          },
          client
        );
        return ins.rows[0];
      });
      res.status(201).json({ success: true, data: grant });
    } catch (err) {
      next(err);
    }
  }
);

router.post(
  '/admin/:id/owner-grants/:grantId/revoke',
  authenticate,
  requireRoles('super_admin', 'property_manager', 'broker_manager'),
  async (req, res, next) => {
    try {
      const revoked = await withTransaction(async (client) => {
        const resG = await client.query(
          `UPDATE public.owner_access_grants
              SET revoked_at = now()
            WHERE id = $1 AND property_id = $2 AND revoked_at IS NULL
            RETURNING *`,
          [req.params.grantId, req.params.id]
        );
        if (resG.rowCount === 0) throw new NotFoundError('Active owner access grant not found');
        const g = resG.rows[0];

        await client.query(
          `UPDATE public.property_assignments SET can_view_owner_details = false
            WHERE property_id = $1 AND broker_id = $2`,
          [req.params.id, g.broker_id]
        );

        await writeAuditLog(
          {
            actorUserId: req.actor!.userId,
            actorRole: req.actor!.role,
            action: 'OWNER_ACCESS_REVOKED',
            entityType: 'owner_access_grants',
            entityId: g.id,
            newValues: { propertyId: req.params.id, brokerId: g.broker_id },
          },
          client
        );
        return g;
      });
      res.json({ success: true, data: revoked });
    } catch (err) {
      next(err);
    }
  }
);

router.post(
  '/admin/:id/images',
  authenticate,
  requireRoles('super_admin', 'property_manager'),
  upload.single('image'),
  async (req, res, next) => {
    try {
      let imageUrl = req.body.imageUrl as string | undefined;
      let storagePath: string | null = null;
      if (req.file) {
        const stored = await storeFile({
          bucket: 'property-images',
          fileName: req.file.originalname,
          mimeType: req.file.mimetype,
          buffer: req.file.buffer,
        });
        imageUrl = stored.publicUrl;
        storagePath = stored.storagePath;
      }
      if (!imageUrl) throw new BadRequestError('Provide an image file or imageUrl');

      const result = await query(
        `INSERT INTO public.property_images (property_id, image_url, storage_path, caption, is_primary, sort_order)
         VALUES ($1, $2, $3, $4, $5, $6) RETURNING *`,
        [
          req.params.id,
          imageUrl,
          storagePath,
          req.body.caption || null,
          req.body.isPrimary === 'true' || req.body.isPrimary === true,
          Number(req.body.sortOrder || 0),
        ]
      );
      res.status(201).json({ success: true, data: result.rows[0] });
    } catch (err) {
      next(err);
    }
  }
);

router.post(
  '/admin/:id/documents',
  authenticate,
  requireRoles('super_admin', 'property_manager'),
  upload.single('document'),
  async (req, res, next) => {
    try {
      let fileUrl = req.body.fileUrl as string | undefined;
      let storagePath: string | null = null;
      if (req.file) {
        const stored = await storeFile({
          bucket: 'property-documents',
          fileName: req.file.originalname,
          mimeType: req.file.mimetype,
          buffer: req.file.buffer,
        });
        fileUrl = stored.publicUrl;
        storagePath = stored.storagePath;
      }
      if (!fileUrl) throw new BadRequestError('Provide a document file or fileUrl');

      const visibility = req.body.visibility || 'admin_only';
      const result = await query(
        `INSERT INTO public.property_documents (property_id, document_type, title, file_url, storage_path, visibility, uploaded_by)
         VALUES ($1, $2, $3, $4, $5, $6, $7) RETURNING *`,
        [
          req.params.id,
          req.body.documentType || 'legal_approval',
          req.body.title || 'Property Document',
          fileUrl,
          storagePath,
          visibility,
          req.actor!.userId,
        ]
      );
      res.status(201).json({ success: true, data: result.rows[0] });
    } catch (err) {
      next(err);
    }
  }
);

router.delete(
  '/admin/:id',
  authenticate,
  requireRoles('super_admin', 'property_manager'),
  async (req, res, next) => {
    try {
      const result = await query(
        `UPDATE public.properties SET status = 'inactive' WHERE id = $1 RETURNING id, status`,
        [req.params.id]
      );
      if (result.rowCount === 0) throw new NotFoundError('Property not found');
      await writeAuditLog({
        actorUserId: req.actor!.userId,
        actorRole: req.actor!.role,
        action: 'PROPERTY_ARCHIVED',
        entityType: 'properties',
        entityId: String(req.params.id),
      });
      res.json({ success: true, data: result.rows[0] });
    } catch (err) {
      next(err);
    }
  }
);

export default router;
