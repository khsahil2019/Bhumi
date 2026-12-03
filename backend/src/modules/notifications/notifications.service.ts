import { PoolClient } from 'pg';
import { query } from '../../db/pool';
import { logger } from '../../utils/logger';

export interface NotificationInput {
  userId: string;
  recipientRole?: string;
  title: string;
  body: string;
  eventType: string;
  channels?: Array<'in_app' | 'push' | 'whatsapp' | 'email' | 'sms'>;
  metadata?: Record<string, unknown>;
}

export async function dispatchNotification(
  input: NotificationInput,
  client?: PoolClient
): Promise<void> {
  const runner = client ? client.query.bind(client) : query;
  const channels = input.channels || ['in_app', 'push'];

  for (const channel of channels) {
    await runner(
      `INSERT INTO public.notifications (
         user_id, recipient_role, channel, title, body, event_type, metadata, delivery_status
       ) VALUES ($1, $2, $3, $4, $5, $6, $7::jsonb, 'sent')`,
      [
        input.userId,
        input.recipientRole || null,
        channel,
        input.title,
        input.body,
        input.eventType,
        JSON.stringify(input.metadata || {}),
      ]
    );
  }

  logger.info('Notification dispatched', {
    userId: input.userId,
    eventType: input.eventType,
    channels,
  });
}

export async function notifyAllAdmins(
  params: { title: string; body: string; eventType: string; metadata?: Record<string, unknown> },
  client?: PoolClient
): Promise<void> {
  const runner = client ? client.query.bind(client) : query;
  const admins = await runner(
    `SELECT id, role FROM public.users
      WHERE role IN ('super_admin', 'property_manager', 'finance_manager', 'broker_manager')
        AND status = 'active'`
  );
  for (const admin of admins.rows) {
    await dispatchNotification(
      {
        userId: admin.id,
        recipientRole: admin.role,
        title: params.title,
        body: params.body,
        eventType: params.eventType,
        channels: ['in_app'],
        metadata: params.metadata,
      },
      client
    );
  }
}
