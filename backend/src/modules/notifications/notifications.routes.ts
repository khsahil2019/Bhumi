import { Router } from 'express';
import { query } from '../../db/pool';
import { authenticate } from '../../middleware/auth';
import { NotFoundError } from '../../utils/errors';

const router = Router();

router.use(authenticate);

router.get('/', async (req, res, next) => {
  try {
    const unreadOnly = req.query.unreadOnly === 'true';
    const result = await query(
      `SELECT id, channel, title, body, event_type, metadata, is_read, read_at, created_at
         FROM public.notifications
        WHERE user_id = $1
          ${unreadOnly ? 'AND is_read = false' : ''}
        ORDER BY created_at DESC
        LIMIT 100`,
      [req.actor!.userId]
    );
    const unreadCount = await query(
      `SELECT COUNT(*)::int AS count FROM public.notifications WHERE user_id = $1 AND is_read = false`,
      [req.actor!.userId]
    );
    res.json({
      success: true,
      data: result.rows,
      unreadCount: unreadCount.rows[0].count,
    });
  } catch (err) {
    next(err);
  }
});

router.patch('/:id/read', async (req, res, next) => {
  try {
    const result = await query(
      `UPDATE public.notifications
          SET is_read = true, read_at = now()
        WHERE id = $1 AND user_id = $2
        RETURNING id, is_read, read_at`,
      [req.params.id, req.actor!.userId]
    );
    if (result.rowCount === 0) {
      throw new NotFoundError('Notification not found');
    }
    res.json({ success: true, data: result.rows[0] });
  } catch (err) {
    next(err);
  }
});

router.post('/read-all', async (req, res, next) => {
  try {
    await query(
      `UPDATE public.notifications
          SET is_read = true, read_at = now()
        WHERE user_id = $1 AND is_read = false`,
      [req.actor!.userId]
    );
    res.json({ success: true, message: 'All notifications marked as read' });
  } catch (err) {
    next(err);
  }
});

export default router;
