import { Router } from 'express';
import multer from 'multer';
import { z } from 'zod';
import { query, withTransaction } from '../../db/pool';
import { authenticate, requireRoles } from '../../middleware/auth';
import { validateBody } from '../../middleware/validate';
import { writeAuditLog } from '../../middleware/audit';
import { BadRequestError, ForbiddenError, NotFoundError } from '../../utils/errors';
import { maskDocumentNumber } from '../../utils/crypto';
import { readStoredFile, storeFile } from '../../utils/storage';
import { dispatchNotification } from '../notifications/notifications.service';

const router = Router();
const upload = multer({ storage: multer.memoryStorage(), limits: { fileSize: 10 * 1024 * 1024 } });

// Buyers & Brokers upload their own KYC (encrypted at rest; never exposed to ordinary brokers)
router.post(
  '/submit',
  authenticate,
  requireRoles('buyer', 'broker'),
  upload.single('document'),
  async (req, res, next) => {
    try {
      const schema = z.object({
        documentType: z.enum([
          'pan_card',
          'identity_proof',
          'address_proof',
          'financial_eligibility',
          'rera_certificate',
          'other',
        ]),
        documentNumber: z.string().min(4).max(32).optional(),
        consentAccepted: z.union([z.literal('true'), z.literal(true)]),
        purpose: z.string().min(5),
        retentionDays: z.coerce.number().int().min(30).max(3650).default(1825),
      });

      const parsed = schema.safeParse(req.body);
      if (!parsed.success) {
        throw new BadRequestError('Invalid KYC submission or missing explicit user consent', parsed.error.flatten());
      }
      if (!req.file && !req.body.simulatedContent) {
        throw new BadRequestError('KYC document file is required');
      }

      const fileBuf = req.file ? req.file.buffer : Buffer.from(String(req.body.simulatedContent));
      const fileName = req.file ? req.file.originalname : `${parsed.data.documentType}.txt`;
      const mimeType = req.file ? req.file.mimetype : 'text/plain';

      const stored = await storeFile({
        bucket: 'kyc-documents',
        fileName,
        mimeType,
        buffer: fileBuf,
        encrypt: true,
      });

      const retentionUntil = new Date(Date.now() + parsed.data.retentionDays * 24 * 60 * 60 * 1000);
      const masked = maskDocumentNumber(parsed.data.documentNumber);

      const doc = await withTransaction(async (client) => {
        const ins = await client.query(
          `INSERT INTO public.kyc_documents (
             user_id, user_role, document_type, document_number_masked,
             encrypted_storage_path, encryption_key_id, consent_accepted, consent_accepted_at,
             purpose, retention_until, verification_status
           ) VALUES ($1, $2, $3, $4, $5, 'aes-256-gcm-v1', true, now(), $6, $7, 'pending')
           RETURNING id, user_id, user_role, document_type, document_number_masked, purpose, retention_until, verification_status, created_at`,
          [
            req.actor!.userId,
            req.actor!.role,
            parsed.data.documentType,
            masked,
            stored.storagePath,
            parsed.data.purpose,
            retentionUntil,
          ]
        );

        if (req.actor!.role === 'buyer') {
          await client.query(`UPDATE public.buyers SET kyc_status = 'pending' WHERE user_id = $1`, [req.actor!.userId]);
        } else {
          await client.query(`UPDATE public.brokers SET kyc_status = 'pending' WHERE user_id = $1`, [req.actor!.userId]);
        }

        await client.query(
          `INSERT INTO public.consents (user_id, purpose, policy_version)
           VALUES ($1, $2, '2025.1')`,
          [req.actor!.userId, `kyc_${parsed.data.documentType}`]
        );

        await writeAuditLog(
          {
            actorUserId: req.actor!.userId,
            actorRole: req.actor!.role,
            action: 'KYC_SUBMITTED',
            entityType: 'kyc_documents',
            entityId: ins.rows[0].id,
            newValues: { documentType: parsed.data.documentType, purpose: parsed.data.purpose },
          },
          client
        );

        return ins.rows[0];
      });

      res.status(201).json({ success: true, data: doc });
    } catch (err) {
      next(err);
    }
  }
);

router.get('/my', authenticate, requireRoles('buyer', 'broker'), async (req, res, next) => {
  try {
    const result = await query(
      `SELECT id, document_type, document_number_masked, consent_accepted, consent_accepted_at,
              purpose, retention_until, verification_status, rejection_reason, created_at
         FROM public.kyc_documents
        WHERE user_id = $1
        ORDER BY created_at DESC`,
      [req.actor!.userId]
    );
    res.json({ success: true, data: result.rows });
  } catch (err) {
    next(err);
  }
});

// STRICT COMPLIANCE ACCESS: Ordinary brokers and property_managers CANNOT view KYC documents
router.get(
  '/admin',
  authenticate,
  requireRoles('super_admin', 'broker_manager', 'finance_manager'),
  async (req, res, next) => {
    try {
      const status = req.query.status as string | undefined;
      const params: any[] = [];
      const where = status ? `WHERE k.verification_status = $1` : '';
      if (status) params.push(status);

      const result = await query(
        `SELECT k.id, k.user_id, k.user_role, k.document_type, k.document_number_masked,
                k.consent_accepted, k.purpose, k.retention_until, k.verification_status,
                k.rejection_reason, k.reviewed_at, k.created_at,
                up.full_name, u.phone, u.email
           FROM public.kyc_documents k
           JOIN public.users u ON u.id = k.user_id
           JOIN public.user_profiles up ON up.user_id = k.user_id
          ${where}
          ORDER BY k.created_at DESC`,
        params
      );
      res.json({ success: true, data: result.rows });
    } catch (err) {
      next(err);
    }
  }
);

router.get(
  '/:id/download',
  authenticate,
  async (req, res, next) => {
    try {
      const docRes = await query(`SELECT * FROM public.kyc_documents WHERE id = $1`, [req.params.id]);
      if (docRes.rowCount === 0) throw new NotFoundError('KYC document not found');
      const doc = docRes.rows[0];

      const isAuthorizedComplianceAdmin = ['super_admin', 'broker_manager', 'finance_manager'].includes(
        req.actor!.role
      );
      const isOwner = doc.user_id === req.actor!.userId;
      if (!isOwner && !isAuthorizedComplianceAdmin) {
        throw new ForbiddenError('KYC documents are strictly restricted and cannot be accessed');
      }

      const fileName = doc.encrypted_storage_path.split('/').pop()!;
      const decrypted = await readStoredFile({
        bucket: 'kyc-documents',
        fileName,
        encrypted: true,
      });

      await writeAuditLog({
        actorUserId: req.actor!.userId,
        actorRole: req.actor!.role,
        action: 'KYC_DOCUMENT_ACCESSED',
        entityType: 'kyc_documents',
        entityId: doc.id,
      });

      res.setHeader('Content-Type', 'application/octet-stream');
      res.setHeader('Content-Disposition', `attachment; filename="kyc-${doc.document_type}-${doc.id}"`);
      res.send(decrypted);
    } catch (err) {
      next(err);
    }
  }
);

router.patch(
  '/admin/:id/review',
  authenticate,
  requireRoles('super_admin', 'broker_manager', 'finance_manager'),
  validateBody(
    z.object({
      status: z.enum(['verified', 'rejected']),
      rejectionReason: z.string().optional(),
    })
  ),
  async (req, res, next) => {
    try {
      const updated = await withTransaction(async (client) => {
        const resDoc = await client.query(
          `UPDATE public.kyc_documents
              SET verification_status = $2,
                  rejection_reason = $3,
                  reviewed_by = $4,
                  reviewed_at = now()
            WHERE id = $1
            RETURNING *`,
          [req.params.id, req.body.status, req.body.rejectionReason || null, req.actor!.userId]
        );
        if (resDoc.rowCount === 0) throw new NotFoundError('KYC document not found');
        const doc = resDoc.rows[0];

        if (doc.user_role === 'buyer') {
          await client.query(`UPDATE public.buyers SET kyc_status = $2 WHERE user_id = $1`, [
            doc.user_id,
            req.body.status,
          ]);
        } else {
          await client.query(`UPDATE public.brokers SET kyc_status = $2 WHERE user_id = $1`, [
            doc.user_id,
            req.body.status,
          ]);
        }

        await dispatchNotification(
          {
            userId: doc.user_id,
            recipientRole: doc.user_role,
            title: `KYC ${req.body.status === 'verified' ? 'Verified' : 'Update'}`,
            body:
              req.body.status === 'verified'
                ? `Your ${doc.document_type.replace(/_/g, ' ')} has been verified.`
                : `Your ${doc.document_type.replace(/_/g, ' ')} was rejected: ${req.body.rejectionReason || 'Please re-upload'}.`,
            eventType: 'kyc_reviewed',
            metadata: { kycId: doc.id, status: req.body.status },
          },
          client
        );

        await writeAuditLog(
          {
            actorUserId: req.actor!.userId,
            actorRole: req.actor!.role,
            action: 'KYC_REVIEWED',
            entityType: 'kyc_documents',
            entityId: doc.id,
            newValues: { status: req.body.status, reason: req.body.rejectionReason },
          },
          client
        );

        return doc;
      });
      res.json({ success: true, data: updated });
    } catch (err) {
      next(err);
    }
  }
);

export default router;
