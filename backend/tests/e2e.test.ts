import test, { after, before, describe, it } from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import { createApp } from '../src/app';
import { pool } from '../src/db/pool';

let server: http.Server;
let baseUrl: string;

async function ensureServer() {
  if (baseUrl) return;
  const app = createApp();
  await new Promise<void>((resolve) => {
    server = app.listen(0, '127.0.0.1', () => {
      const addr = server.address() as any;
      baseUrl = `http://127.0.0.1:${addr.port}`;
      resolve();
    });
  });
}

async function api(path: string, opts: { method?: string; token?: string; body?: any } = {}) {
  await ensureServer();
  const res = await fetch(`${baseUrl}/api/v1${path}`, {
    method: opts.method || 'GET',
    headers: {
      'Content-Type': 'application/json',
      ...(opts.token ? { Authorization: `Bearer ${opts.token}` } : {}),
    },
    body: opts.body ? JSON.stringify(opts.body) : undefined,
  });
  const contentType = res.headers.get('content-type') || '';
  if (contentType.includes('application/json')) {
    return { status: res.status, json: (await res.json()) as any };
  }
  const buf = Buffer.from(await res.arrayBuffer());
  return { status: res.status, buffer: buf, contentType };
}

async function login(identifier: string, password: string, portal: 'buyer' | 'broker' | 'admin') {
  const res = await api('/auth/login', {
    method: 'POST',
    body: { identifier, password, portal },
  });
  assert.equal(res.status, 200, `Expected 200 login for ${identifier}, got ${JSON.stringify(res.json)}`);
  return res.json.data;
}

before(async () => {
  const app = createApp();
  await new Promise<void>((resolve) => {
    server = app.listen(0, '127.0.0.1', () => {
      const addr = server.address() as any;
      baseUrl = `http://127.0.0.1:${addr.port}`;
      resolve();
    });
  });
});

after(async () => {
  if (server) {
    server.closeAllConnections?.();
    await new Promise<void>((resolve) => server.close(() => resolve()));
  }
  await pool.end();
});

test('1. Property visibility & strict Buyer privacy enforcement', async () => {
  const buyerAuth = await login('vikram.patel@example.com', 'Buyer@1234', 'buyer');
  const buyerToken = buyerAuth.accessToken;

  // Search approved properties
  const listRes = await api('/properties/public?city=Bengaluru&sort=price_asc', { token: buyerToken });
  assert.equal(listRes.status, 200);
  const codes = listRes.json.data.map((p: any) => p.property_code);
  assert.ok(codes.includes('PN-PROP-1001'));
  assert.ok(!codes.includes('PN-PROP-1005'), 'Pending verification property must be hidden');
  assert.ok(!codes.includes('PN-PROP-1006'), 'Sold property must be hidden from public search');

  // Inspect detail of PN-PROP-1001 and verify zero private fields leak
  const prop1 = listRes.json.data.find((p: any) => p.property_code === 'PN-PROP-1001');
  const detailRes = await api(`/properties/public/${prop1.id}`, { token: buyerToken });
  assert.equal(detailRes.status, 200);
  const d = detailRes.json.data;
  assert.equal(d.owner_id, undefined);
  assert.equal(d.owner_name, undefined);
  assert.equal(d.owner_phone, undefined);
  assert.equal(d.exact_plot_number, undefined);
  assert.equal(d.exact_address, undefined);
  assert.equal(d.broker_base_price, undefined);
  assert.equal(d.min_acceptable_price, undefined);
  assert.equal(d.slabs, undefined);

  // Buyer cannot access Admin endpoints
  const forbiddenAdmin = await api('/properties/admin', { token: buyerToken });
  assert.equal(forbiddenAdmin.status, 403);
});

test('2. Broker onboarding restrictions, temporary password gate, and assignment isolation', async () => {
  const adminAuth = await login('admin@propertynetwork.in', 'Admin@1234', 'admin');
  const adminToken = adminAuth.accessToken;

  // Pending broker cannot sign in
  const pendingAttempt = await api('/auth/login', {
    method: 'POST',
    body: { identifier: 'broker_d', password: 'TempPass@123', portal: 'broker' },
  });
  assert.equal(pendingAttempt.status, 403);

  // Broker C cannot access PN-PROP-1004 (assigned only to Broker A)
  const brokerCAuth = await login('broker_c', 'Broker@1234', 'broker');
  const unassignedRes = await api('/properties/assigned/88888888-8888-4888-8888-888888888804', {
    token: brokerCAuth.accessToken,
  });
  assert.equal(unassignedRes.status, 403);

  // Broker C CAN access PN-PROP-1001 (assigned to Broker C) and sees base price
  const assignedRes = await api('/properties/assigned/88888888-8888-4888-8888-888888888801', {
    token: brokerCAuth.accessToken,
  });
  assert.equal(assignedRes.status, 200);
  assert.equal(Number(assignedRes.json.data.broker_base_price), 9000000);

  // Admin creates a new temp-password broker and verifies password-change gate
  const suffix = Date.now().toString().slice(-6);
  const newBrk = await api('/brokers/admin', {
    method: 'POST',
    token: adminToken,
    body: {
      fullName: 'Test Temp Broker',
      username: `tmpbrk_${suffix}`,
      email: `tmpbrk_${suffix}@propertynetwork.in`,
      phone: `+919555${suffix}`,
      temporaryPassword: 'TempUser@123',
    },
  });
  assert.equal(newBrk.status, 201);

  const tmpLogin = await login(`tmpbrk_${suffix}`, 'TempUser@123', 'broker');
  assert.equal(tmpLogin.user.mustChangePassword, true);

  // Blocked from broker dashboard until temp password is changed
  const blockedDash = await api('/brokers/dashboard', { token: tmpLogin.accessToken });
  assert.equal(blockedDash.status, 403);
});

test('3. KYC encryption, consent requirement, and strict non-broker isolation', async () => {
  const buyerAuth = await login('vikram.patel@example.com', 'Buyer@1234', 'buyer');
  const brokerCAuth = await login('broker_c', 'Broker@1234', 'broker');
  const adminAuth = await login('admin@propertynetwork.in', 'Admin@1234', 'admin');

  const kycRes = await api('/kyc/submit', {
    method: 'POST',
    token: buyerAuth.accessToken,
    body: {
      documentType: 'pan_card',
      documentNumber: 'ABCDE9999K',
      consentAccepted: true,
      purpose: 'Transaction compliance check',
      simulatedContent: 'SENSITIVE-PAN-IMAGE-BYTES',
    },
  });
  assert.equal(kycRes.status, 201);
  assert.equal(kycRes.json.data.document_number_masked, '******999K');

  // Ordinary broker CANNOT list or download buyer KYC
  const brokerKycList = await api('/kyc/admin', { token: brokerCAuth.accessToken });
  assert.equal(brokerKycList.status, 403);
  const brokerKycDownload = await api(`/kyc/${kycRes.json.data.id}/download`, {
    token: brokerCAuth.accessToken,
  });
  assert.equal(brokerKycDownload.status, 403);

  // Authorized Admin CAN decrypt & download KYC
  const adminDownload = await api(`/kyc/${kycRes.json.data.id}/download`, {
    token: adminAuth.accessToken,
  });
  assert.equal(adminDownload.status, 200);
  assert.equal(adminDownload.buffer?.toString('utf8'), 'SENSITIVE-PAN-IMAGE-BYTES');
});

test('4. End-to-End Deal, Duplicate Prevention, Commission Math & 3-Level Referral Rewards', async () => {
  const buyerAuth = await login('vikram.patel@example.com', 'Buyer@1234', 'buyer');
  const brokerCAuth = await login('broker_c', 'Broker@1234', 'broker');
  const brokerBAuth = await login('broker_b', 'Broker@1234', 'broker');
  const brokerAAuth = await login('broker_a', 'Broker@1234', 'broker');
  const adminAuth = await login('admin@propertynetwork.in', 'Admin@1234', 'admin');
  const financeAuth = await login('finance@propertynetwork.in', 'Admin@1234', 'admin');

  const prop1Id = '88888888-8888-4888-8888-888888888801'; // Base 90L, Display 1Cr, Min 92L

  // Buyer submits enquiry
  const enqRes = await api('/enquiries', {
    method: 'POST',
    token: buyerAuth.accessToken,
    body: {
      propertyId: prop1Id,
      enquiryType: 'schedule_site_visit',
      message: 'Ready to visit and negotiate.',
      preferredVisitDate: new Date(Date.now() + 86400000).toISOString(),
    },
  });
  assert.equal(enqRes.status, 201);
  const leadId = enqRes.json.data.lead.id;

  // Broker cannot directly mark lead deal_closed without verified transaction
  const prematureClose = await api(`/leads/${leadId}/status`, {
    method: 'PATCH',
    token: brokerCAuth.accessToken,
    body: { status: 'deal_closed' },
  });
  assert.equal(prematureClose.status, 403);

  // Broker requests booking at ₹95,00,000
  const bkgRes = await api('/bookings', {
    method: 'POST',
    token: brokerCAuth.accessToken,
    body: {
      propertyId: prop1Id,
      buyerId: buyerAuth.user.buyerId,
      leadId,
      agreedSalePrice: 9500000,
      bookingAmount: 500000,
    },
  });
  assert.equal(bkgRes.status, 201);
  const bookingId = bkgRes.json.data.id;

  // Duplicate active booking on same property must fail
  const dupBkg = await api('/bookings', {
    method: 'POST',
    token: brokerCAuth.accessToken,
    body: {
      propertyId: prop1Id,
      buyerId: buyerAuth.user.buyerId,
      agreedSalePrice: 9600000,
      bookingAmount: 500000,
    },
  });
  assert.equal(dupBkg.status, 409);

  // Admin verifies booking -> creates Transaction
  const verifyRes = await api(`/bookings/${bookingId}/verify`, {
    method: 'POST',
    token: adminAuth.accessToken,
    body: { approve: true },
  });
  assert.equal(verifyRes.status, 200);
  const txnId = verifyRes.json.data.transaction.id;

  // Registry completion without evidenceVerified=true must fail
  const noEvidence = await api(`/transactions/${txnId}/stage`, {
    method: 'PATCH',
    token: adminAuth.accessToken,
    body: { stage: 'registry_completion', evidenceVerified: false },
  });
  assert.equal(noEvidence.status, 400);

  // Advance stages cleanly
  await api(`/transactions/${txnId}/stage`, {
    method: 'PATCH',
    token: adminAuth.accessToken,
    body: { stage: 'token_payment_confirmation', paymentReference: 'UTR-998877' },
  });
  await api(`/transactions/${txnId}/stage`, {
    method: 'PATCH',
    token: adminAuth.accessToken,
    body: { stage: 'agreement_processing' },
  });

  // Complete registry with verified evidence -> triggers Commission Ledger & 3-Level Referrals
  const completeRes = await api(`/transactions/${txnId}/stage`, {
    method: 'PATCH',
    token: adminAuth.accessToken,
    body: { stage: 'registry_completion', evidenceVerified: true },
  });
  assert.equal(completeRes.status, 200);
  const ledger = completeRes.json.data.commissionLedger;
  assert.ok(ledger);
  assert.equal(Number(ledger.gross_price_difference), 500000);
  assert.equal(Number(ledger.commission_pool), 10000); // 2% of 5,00,000 eligible base
  assert.equal(Number(ledger.direct_broker_gross), 7000); // 70%
  assert.equal(Number(ledger.tax_deduction_tds), 350); // 5% TDS
  assert.equal(Number(ledger.direct_broker_net_payable), 6650);
  assert.equal(Number(ledger.referral_rewards_total), 2000); // 15% (1500) + 5% (500)
  assert.equal(Number(ledger.company_revenue), 1000); // 10%

  // Finance manager approves & marks paid
  const approveRes = await api(`/commissions/admin/${ledger.id}/approve`, {
    method: 'POST',
    token: financeAuth.accessToken,
  });
  assert.equal(approveRes.status, 200);

  const payRes = await api(`/commissions/admin/${ledger.id}/payout`, {
    method: 'POST',
    token: financeAuth.accessToken,
    body: { payoutReference: 'NEFT-2026-0001' },
  });
  assert.equal(payRes.status, 200);
  assert.equal(payRes.json.data.status, 'paid');

  // Verify Level 2 (Broker B) and Level 3 (Broker A) received their paid referral earnings
  const bComm = await api('/commissions/broker', { token: brokerBAuth.accessToken });
  assert.equal(bComm.json.data.referralEarnings.length > 0, true);
  assert.equal(Number(bComm.json.data.referralEarnings[0].net_amount), 1425); // 1500 - 5% TDS

  const aComm = await api('/commissions/broker', { token: brokerAAuth.accessToken });
  assert.equal(aComm.json.data.referralEarnings.length > 0, true);
  assert.equal(Number(aComm.json.data.referralEarnings[0].net_amount), 475); // 500 - 5% TDS

  // Circular referral (Broker C -> Broker A) must be rejected by DB trigger
  const circRes = await api('/brokers/referrals/admin', {
    method: 'POST',
    token: adminAuth.accessToken,
    body: {
      referrerBrokerId: '55555555-5555-4555-8555-555555555503',
      referredBrokerId: '55555555-5555-4555-8555-555555555501',
    },
  });
  assert.equal(circRes.status, 400);
});

test('5. Audited price history, RBAC on reports, and PDF/Excel exports', async () => {
  const adminAuth = await login('admin@propertynetwork.in', 'Admin@1234', 'admin');
  const propMgrAuth = await login('propmanager@propertynetwork.in', 'Admin@1234', 'admin');

  // Price update writes immutable history
  const updRes = await api('/properties/admin/88888888-8888-4888-8888-888888888802/pricing-commission', {
    method: 'PATCH',
    token: adminAuth.accessToken,
    body: {
      publicDisplayPrice: 14800000,
      reason: 'Market index adjustment Q4',
    },
  });
  assert.equal(updRes.status, 200);

  const histRes = await api('/properties/admin/88888888-8888-4888-8888-888888888802/price-history', {
    token: adminAuth.accessToken,
  });
  assert.ok(histRes.json.data.length >= 1);
  assert.equal(histRes.json.data[0].reason, 'Market index adjustment Q4');

  // Property manager CANNOT access commission_expenses report
  const forbiddenRep = await api('/reports/commission_expenses', { token: propMgrAuth.accessToken });
  assert.equal(forbiddenRep.status, 403);

  // Admin exports PDF & XLSX reports
  const pdfRes = await api('/reports/inventory?format=pdf', { token: adminAuth.accessToken });
  assert.equal(pdfRes.status, 200);
  assert.ok(pdfRes.buffer!.subarray(0, 4).toString('ascii') === '%PDF');

  const xlsxRes = await api('/reports/commission_expenses?format=xlsx', { token: adminAuth.accessToken });
  assert.equal(xlsxRes.status, 200);
  assert.ok(xlsxRes.buffer!.subarray(0, 2).toString('ascii') === 'PK');
});
