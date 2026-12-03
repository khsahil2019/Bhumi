import { Router } from 'express';
import { z } from 'zod';
import { query } from '../../db/pool';
import { authenticate, requireAnyAdmin } from '../../middleware/auth';
import { validateBody } from '../../middleware/validate';
import { NotFoundError } from '../../utils/errors';

const router = Router();
router.use(authenticate);

router.post(
  '/',
  validateBody(
    z.object({
      category: z.string().default('general'),
      subject: z.string().min(3).max(200),
      description: z.string().min(5),
      priority: z.enum(['low', 'medium', 'high', 'urgent']).default('medium'),
    })
  ),
  async (req, res, next) => {
    try {
      const b = req.body;
      const result = await query(
        `INSERT INTO public.support_tickets (user_id, category, subject, description, priority)
         VALUES ($1, $2, $3, $4, $5) RETURNING *`,
        [req.actor!.userId, b.category, b.subject, b.description, b.priority]
      );
      res.status(201).json({ success: true, data: result.rows[0] });
    } catch (err) {
      next(err);
    }
  }
);

router.get('/my', async (req, res, next) => {
  try {
    const result = await query(
      `SELECT * FROM public.support_tickets WHERE user_id = $1 ORDER BY created_at DESC`,
      [req.actor!.userId]
    );
    res.json({ success: true, data: result.rows });
  } catch (err) {
    next(err);
  }
});

router.get('/admin', requireAnyAdmin, async (_req, res, next) => {
  try {
    const result = await query(
      `SELECT st.*, up.full_name AS user_name, u.role AS user_role
         FROM public.support_tickets st
         JOIN public.users u ON u.id = st.user_id
         JOIN public.user_profiles up ON up.user_id = st.user_id
        ORDER BY st.created_at DESC`
    );
    res.json({ success: true, data: result.rows });
  } catch (err) {
    next(err);
  }
});

router.patch(
  '/admin/:id',
  requireAnyAdmin,
  validateBody(
    z.object({
      status: z.enum(['open', 'in_progress', 'resolved', 'closed']),
      resolutionNotes: z.string().optional(),
    })
  ),
  async (req, res, next) => {
    try {
      const result = await query(
        `UPDATE public.support_tickets
            SET status = $2,
                resolution_notes = COALESCE($3, resolution_notes),
                assigned_to = $4,
                resolved_at = CASE WHEN $2 IN ('resolved', 'closed') THEN now() ELSE resolved_at END
          WHERE id = $1
          RETURNING *`,
        [req.params.id, req.body.status, req.body.resolutionNotes || null, req.actor!.userId]
      );
      if (result.rowCount === 0) throw new NotFoundError('Support ticket not found');
      res.json({ success: true, data: result.rows[0] });
    } catch (err) {
      next(err);
    }
  }
);

export default router;
