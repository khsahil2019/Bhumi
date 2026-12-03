import { NextFunction, Request, Response } from 'express';
import jwt from 'jsonwebtoken';
import { env } from '../config/env';
import { query } from '../db/pool';
import { ForbiddenError, UnauthorizedError } from '../utils/errors';

export type UserRole =
  | 'super_admin'
  | 'property_manager'
  | 'finance_manager'
  | 'broker_manager'
  | 'broker'
  | 'buyer';

export const ADMIN_ROLES: UserRole[] = [
  'super_admin',
  'property_manager',
  'finance_manager',
  'broker_manager',
];

export interface AuthActor {
  userId: string;
  role: UserRole;
  status: string;
  email: string | null;
  phone: string | null;
  fullName: string;
  mustChangePassword: boolean;
  buyerId?: string;
  brokerId?: string;
  adminGroup?: string;
}

declare global {
  namespace Express {
    interface Request {
      actor?: AuthActor;
    }
  }
}

interface JwtPayload {
  sub: string;
  role: UserRole;
  type: 'access' | '2fa_pending';
}

async function loadActor(userId: string): Promise<AuthActor | null> {
  const res = await query(
    `SELECT u.id, u.email, u.phone, u.role, u.status, u.must_change_password,
            up.full_name,
            b.id AS buyer_id,
            br.id AS broker_id,
            au.permission_group AS admin_group
       FROM public.users u
       LEFT JOIN public.user_profiles up ON up.user_id = u.id
       LEFT JOIN public.buyers b ON b.user_id = u.id
       LEFT JOIN public.brokers br ON br.user_id = u.id
       LEFT JOIN public.admin_users au ON au.user_id = u.id
      WHERE u.id = $1`,
    [userId]
  );
  if (res.rowCount === 0) return null;
  const row = res.rows[0];
  return {
    userId: row.id,
    role: row.role,
    status: row.status,
    email: row.email,
    phone: row.phone,
    fullName: row.full_name || 'User',
    mustChangePassword: row.must_change_password,
    buyerId: row.buyer_id || undefined,
    brokerId: row.broker_id || undefined,
    adminGroup: row.admin_group || undefined,
  };
}

export async function authenticate(req: Request, _res: Response, next: NextFunction) {
  try {
    const authHeader = req.headers.authorization;
    if (!authHeader || !authHeader.startsWith('Bearer ')) {
      throw new UnauthorizedError('Missing or invalid Authorization header');
    }
    const token = authHeader.slice(7).trim();
    const decoded = jwt.verify(token, env.jwtAccessSecret) as JwtPayload;
    if (decoded.type !== 'access') {
      throw new UnauthorizedError('Two-factor authentication verification required');
    }
    const actor = await loadActor(decoded.sub);
    if (!actor) {
      throw new UnauthorizedError('Account no longer exists');
    }
    if (actor.status !== 'active') {
      throw new ForbiddenError(`Account is ${actor.status}. Access denied.`);
    }
    req.actor = actor;
    next();
  } catch (err) {
    if (err instanceof UnauthorizedError || err instanceof ForbiddenError) {
      return next(err);
    }
    return next(new UnauthorizedError('Invalid or expired access token'));
  }
}

export async function optionalAuth(req: Request, _res: Response, next: NextFunction) {
  const authHeader = req.headers.authorization;
  if (!authHeader || !authHeader.startsWith('Bearer ')) {
    return next();
  }
  try {
    const token = authHeader.slice(7).trim();
    const decoded = jwt.verify(token, env.jwtAccessSecret) as JwtPayload;
    if (decoded.type === 'access') {
      const actor = await loadActor(decoded.sub);
      if (actor && actor.status === 'active') {
        req.actor = actor;
      }
    }
  } catch {
    // Ignore invalid optional token for public browsing
  }
  next();
}

export function requireRoles(...allowedRoles: UserRole[]) {
  return (req: Request, _res: Response, next: NextFunction) => {
    if (!req.actor) {
      return next(new UnauthorizedError());
    }
    if (!allowedRoles.includes(req.actor.role)) {
      return next(new ForbiddenError('Insufficient role permissions'));
    }
    if (req.actor.role === 'broker' && req.actor.mustChangePassword) {
      return next(
        new ForbiddenError('Temporary password must be changed before accessing broker resources')
      );
    }
    next();
  };
}

export function requireAnyAdmin(req: Request, _res: Response, next: NextFunction) {
  if (!req.actor) {
    return next(new UnauthorizedError());
  }
  if (!ADMIN_ROLES.includes(req.actor.role)) {
    return next(new ForbiddenError('Admin privileges required'));
  }
  next();
}
