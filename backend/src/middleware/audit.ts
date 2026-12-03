import { PoolClient } from 'pg';
import { query } from '../db/pool';

export interface AuditEntry {
  actorUserId?: string | null;
  actorRole?: string | null;
  action: string;
  entityType: string;
  entityId?: string | null;
  previousValues?: unknown;
  newValues?: unknown;
  reason?: string | null;
  ipAddress?: string | null;
  userAgent?: string | null;
}

export async function writeAuditLog(entry: AuditEntry, client?: PoolClient): Promise<void> {
  const runner = client ? client.query.bind(client) : query;
  await runner(
    `INSERT INTO public.audit_logs (
       actor_user_id, actor_role, action, entity_type, entity_id,
       previous_values, new_values, reason, ip_address, user_agent
     ) VALUES ($1, $2, $3, $4, $5, $6::jsonb, $7::jsonb, $8, $9, $10)`,
    [
      entry.actorUserId || null,
      entry.actorRole || null,
      entry.action,
      entry.entityType,
      entry.entityId || null,
      entry.previousValues !== undefined ? JSON.stringify(entry.previousValues) : null,
      entry.newValues !== undefined ? JSON.stringify(entry.newValues) : null,
      entry.reason || null,
      entry.ipAddress || null,
      entry.userAgent || null,
    ]
  );
}
