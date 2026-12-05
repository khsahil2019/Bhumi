import { PoolClient } from 'pg';
import { dispatchNotification } from '../notifications/notifications.service';

export interface CommissionSlab {
  min_price: number;
  max_price: number | null;
  rate_pct: number;
  fixed_amount?: number;
}

export interface CommissionRuleSnapshot {
  id?: string;
  name: string;
  calculation_basis:
    | 'gross_price_difference'
    | 'eligible_commission_base'
    | 'sale_price_percentage'
    | 'fixed';
  slabs: CommissionSlab[];
  direct_broker_share_pct: number;
  level2_referrer_share_pct: number; // Level 1 Direct Referrer Share %
  level3_referrer_share_pct: number; // Level 2 Senior Referrer Share %
  company_reserve_pct: number; // Admin Share %
  tds_tax_pct: number;
  gst_pct?: number;
  gift_eligibility?: Array<{
    min_closing_price?: number;
    gift_name: string;
    estimated_value: number;
  }>;
  payment_conditions?: string;
}

function round2(n: number): number {
  return Math.round((n + Number.EPSILON) * 100) / 100;
}

export function selectMatchingSlab(slabs: CommissionSlab[], closingPrice: number): CommissionSlab {
  if (!slabs || slabs.length === 0) {
    return { min_price: 0, max_price: null, rate_pct: 100 };
  }
  const found = slabs.find(
    (s) =>
      closingPrice >= Number(s.min_price) &&
      (s.max_price === null || s.max_price === undefined || closingPrice <= Number(s.max_price))
  );
  return found || slabs[slabs.length - 1];
}

export function computeCommissionBreakdown(params: {
  closingPrice: number;
  brokerBasePrice: number;
  customerDisplayPrice: number;
  approvedExpenses?: number;
  expenseTreatment?: 'deduct_before_distribution' | 'company_account';
  ownerBrokerageAmount?: number;
  brokerageTreatment?: 'within_margin' | 'separate_from_margin';
  manualCommissionOverride?: number | null;
  manualOverrideReason?: string | null;
  rule: CommissionRuleSnapshot;
  rankBonusPct: number;
  hasLevel1Referrer?: boolean;
  hasLevel2Referrer?: boolean;
  hasActiveLevel2Referrer?: boolean; // alias backwards compatibility
  hasActiveLevel3Referrer?: boolean; // alias backwards compatibility
}) {
  const closingPrice = Number(params.closingPrice);
  const brokerBasePrice = Number(params.brokerBasePrice);
  const grossPriceDifference = round2(closingPrice - brokerBasePrice);
  const positiveDiff = Math.max(0, grossPriceDifference);
  const approvedExpenses = round2(Math.max(0, Number(params.approvedExpenses || 0)));
  const expenseTreatment = params.expenseTreatment || 'deduct_before_distribution';
  const ownerBrokerageAmount = round2(Math.max(0, Number(params.ownerBrokerageAmount || 0)));
  const brokerageTreatment = params.brokerageTreatment || 'separate_from_margin';

  const distributablePool =
    expenseTreatment === 'deduct_before_distribution'
      ? round2(Math.max(0, positiveDiff - approvedExpenses))
      : round2(positiveDiff);

  const slab = selectMatchingSlab(params.rule.slabs, closingPrice);

  let eligibleCommissionBase = distributablePool;
  let commissionPool = 0;

  if (params.manualCommissionOverride !== null && params.manualCommissionOverride !== undefined) {
    commissionPool = round2(Math.max(0, Number(params.manualCommissionOverride)));
  } else if (grossPriceDifference <= 0) {
    commissionPool = 0;
  } else {
    switch (params.rule.calculation_basis) {
      case 'fixed':
        commissionPool = round2(Number(slab.fixed_amount || 0));
        break;
      case 'sale_price_percentage':
        eligibleCommissionBase = closingPrice;
        commissionPool = round2(eligibleCommissionBase * (Number(slab.rate_pct) / 100));
        break;
      case 'gross_price_difference':
      case 'eligible_commission_base':
      default:
        eligibleCommissionBase = distributablePool;
        commissionPool = round2(eligibleCommissionBase * (Number(slab.rate_pct) / 100));
        break;
    }
  }

  const directSharePct = Number(params.rule.direct_broker_share_pct);
  const adminSharePct = Number(params.rule.company_reserve_pct);
  const l1ConfiguredPct = Number(params.rule.level2_referrer_share_pct);
  const l2ConfiguredPct = Number(params.rule.level3_referrer_share_pct);

  const l1Present = params.hasLevel1Referrer ?? params.hasActiveLevel2Referrer ?? false;
  const l2Present = params.hasLevel2Referrer ?? params.hasActiveLevel3Referrer ?? false;

  const l1SharePct = l1Present ? l1ConfiguredPct : 0;
  const l2SharePct = l2Present ? l2ConfiguredPct : 0;
  const tdsPct = Number(params.rule.tds_tax_pct || 0);

  const directBrokerGross = round2(commissionPool * (directSharePct / 100));
  const level1Gross = round2(commissionPool * (l1SharePct / 100));
  const level2Gross = round2(commissionPool * (l2SharePct / 100));
  const companyRevenue = round2(commissionPool * (adminSharePct / 100));

  const rankBonusAmount = round2(directBrokerGross * (Number(params.rankBonusPct || 0) / 100));
  const directTaxTds = round2((directBrokerGross + rankBonusAmount) * (tdsPct / 100));
  const directBrokerNetPayable = round2(directBrokerGross + rankBonusAmount - directTaxTds);

  const level1Tax = round2(level1Gross * (tdsPct / 100));
  const level1Net = round2(level1Gross - level1Tax);

  const level2Tax = round2(level2Gross * (tdsPct / 100));
  const level2Net = round2(level2Gross - level2Tax);

  const referralRewardsTotal = round2(level1Gross + level2Gross);
  const unallocatedReserve = round2(
    Math.max(0, commissionPool - directBrokerGross - referralRewardsTotal - companyRevenue)
  );

  return {
    closingPrice,
    brokerBasePrice,
    ownerNetPrice: brokerBasePrice,
    customerDisplayPrice: Number(params.customerDisplayPrice),
    grossPriceDifference,
    approvedExpenses,
    expenseTreatment,
    distributablePool,
    ownerBrokerageAmount,
    brokerageTreatment,
    manualCommissionOverride: params.manualCommissionOverride ?? null,
    manualOverrideReason: params.manualOverrideReason ?? null,
    eligibleCommissionBase,
    matchedSlab: slab,
    calculationBasis: params.rule.calculation_basis,
    commissionPool,
    directBrokerGross,
    rankBonusPct: Number(params.rankBonusPct || 0),
    rankBonusAmount,
    directTaxTds,
    directBrokerNetPayable,
    referralRewardsTotal,
    unallocatedReserve,
    level1: {
      eligible: l1Present,
      sharePct: l1SharePct,
      grossAmount: level1Gross,
      taxDeduction: level1Tax,
      netAmount: level1Net,
    },
    level2: {
      eligible: l2Present,
      sharePct: l2SharePct,
      grossAmount: level2Gross,
      taxDeduction: level2Tax,
      netAmount: level2Net,
    },
    // Backwards-compatible keys for legacy UIs
    level3: {
      eligible: l2Present,
      sharePct: l2SharePct,
      grossAmount: level2Gross,
      taxDeduction: level2Tax,
      netAmount: level2Net,
    },
    companyRevenue,
    tdsPct,
  };
}

/**
 * Generates commission_ledger, 2-level referral_rewards (with UNALLOCATED reserve when missing
 * and ON_HOLD when referrer is inactive/suspended/ineligible), and eligible gift_rewards
 * inside an atomic database transaction once a deal is verified & approved by Admin.
 */
export async function generateCommissionLedgerForTransaction(
  client: PoolClient,
  transactionId: string
) {
  const existing = await client.query(
    `SELECT id, commission_pool FROM public.commission_ledger WHERE transaction_id = $1`,
    [transactionId]
  );
  if (existing.rowCount && existing.rowCount > 0) {
    return existing.rows[0];
  }

  const settingsRes = await client.query(`SELECT * FROM public.platform_settings WHERE id = 1`);
  const settings = settingsRes.rows[0] || {};

  const txnRes = await client.query(
    `SELECT t.*, br.user_id AS broker_user_id, br.commission_eligible, br.rank_id,
            rk.commission_bonus_pct, rk.name AS rank_name
       FROM public.transactions t
       JOIN public.brokers br ON br.id = t.broker_id
       LEFT JOIN public.broker_ranks rk ON rk.id = br.rank_id
      WHERE t.id = $1`,
    [transactionId]
  );
  if (txnRes.rowCount === 0) throw new Error('Transaction not found');
  const txn = txnRes.rows[0];

  // Fetch approved referral chain (Level 1 = Direct referrer of closing broker, Level 2 = Senior referrer)
  const l1Res = await client.query(
    `SELECT r.referrer_broker_id AS broker_id, br.user_id, br.commission_eligible, u.status
       FROM public.broker_referrals r
       JOIN public.brokers br ON br.id = r.referrer_broker_id
       JOIN public.users u ON u.id = br.user_id
      WHERE r.referred_broker_id = $1 AND r.status = 'approved'`,
    [txn.broker_id]
  );
  const l1 = l1Res.rows[0] || null;
  const l1Active = Boolean(l1 && l1.status === 'active' && l1.commission_eligible);

  let l2: any = null;
  if (l1) {
    const l2Res = await client.query(
      `SELECT r.referrer_broker_id AS broker_id, br.user_id, br.commission_eligible, u.status
         FROM public.broker_referrals r
         JOIN public.brokers br ON br.id = r.referrer_broker_id
         JOIN public.users u ON u.id = br.user_id
        WHERE r.referred_broker_id = $1 AND r.status = 'approved'`,
      [l1.broker_id]
    );
    const candidate = l2Res.rows[0] || null;
    if (candidate && candidate.broker_id !== txn.broker_id) {
      l2 = candidate;
    }
  }
  const l2Active = Boolean(l2 && l2.status === 'active' && l2.commission_eligible);

  const rule = txn.commission_rule_snapshot as CommissionRuleSnapshot;
  const breakdown = computeCommissionBreakdown({
    closingPrice: Number(txn.agreed_sale_price),
    brokerBasePrice: Number(txn.broker_base_price_snapshot),
    customerDisplayPrice: Number(txn.customer_display_price_snapshot),
    approvedExpenses: Number(txn.approved_expenses || 0),
    expenseTreatment: settings.expense_treatment || 'deduct_before_distribution',
    ownerBrokerageAmount: Number(txn.owner_brokerage_amount || 0),
    brokerageTreatment: txn.brokerage_treatment || 'separate_from_margin',
    manualCommissionOverride:
      txn.manual_commission_override !== null && txn.manual_commission_override !== undefined
        ? Number(txn.manual_commission_override)
        : null,
    manualOverrideReason: txn.manual_override_reason || null,
    rule,
    rankBonusPct: Number(txn.commission_bonus_pct || 0),
    hasLevel1Referrer: Boolean(l1),
    hasLevel2Referrer: Boolean(l2),
  });

  const ledgerRes = await client.query(
    `INSERT INTO public.commission_ledger (
       transaction_id, property_id, broker_id,
       closing_price, broker_base_price, gross_price_difference,
       approved_expenses, distributable_pool, unallocated_reserve, owner_brokerage_amount,
       commission_pool, direct_broker_gross, rank_bonus_amount,
       referral_rewards_total, company_revenue, tax_deduction_tds,
       other_deductions, direct_broker_net_payable, calculation_breakdown, status
     ) VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15,$16,0,$17,$18::jsonb,'pending_approval')
     RETURNING *`,
    [
      txn.id,
      txn.property_id,
      txn.broker_id,
      breakdown.closingPrice,
      breakdown.brokerBasePrice,
      breakdown.grossPriceDifference,
      breakdown.approvedExpenses,
      breakdown.distributablePool,
      breakdown.unallocatedReserve,
      breakdown.ownerBrokerageAmount,
      breakdown.commissionPool,
      breakdown.directBrokerGross,
      breakdown.rankBonusAmount,
      breakdown.referralRewardsTotal,
      breakdown.companyRevenue,
      breakdown.directTaxTds,
      breakdown.directBrokerNetPayable,
      JSON.stringify(breakdown),
    ]
  );
  const ledger = ledgerRes.rows[0];

  // Record Level 1 Referrer reward (DB level 2 = direct referrer) - ON_HOLD if inactive/ineligible
  if (l1 && breakdown.level1.grossAmount > 0) {
    const status = l1Active ? 'pending_approval' : 'on_hold';
    const holdReason = l1Active
      ? null
      : `Referrer account status: ${l1.status}, commission_eligible: ${l1.commission_eligible}`;
    await client.query(
      `INSERT INTO public.referral_rewards (
         commission_ledger_id, transaction_id, beneficiary_broker_id, source_broker_id,
         referral_level, share_pct, gross_amount, tax_deduction, net_amount, status, hold_reason
       ) VALUES ($1,$2,$3,$4,2,$5,$6,$7,$8,$9,$10)`,
      [
        ledger.id,
        txn.id,
        l1.broker_id,
        txn.broker_id,
        breakdown.level1.sharePct,
        breakdown.level1.grossAmount,
        breakdown.level1.taxDeduction,
        breakdown.level1.netAmount,
        status,
        holdReason,
      ]
    );
    await dispatchNotification(
      {
        userId: l1.user_id,
        recipientRole: 'broker',
        title: l1Active ? 'Level-1 Referral Reward Earned' : 'Level-1 Referral Reward On Hold',
        body: l1Active
          ? `You earned ₹${breakdown.level1.netAmount.toLocaleString('en-IN')} net Level-1 referral reward from ${txn.transaction_code} (pending Admin approval).`
          : `Referral reward from ${txn.transaction_code} is ON HOLD (${holdReason}).`,
        eventType: 'referral_earnings',
        metadata: { transactionId: txn.id, tier: 1, level: 2, status, netAmount: breakdown.level1.netAmount },
      },
      client
    );
  }

  // Record Level 2 Referrer reward (DB level 3 = 2nd upstream referrer) - ON_HOLD if inactive/ineligible
  if (l2 && breakdown.level2.grossAmount > 0) {
    const status = l2Active ? 'pending_approval' : 'on_hold';
    const holdReason = l2Active
      ? null
      : `Referrer account status: ${l2.status}, commission_eligible: ${l2.commission_eligible}`;
    await client.query(
      `INSERT INTO public.referral_rewards (
         commission_ledger_id, transaction_id, beneficiary_broker_id, source_broker_id,
         referral_level, share_pct, gross_amount, tax_deduction, net_amount, status, hold_reason
       ) VALUES ($1,$2,$3,$4,3,$5,$6,$7,$8,$9,$10)`,
      [
        ledger.id,
        txn.id,
        l2.broker_id,
        txn.broker_id,
        breakdown.level2.sharePct,
        breakdown.level2.grossAmount,
        breakdown.level2.taxDeduction,
        breakdown.level2.netAmount,
        status,
        holdReason,
      ]
    );
    await dispatchNotification(
      {
        userId: l2.user_id,
        recipientRole: 'broker',
        title: l2Active ? 'Level-2 Referral Reward Earned' : 'Level-2 Referral Reward On Hold',
        body: l2Active
          ? `You earned ₹${breakdown.level2.netAmount.toLocaleString('en-IN')} net Level-2 referral reward from ${txn.transaction_code} (pending Admin approval).`
          : `Referral reward from ${txn.transaction_code} is ON HOLD (${holdReason}).`,
        eventType: 'referral_earnings',
        metadata: { transactionId: txn.id, tier: 2, level: 3, status, netAmount: breakdown.level2.netAmount },
      },
      client
    );
  }

  // Evaluate gift eligibility from property rule
  const giftRules = rule.gift_eligibility || [];
  for (const g of giftRules) {
    if (!g.min_closing_price || breakdown.closingPrice >= Number(g.min_closing_price)) {
      await client.query(
        `INSERT INTO public.gift_rewards (
           broker_id, transaction_id, rank_id, gift_name, estimated_value, eligibility_reason, status
         ) VALUES ($1,$2,$3,$4,$5,$6,'pending_approval')`,
        [
          txn.broker_id,
          txn.id,
          txn.rank_id || null,
          g.gift_name,
          Number(g.estimated_value || 0),
          `Qualified on ${txn.transaction_code} (Closing price ₹${breakdown.closingPrice.toLocaleString('en-IN')})`,
        ]
      );
    }
  }

  return ledger;
}
