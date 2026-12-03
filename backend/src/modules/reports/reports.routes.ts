import { Router } from 'express';
import ExcelJS from 'exceljs';
import PDFDocument from 'pdfkit';
import { query } from '../../db/pool';
import { authenticate, requireRoles, UserRole } from '../../middleware/auth';
import { BadRequestError, ForbiddenError } from '../../utils/errors';
import { writeAuditLog } from '../../middleware/audit';

const router = Router();
router.use(authenticate);

type ReportType =
  | 'inventory'
  | 'property_enquiries'
  | 'broker_sales'
  | 'city_performance'
  | 'monthly_sales'
  | 'commission_expenses'
  | 'referral_payouts'
  | 'pending_commissions'
  | 'gift_liabilities'
  | 'lead_conversion'
  | 'transaction_history';

const REPORT_PERMISSIONS: Record<ReportType, UserRole[]> = {
  inventory: ['super_admin', 'property_manager', 'finance_manager', 'broker_manager'],
  property_enquiries: ['super_admin', 'property_manager', 'broker_manager'],
  broker_sales: ['super_admin', 'broker_manager', 'finance_manager'],
  city_performance: ['super_admin', 'property_manager', 'finance_manager', 'broker_manager'],
  monthly_sales: ['super_admin', 'finance_manager', 'property_manager'],
  commission_expenses: ['super_admin', 'finance_manager'],
  referral_payouts: ['super_admin', 'finance_manager', 'broker_manager'],
  pending_commissions: ['super_admin', 'finance_manager'],
  gift_liabilities: ['super_admin', 'finance_manager', 'broker_manager'],
  lead_conversion: ['super_admin', 'broker_manager', 'property_manager'],
  transaction_history: ['super_admin', 'finance_manager', 'property_manager'],
};

async function fetchReportData(type: ReportType): Promise<{ title: string; columns: string[]; rows: any[] }> {
  switch (type) {
    case 'inventory': {
      const r = await query(
        `SELECT property_code, title, category, city, state, status, availability_status,
                public_display_price, broker_base_price, is_featured
           FROM public.properties ORDER BY created_at DESC`
      );
      return {
        title: 'Property Inventory Report',
        columns: ['property_code', 'title', 'category', 'city', 'state', 'status', 'availability_status', 'public_display_price', 'broker_base_price'],
        rows: r.rows,
      };
    }
    case 'property_enquiries': {
      const r = await query(
        `SELECT p.property_code, p.title, p.city,
                COUNT(e.id)::int AS total_enquiries,
                COUNT(l.id) FILTER (WHERE l.status = 'deal_closed')::int AS closed_deals
           FROM public.properties p
           LEFT JOIN public.enquiries e ON e.property_id = p.id
           LEFT JOIN public.leads l ON l.enquiry_id = e.id
          GROUP BY p.id ORDER BY total_enquiries DESC`
      );
      return {
        title: 'Property-wise Enquiries Report',
        columns: ['property_code', 'title', 'city', 'total_enquiries', 'closed_deals'],
        rows: r.rows,
      };
    }
    case 'broker_sales': {
      const r = await query(
        `SELECT br.broker_code, up.full_name AS broker_name, rk.name AS rank,
                COUNT(t.id) FILTER (WHERE t.stage IN ('registry_completion','commission_approval','commission_payout'))::int AS closed_deals,
                COALESCE(SUM(t.agreed_sale_price) FILTER (WHERE t.stage IN ('registry_completion','commission_approval','commission_payout')), 0)::numeric(14,2) AS total_sales_value
           FROM public.brokers br
           JOIN public.user_profiles up ON up.user_id = br.user_id
           LEFT JOIN public.broker_ranks rk ON rk.id = br.rank_id
           LEFT JOIN public.transactions t ON t.broker_id = br.id
          GROUP BY br.id, up.full_name, rk.name ORDER BY total_sales_value DESC`
      );
      return {
        title: 'Broker-wise Sales Performance',
        columns: ['broker_code', 'broker_name', 'rank', 'closed_deals', 'total_sales_value'],
        rows: r.rows,
      };
    }
    case 'city_performance': {
      const r = await query(
        `SELECT p.city, p.state,
                COUNT(DISTINCT p.id)::int AS properties,
                COUNT(DISTINCT l.id)::int AS total_leads,
                COUNT(DISTINCT t.id) FILTER (WHERE t.stage IN ('registry_completion','commission_approval','commission_payout'))::int AS closed_deals,
                COALESCE(SUM(t.agreed_sale_price) FILTER (WHERE t.stage IN ('registry_completion','commission_approval','commission_payout')), 0)::numeric(14,2) AS revenue
           FROM public.properties p
           LEFT JOIN public.leads l ON l.property_id = p.id
           LEFT JOIN public.transactions t ON t.property_id = p.id
          GROUP BY p.city, p.state ORDER BY revenue DESC`
      );
      return {
        title: 'City-wise Performance Report',
        columns: ['city', 'state', 'properties', 'total_leads', 'closed_deals', 'revenue'],
        rows: r.rows,
      };
    }
    case 'monthly_sales': {
      const r = await query(
        `SELECT TO_CHAR(date_trunc('month', created_at), 'YYYY-MM') AS month,
                COUNT(*)::int AS deals_count,
                COALESCE(SUM(agreed_sale_price), 0)::numeric(14,2) AS gross_sales
           FROM public.transactions
          WHERE stage <> 'cancelled'
          GROUP BY 1 ORDER BY 1 DESC`
      );
      return {
        title: 'Monthly Sales Report',
        columns: ['month', 'deals_count', 'gross_sales'],
        rows: r.rows,
      };
    }
    case 'commission_expenses': {
      const r = await query(
        `SELECT t.transaction_code, p.property_code, up.full_name AS broker_name,
                cl.commission_pool, cl.direct_broker_gross, cl.rank_bonus_amount,
                cl.referral_rewards_total, cl.company_revenue, cl.tax_deduction_tds,
                cl.direct_broker_net_payable, cl.status
           FROM public.commission_ledger cl
           JOIN public.transactions t ON t.id = cl.transaction_id
           JOIN public.properties p ON p.id = cl.property_id
           JOIN public.brokers br ON br.id = cl.broker_id
           JOIN public.user_profiles up ON up.user_id = br.user_id
          ORDER BY cl.created_at DESC`
      );
      return {
        title: 'Commission Expenses & Pool Breakdown',
        columns: ['transaction_code', 'property_code', 'broker_name', 'commission_pool', 'direct_broker_gross', 'referral_rewards_total', 'company_revenue', 'tax_deduction_tds', 'direct_broker_net_payable', 'status'],
        rows: r.rows,
      };
    }
    case 'referral_payouts': {
      const r = await query(
        `SELECT t.transaction_code, rr.referral_level, ben_up.full_name AS beneficiary_name,
                src_up.full_name AS source_broker_name, rr.share_pct, rr.gross_amount,
                rr.tax_deduction, rr.net_amount, rr.status
           FROM public.referral_rewards rr
           JOIN public.transactions t ON t.id = rr.transaction_id
           JOIN public.brokers ben ON ben.id = rr.beneficiary_broker_id
           JOIN public.user_profiles ben_up ON ben_up.user_id = ben.user_id
           JOIN public.brokers src ON src.id = rr.source_broker_id
           JOIN public.user_profiles src_up ON src_up.user_id = src.user_id
          ORDER BY rr.created_at DESC`
      );
      return {
        title: 'Three-Level Referral Payouts Report',
        columns: ['transaction_code', 'referral_level', 'beneficiary_name', 'source_broker_name', 'share_pct', 'gross_amount', 'tax_deduction', 'net_amount', 'status'],
        rows: r.rows,
      };
    }
    case 'pending_commissions': {
      const r = await query(
        `SELECT t.transaction_code, br.broker_code, up.full_name AS broker_name,
                cl.direct_broker_net_payable, cl.status, cl.created_at
           FROM public.commission_ledger cl
           JOIN public.transactions t ON t.id = cl.transaction_id
           JOIN public.brokers br ON br.id = cl.broker_id
           JOIN public.user_profiles up ON up.user_id = br.user_id
          WHERE cl.status IN ('calculated', 'pending_approval', 'approved')
          ORDER BY cl.created_at ASC`
      );
      return {
        title: 'Pending Commissions Report',
        columns: ['transaction_code', 'broker_code', 'broker_name', 'direct_broker_net_payable', 'status', 'created_at'],
        rows: r.rows,
      };
    }
    case 'gift_liabilities': {
      const r = await query(
        `SELECT br.broker_code, up.full_name AS broker_name, gr.gift_name,
                gr.estimated_value, gr.budget_approved, gr.tax_compliant, gr.status
           FROM public.gift_rewards gr
           JOIN public.brokers br ON br.id = gr.broker_id
           JOIN public.user_profiles up ON up.user_id = br.user_id
          ORDER BY gr.created_at DESC`
      );
      return {
        title: 'Gift Liabilities Report',
        columns: ['broker_code', 'broker_name', 'gift_name', 'estimated_value', 'budget_approved', 'tax_compliant', 'status'],
        rows: r.rows,
      };
    }
    case 'lead_conversion': {
      const r = await query(
        `SELECT br.broker_code, up.full_name AS broker_name,
                COUNT(l.id)::int AS total_leads,
                COUNT(l.id) FILTER (WHERE l.status = 'deal_closed')::int AS closed_leads,
                CASE WHEN COUNT(l.id) = 0 THEN 0
                     ELSE ROUND((COUNT(l.id) FILTER (WHERE l.status = 'deal_closed')::numeric / COUNT(l.id)) * 100, 2)
                END AS conversion_rate_pct
           FROM public.brokers br
           JOIN public.user_profiles up ON up.user_id = br.user_id
           LEFT JOIN public.leads l ON l.assigned_broker_id = br.id
          GROUP BY br.id, up.full_name ORDER BY conversion_rate_pct DESC`
      );
      return {
        title: 'Lead Conversion Rates',
        columns: ['broker_code', 'broker_name', 'total_leads', 'closed_leads', 'conversion_rate_pct'],
        rows: r.rows,
      };
    }
    case 'transaction_history': {
      const r = await query(
        `SELECT t.transaction_code, p.property_code, bu_up.full_name AS buyer_name,
                br_up.full_name AS broker_name, t.agreed_sale_price, t.stage,
                t.evidence_verified, t.created_at, t.closed_at
           FROM public.transactions t
           JOIN public.properties p ON p.id = t.property_id
           JOIN public.buyers bu ON bu.id = t.buyer_id
           JOIN public.user_profiles bu_up ON bu_up.user_id = bu.user_id
           JOIN public.brokers br ON br.id = t.broker_id
           JOIN public.user_profiles br_up ON br_up.user_id = br.user_id
          ORDER BY t.created_at DESC`
      );
      return {
        title: 'Transaction History Report',
        columns: ['transaction_code', 'property_code', 'buyer_name', 'broker_name', 'agreed_sale_price', 'stage', 'evidence_verified', 'created_at'],
        rows: r.rows,
      };
    }
    default:
      throw new BadRequestError('Unsupported report type');
  }
}

router.get('/:type', async (req, res, next) => {
  try {
    const type = req.params.type as ReportType;
    const allowed = REPORT_PERMISSIONS[type];
    if (!allowed) throw new BadRequestError('Unknown report type');
    if (!allowed.includes(req.actor!.role)) {
      throw new ForbiddenError('Your role does not have permission to access this report');
    }

    const report = await fetchReportData(type);
    const format = String(req.query.format || 'json').toLowerCase();

    if (format === 'excel' || format === 'xlsx') {
      const wb = new ExcelJS.Workbook();
      const ws = wb.addWorksheet(type.slice(0, 31));
      ws.addRow([report.title]);
      ws.addRow([`Generated at: ${new Date().toISOString()}`]);
      ws.addRow([]);
      ws.addRow(report.columns);
      for (const row of report.rows) {
        ws.addRow(report.columns.map((c) => row[c] ?? ''));
      }
      await writeAuditLog({
        actorUserId: req.actor!.userId,
        actorRole: req.actor!.role,
        action: 'REPORT_EXPORTED_EXCEL',
        entityType: 'reports',
        newValues: { type },
      });
      res.setHeader(
        'Content-Type',
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
      );
      res.setHeader('Content-Disposition', `attachment; filename="property-network-${type}.xlsx"`);
      await wb.xlsx.write(res);
      return res.end();
    }

    if (format === 'pdf') {
      await writeAuditLog({
        actorUserId: req.actor!.userId,
        actorRole: req.actor!.role,
        action: 'REPORT_EXPORTED_PDF',
        entityType: 'reports',
        newValues: { type },
      });
      res.setHeader('Content-Type', 'application/pdf');
      res.setHeader('Content-Disposition', `attachment; filename="property-network-${type}.pdf"`);
      const doc = new PDFDocument({ margin: 40, size: 'A4', layout: 'landscape' });
      doc.pipe(res);
      doc.fontSize(16).fillColor('#0F2544').text('PROPERTY NETWORK', { continued: false });
      doc.fontSize(13).fillColor('#1E293B').text(report.title);
      doc.fontSize(9).fillColor('#64748B').text(`Generated: ${new Date().toISOString()} | Rows: ${report.rows.length}`);
      doc.moveDown();

      doc.fontSize(9).fillColor('#0F2544').text(report.columns.join('  |  '));
      doc.moveTo(40, doc.y + 2).lineTo(780, doc.y + 2).stroke('#C9A227');
      doc.moveDown(0.5);

      for (const row of report.rows.slice(0, 120)) {
        const line = report.columns
          .map((c) => String(row[c] ?? '-').slice(0, 26))
          .join('  |  ');
        doc.fontSize(8).fillColor('#334155').text(line);
      }
      doc.end();
      return;
    }

    res.json({ success: true, data: report });
  } catch (err) {
    next(err);
  }
});

export default router;
