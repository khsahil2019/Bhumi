import express from 'express';
import cors from 'cors';
import helmet from 'helmet';
import morgan from 'morgan';
import rateLimit from 'express-rate-limit';
import path from 'path';
import { env } from './config/env';
import { errorHandler } from './middleware/errorHandler';
import authRoutes from './modules/auth/auth.routes';
import propertiesRoutes from './modules/properties/properties.routes';
import leadsRoutes from './modules/leads/leads.routes';
import kycRoutes from './modules/kyc/kyc.routes';
import bookingsRoutes from './modules/bookings/bookings.routes';
import commissionsRoutes from './modules/commissions/commissions.routes';
import brokersRoutes from './modules/brokers/brokers.routes';
import notificationsRoutes from './modules/notifications/notifications.routes';
import reportsRoutes from './modules/reports/reports.routes';
import adminRoutes from './modules/admin/admin.routes';
import supportRoutes from './modules/support/support.routes';

export function createApp() {
  const app = express();
  app.set('trust proxy', 1);

  app.use(
    helmet({
      contentSecurityPolicy: false, // Allow Bootstrap CDN & modular dashboard assets cleanly
    })
  );
  app.use(
    cors({
      origin: env.corsOrigins.includes('*') ? true : env.corsOrigins,
      credentials: true,
    })
  );
  app.use(express.json({ limit: '10mb' }));
  app.use(express.urlencoded({ extended: true }));
  if (env.nodeEnv !== 'test') {
    app.use(morgan('combined'));
  }

  // Rate limiting on authentication and general API
  const authLimiter = rateLimit({
    windowMs: 15 * 60 * 1000,
    max: 100,
    standardHeaders: true,
    legacyHeaders: false,
  });
  const apiLimiter = rateLimit({
    windowMs: 1 * 60 * 1000,
    max: 300,
    standardHeaders: true,
    legacyHeaders: false,
  });

  app.use('/api/v1/auth', authLimiter);
  app.use('/api/v1', apiLimiter);

  // Public uploaded property images
  app.use('/uploads/property-images', express.static(path.join(env.localUploadDir, 'property-images')));

  // Super Admin Web Dashboard static files
  const dashboardDir = path.resolve(__dirname, '../../admin-dashboard');
  app.use('/admin', express.static(dashboardDir));
  app.get('/', (_req, res) => res.redirect('/admin'));

  // Health Check
  app.get('/api/v1/health', (_req, res) => {
    res.json({
      success: true,
      service: 'Property Network API',
      version: '1.0.0',
      timestamp: new Date().toISOString(),
    });
  });

  // OpenAPI 3.0 Spec endpoint
  app.get('/api/v1/docs.json', (_req, res) => {
    res.json({
      openapi: '3.0.3',
      info: {
        title: 'Property Network REST API',
        version: '1.0.0',
        description:
          'Real Estate Marketplace, Privacy-Enforced Property Discovery, Lead Management, Booking & Deal Pipeline, Commission Engine, and 3-Level Broker Referral Network.',
      },
      paths: {
        '/api/v1/auth/register/buyer': { post: { summary: 'Register Buyer with OTP' } },
        '/api/v1/auth/login': { post: { summary: 'Role-isolated login (Buyer / Broker / Admin)' } },
        '/api/v1/properties/home': { get: { summary: 'Buyer Home Feed (featured, latest, locations, recently viewed)' } },
        '/api/v1/properties/public': { get: { summary: 'Search & filter public approved properties' } },
        '/api/v1/properties/assigned': { get: { summary: 'Broker assigned properties' } },
        '/api/v1/properties/admin': { get: { summary: 'Admin inventory list' }, post: { summary: 'Create property' } },
        '/api/v1/enquiries': { post: { summary: 'Buyer submits enquiry / site visit request' } },
        '/api/v1/leads/broker': { get: { summary: 'Broker assigned leads & followups' } },
        '/api/v1/bookings': { post: { summary: 'Create booking request' }, get: { summary: 'List bookings' } },
        '/api/v1/transactions': { get: { summary: 'List deals/transactions' } },
        '/api/v1/commissions/admin': { get: { summary: 'Commission ledger & 3-level referrals' } },
        '/api/v1/brokers/referrals/my': { get: { summary: 'Broker 3-level referral network' } },
        '/api/v1/kyc/submit': { post: { summary: 'Encrypted KYC document upload' } },
        '/api/v1/reports/{type}': { get: { summary: 'Analytics reports (json / pdf / xlsx)' } },
      },
    });
  });

  // API Routes
  app.use('/api/v1/auth', authRoutes);
  app.use('/api/v1/properties', propertiesRoutes);
  app.use('/api/v1', leadsRoutes);
  app.use('/api/v1/kyc', kycRoutes);
  app.use('/api/v1', bookingsRoutes);
  app.use('/api/v1/commissions', commissionsRoutes);
  app.use('/api/v1/brokers', brokersRoutes);
  app.use('/api/v1/notifications', notificationsRoutes);
  app.use('/api/v1/reports', reportsRoutes);
  app.use('/api/v1/admin', adminRoutes);
  app.use('/api/v1/support', supportRoutes);

  app.use(errorHandler);
  return app;
}
