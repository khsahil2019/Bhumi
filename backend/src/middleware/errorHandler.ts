import { NextFunction, Request, Response } from 'express';
import { AppError } from '../utils/errors';
import { logger } from '../utils/logger';

export function errorHandler(err: any, req: Request, res: Response, _next: NextFunction) {
  if (err instanceof AppError) {
    return res.status(err.statusCode).json({
      success: false,
      error: {
        code: err.code,
        message: err.message,
        details: err.details,
      },
    });
  }

  // PostgreSQL specific error codes
  if (err?.code === '23505') {
    return res.status(409).json({
      success: false,
      error: {
        code: 'DUPLICATE_CONFLICT',
        message: 'A record with this unique identifier or active state already exists',
        detail: err.detail,
      },
    });
  }
  if (err?.code === '23503') {
    return res.status(400).json({
      success: false,
      error: {
        code: 'FOREIGN_KEY_VIOLATION',
        message: 'Referenced record does not exist',
        detail: err.detail,
      },
    });
  }
  if (err?.code === '23514' || err?.code === 'P0001') {
    return res.status(400).json({
      success: false,
      error: {
        code: 'CONSTRAINT_VIOLATION',
        message: err.message || 'Database constraint violated',
      },
    });
  }

  logger.error('Unhandled server error', {
    path: req.path,
    method: req.method,
    message: err?.message,
    stack: err?.stack,
  });

  return res.status(500).json({
    success: false,
    error: {
      code: 'INTERNAL_SERVER_ERROR',
      message: 'An unexpected error occurred',
    },
  });
}
