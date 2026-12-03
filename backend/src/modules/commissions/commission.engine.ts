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
  level2_referrer_share_pct: number;
  level3_referrer_share_pct: number;
  company_reserve_pct: number;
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
  rule: CommissionRuleSnapshot;
  rankBonusPct: number;
  hasActiveLevel2Referrer: boolean;
  hasActiveLevel3Referrer: boolean;
}) {
  const closingPrice = Number(params.closingPrice);
  const brokerBasePrice = Number(params.brokerBasePrice);
  const grossPriceDifference = round2(Math.max(0, closingPrice - brokerBasePrice));
  const slab = selectMatchingSlab(params.rule.slabs, closingPrice);

  let eligibleCommissionBase = grossPriceDifference;
  let commissionPool = 0;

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
      eligibleCommissionBase = grossPriceDifference;
      commissionPool = round2(eligibleCommissionBase * (Number(slab.rate_pct) / 100));
      break;
  }

  const directSharePct = Number(params.rule.direct_broker_share_pct);
  const l2SharePct = params.hasActiveLevel2Referrer ? Number(params.rule.level2_referrer_share_pct) : 0;
  const l3SharePct = params.hasActiveLevel3Referrer ? Number(params.rule.level3_referrer_share_pct) : 0;
  const tdsPct = Number(params.rule.tds_tax_pct || 0);

  const directBrokerGross = round2(commissionPool * (directSharePct / 100));
  const level2Gross = round2(commissionPool * (l2SharePct / 100));
  const level3Gross = round2(commissionPool * (l3SharePct / 100));

  const rankBonusAmount = round2(directBrokerGross * (Number(params.rankBonusPct || 0) / 100));
  const directTaxTds = round2((directBrokerGross + rankBonusAmount) * (tdsPct / 100));
  const directBrokerNetPayable = round2(directBrokerGross + rankBonusAmount - directTaxTds);

  const level2Tax = round2(level2Gross * (tdsPct / 100));
  const level2Net = round2(level2Gross - level2Tax);

  const level3Tax = round2(level3Gross * (tdsPct / 100));
  const level3Net = round2(level3Gross - level3Tax);

  const referralRewardsTotal = round2(level2Gross + level3Gross);
  const companyRevenue = round2(Math.max(0, commissionPool - directBrokerGross - referralRewardsTotal));

  return {
    closingPrice,
    brokerBasePrice,
    customerDisplayPrice: Number(params.customerDisplayPrice),
    grossPriceDifference,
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
    level2: {
      eligible: params.hasActiveLevel2Referrer,
      sharePct: l2SharePct,
      grossAmount: level2Gross,
      taxDeduction: level2Tax,
      netAmount: level2Net,
    },
    level3: {
      eligible: params.hasActiveLevel3Referrer,
      sharePct: l3SharePct,
      grossAmount: level3Gross,
      taxDeduction: level3Tax,
      netAmount: level3Net,
    },
    companyRevenue,
    tdsPct,
  };
}

/**
 * Generates commission_ledger, referral_rewards (max 3 levels), and eligible gift_rewards
 * inside an atomic database transaction once a deal is verified & completed.
 */
export async function generateCommissionLedgerForTransaction(
  client: PoolClient,
  transactionId: string
) {
  const existing = await client.query(
    `SELECT id FROM public.commission_ledger WHERE transaction_id = $1`,
    [transactionId]
  );
  if (existing.rowCount && existing.rowCount > 0) {
    return existing.rows[0];
  }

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

  // Fetch approved referral chain (Level 2 = direct referrer of closing broker, Level 3 = referrer of Level 2)
  const l2Res = await client.query(
    `SELECT r.referrer_broker_id AS broker_id, br.user_id, br.commission_eligible, u.status
       FROM public.broker_referrals r
       JOIN public.brokers br ON br.id = r.referrer_broker_id
       JOIN public.users u ON u.id = br.user_id
      WHERE r.referred_broker_id = $1 AND r.status = 'approved'`,
    [txn.broker_id]
  );
  const l2 = l2Res.rows[0];
  const l2Eligible = Boolean(l2 && l2.status === 'active' && l2.commission_eligible);

  let l3: any = null;
  if (l2) {
    const l3Res = await client.query(
      `SELECT r.referrer_broker_id AS broker_id, br.user_id, br.commission_eligible, u.status
         FROM public.broker_referrals r
         JOIN public.brokers br ON br.id = r.referrer_broker_id
         JOIN public.users u ON u.id = br.user_id
        WHERE r.referred_broker_id = $1 AND r.status = 'approved'`,
      [l2.broker_id]
    );
    l3 = l3Res.rows[0] || null;
  }
  const l3Eligible = Boolean(
    l3 && l3.status === 'active' && l3.commission_eligible && l3.broker_id !== txn.broker_id
  );

  const rule = txn.commission_rule_snapshot as CommissionRuleSnapshot;
  const breakdown = computeCommissionBreakdown({
    closingPrice: Number(txn.agreed_sale_price),
    brokerBasePrice: Number(txn.broker_base_price_snapshot),
    customerDisplayPrice: Number(txn.customer_display_price_snapshot),
    rule,
    rankBonusPct: Number(txn.commission_bonus_pct || 0),
    hasActiveLevel2Referrer: l2Eligible,
    hasActiveLevel3Referrer: l3Eligible,
  });

  const ledgerRes = await client.query(
    `INSERT INTO public.commission_ledger (
       transaction_id, property_id, broker_id,
       closing_price, broker_base_price, gross_price_difference,
       commission_pool, direct_broker_gross, rank_bonus_amount,
       referral_rewards_total, company_revenue, tax_deduction_tds,
       other_deductions, direct_broker_net_payable, calculation_breakdown, status
     ) VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,0,$13,$14::jsonb,'pending_approval')
     RETURNING *`,
    [
      txn.id,
      txn.property_id,
      txn.broker_id,
      breakdown.closingPrice,
      breakdown.brokerBasePrice,
      breakdown.grossPriceDifference,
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

  if (l2Eligible && breakdown.level2.grossAmount > 0) {
    await client.query(
      `INSERT INTO public.referral_rewards (
         commission_ledger_id, transaction_id, beneficiary_broker_id, source_broker_id,
         referral_level, share_pct, gross_amount, tax_deduction, net_amount, status
       ) VALUES ($1,$2,$3,$4,2,$5,$6,$7,$8,'pending_approval')`,
      [
        ledger.id,
        txn.id,
        l2.broker_id,
        txn.broker_id,
        breakdown.level2.sharePct,
        breakdown.level2.grossAmount,
        breakdown.level2.taxDeduction,
        breakdown.level2.netAmount,
      ]
    );
    await dispatchNotification(
      {
        userId: l2.user_id,
        recipientRole: 'broker',
        title: 'Level-2 Referral Reward Earned',
        body: `You earned ₹${breakdown.level2.netAmount.toLocaleString('en-IN')} net referral reward (pending approval) from ${txn.transaction_code}.`,
        eventType: 'referral_earnings',
        metadata: { transactionId: txn.id, level: 2, netAmount: breakdown.level2.netAmount },
      },
      client
    );
  }

  if (l3Eligible && breakdown.level3.grossAmount > 0) {
    await client.query(
      `INSERT INTO public.referral_rewards (
         commission_ledger_id, transaction_id, beneficiary_broker_id, source_broker_id,
         referral_level, share_pct, gross_amount, tax_deduction, net_amount, status
       ) VALUES ($1,$2,$3,$4,3,$5,$6,$7,$8,'pending_approval')`,
      [
        ledger.id,
        txn.id,
        l3.broker_id,
        txn.broker_id,
        breakdown.level3.sharePct,
        breakdown.level3.grossAmount,
        breakdown.level3.taxDeduction,
        breakdown.level3.netAmount,
      ]
    );
    await dispatchNotification(
      {
        userId: l3.user_id,
        recipientRole: 'broker',
        title: 'Level-3 Senior Referral Reward Earned',
        body: `You earned ₹${breakdown.level3.netAmount.toLocaleString('en-IN')} net senior referral reward (pending approval) from ${txn.transaction_code}.`,
        eventType: 'referral_earnings',
        metadata: { transactionId: txn.id, level: 3, netAmount: breakdown.level3.netAmount },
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
