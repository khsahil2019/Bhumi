import { apiRequest, escHtml, formatINR, store } from './api.js';

let tempTwoFaToken = '';
let invChartInstance = null;
let finChartInstance = null;
let propStatusFilter = 'all';
let brokerStatusFilter = 'all';
let globalQuery = '';

let cachedData = {
  dashboard: null,
  properties: [],
  owners: [],
  brokers: [],
  referrals: [],
  ranks: [],
  leads: [],
  visits: [],
  bookings: [],
  transactions: [],
  commissions: [],
  gifts: [],
  kyc: [],
  settings: null,
};

function showToast(message, variant = 'primary') {
  const live = document.getElementById('live-status');
  live.textContent = message;
  const container = document.getElementById('toast-container');
  const el = document.createElement('div');
  el.className = `toast align-items-center text-bg-${variant} border-0 show`;
  el.innerHTML = `<div class="d-flex"><div class="toast-body">${escHtml(message)}</div><button type="button" class="btn-close btn-close-white me-2 m-auto" aria-label="Close notification"></button></div>`;
  el.querySelector('.btn-close').addEventListener('click', () => el.remove());
  container.appendChild(el);
  setTimeout(() => el.remove(), 4200);
}

function statusBadge(status) {
  const map = {
    active: ['success', 'bi-check-circle'],
    approved: ['success', 'bi-check-circle'],
    verified: ['success', 'bi-patch-check'],
    paid: ['success', 'bi-cash-stack'],
    delivered: ['success', 'bi-gift'],
    assigned: ['info', 'bi-person-check'],
    rescheduled: ['info', 'bi-calendar-event'],
    registry_completion: ['success', 'bi-check2-all'],
    commission_payout: ['success', 'bi-cash'],
    pending_verification: ['warning', 'bi-hourglass-split'],
    pending_approval: ['warning', 'bi-hourglass-split'],
    new_admin_review: ['warning', 'bi-inbox'],
    on_hold: ['warning', 'bi-pause-circle'],
    pending: ['warning', 'bi-clock'],
    requested: ['warning', 'bi-envelope-exclamation'],
    reserved: ['info', 'bi-bookmark-check'],
    sold: ['primary', 'bi-award'],
    suspended: ['danger', 'bi-slash-circle'],
    rejected: ['danger', 'bi-x-circle'],
    cancelled: ['danger', 'bi-x-circle'],
  };
  const [cls, icon] = map[status] || ['secondary', 'bi-dot'];
  return `<span class="badge text-bg-${cls}"><i class="bi ${icon} me-1" aria-hidden="true"></i>${escHtml(String(status || '').replaceAll('_', ' '))}</span>`;
}

function showSection(sectionId) {
  document.querySelectorAll('.dashboard-section').forEach((s) => s.classList.add('d-none'));
  document.getElementById(`section-${sectionId}`).classList.remove('d-none');
  document.querySelectorAll('#sidebar-nav .nav-link').forEach((btn) => {
    const active = btn.dataset.section === sectionId;
    btn.classList.toggle('active', active);
    if (active) btn.setAttribute('aria-current', 'page');
    else btn.removeAttribute('aria-current');
  });
  document.getElementById('app-sidebar').classList.remove('open');
}

function openDialog(id) {
  document.getElementById(id).showModal();
}

function closeAllDialogs() {
  document.querySelectorAll('dialog[open]').forEach((d) => d.close());
}

function matchesSearch(rowObj) {
  if (!globalQuery) return true;
  return JSON.stringify(rowObj).toLowerCase().includes(globalQuery);
}

// ============================================================================
// DATA LOADERS & RENDERERS
// ============================================================================

async function loadAllData() {
  try {
    const [
      dashRes,
      notiRes,
      propRes,
      ownerRes,
      brokerRes,
      refRes,
      rankRes,
      leadRes,
      visitRes,
      bkgRes,
      txnRes,
      commRes,
      giftRes,
      kycRes,
      auditRes,
      settingsRes,
    ] = await Promise.allSettled([
      apiRequest('/admin/dashboard'),
      apiRequest('/notifications'),
      apiRequest('/properties/admin'),
      apiRequest('/properties/admin/owners'),
      apiRequest('/brokers/admin'),
      apiRequest('/brokers/referrals/admin'),
      apiRequest('/brokers/ranks'),
      apiRequest('/leads/admin'),
      apiRequest('/leads/admin/visits'),
      apiRequest('/bookings'),
      apiRequest('/transactions'),
      apiRequest('/commissions/admin'),
      apiRequest('/brokers/gifts'),
      apiRequest('/kyc/admin'),
      apiRequest('/admin/audit-logs?limit=40'),
      apiRequest('/admin/settings'),
    ]);

    if (dashRes.status === 'fulfilled') {
      cachedData.dashboard = dashRes.value.data;
      renderOverviewKPIs(dashRes.value.data);
      renderOverviewCharts(dashRes.value.data);
    }
    if (notiRes.status === 'fulfilled') renderNotifications(notiRes.value.data);
    if (propRes.status === 'fulfilled') {
      cachedData.properties = propRes.value.data;
      renderProperties();
    }
    if (ownerRes.status === 'fulfilled') {
      cachedData.owners = ownerRes.value.data;
      populateOwnerDropdown();
    }
    if (brokerRes.status === 'fulfilled') {
      cachedData.brokers = brokerRes.value.data;
      renderBrokers();
      populateBrokerDropdowns();
    }
    if (refRes.status === 'fulfilled') {
      cachedData.referrals = refRes.value.data;
      renderReferrals();
      renderReferralTreeVisual();
    }
    if (rankRes.status === 'fulfilled') {
      cachedData.ranks = rankRes.value.data;
      renderRanks();
    }
    if (leadRes.status === 'fulfilled') {
      cachedData.leads = leadRes.value.data;
      renderLeads();
    }
    if (visitRes.status === 'fulfilled') {
      cachedData.visits = visitRes.value.data;
      renderVisits();
    }
    if (bkgRes.status === 'fulfilled') {
      cachedData.bookings = bkgRes.value.data;
      renderBookings();
    }
    if (txnRes.status === 'fulfilled') {
      cachedData.transactions = txnRes.value.data;
      renderTransactions();
    }
    if (commRes.status === 'fulfilled') {
      cachedData.commissions = commRes.value.data;
      renderCommissions();
    }
    if (giftRes.status === 'fulfilled') {
      cachedData.gifts = giftRes.value.data;
      renderGifts();
    }
    if (kycRes.status === 'fulfilled') {
      cachedData.kyc = kycRes.value.data;
      renderKyc();
    }
    if (auditRes.status === 'fulfilled') {
      renderAuditLogs(auditRes.value.data);
    }
    if (settingsRes.status === 'fulfilled' && settingsRes.value.data) {
      cachedData.settings = settingsRes.value.data;
      populateCommercialSettings(settingsRes.value.data);
    }

    updateSidebarBadgesAndActionQueue();
  } catch (err) {
    showToast(err.message, 'danger');
  }
}

function updateSidebarBadgesAndActionQueue() {
  const pendingProps = cachedData.properties.filter((p) => p.status === 'pending_verification').length;
  const pendingBrokers = cachedData.brokers.filter((b) => b.user_status === 'pending_approval').length;
  const pendingBookings = cachedData.bookings.filter((b) => b.status === 'requested').length;
  const pendingKyc = cachedData.kyc.filter((k) => k.verification_status === 'pending').length;

  const setBadge = (id, count) => {
    const el = document.getElementById(id);
    if (!el) return;
    el.textContent = String(count);
    el.classList.toggle('d-none', count === 0);
  };
  setBadge('badge-pending-props', pendingProps);
  setBadge('badge-pending-brokers', pendingBrokers);
  setBadge('badge-pending-bookings', pendingBookings);
  setBadge('badge-pending-kyc', pendingKyc);

  const queue = [
    ['Properties Awaiting Verification', pendingProps, 'properties', 'bi-building-check'],
    ['Brokers Pending Approval', pendingBrokers, 'brokers', 'bi-person-check'],
    ['Booking Requests to Verify', pendingBookings, 'deals', 'bi-file-earmark-check'],
    ['KYC Documents in Queue', pendingKyc, 'kyc', 'bi-shield-check'],
  ];

  const queueEl = document.getElementById('overview-action-queue');
  queueEl.innerHTML = queue
    .map(
      ([label, cnt, sec, icon]) => `
      <div class="d-flex justify-content-between align-items-center p-2 rounded-3 border bg-light">
        <div class="small fw-medium">
          <i class="bi ${icon} text-navy me-2" aria-hidden="true"></i>${escHtml(label)}
        </div>
        <div class="d-flex align-items-center gap-2">
          <span class="badge ${cnt > 0 ? 'bg-gold text-navy' : 'text-bg-secondary'}">${cnt}</span>
          <button type="button" class="btn btn-sm btn-outline-primary py-0 px-2 btn-jump-section" data-section="${sec}">Open</button>
        </div>
      </div>`
    )
    .join('');
}

function renderOverviewKPIs(d) {
  const cards = [
    ['Total Properties', d.total_properties, '', 'bi-buildings'],
    ['Active Listings', d.active_properties, '', 'bi-check2-circle'],
    ['Sold Properties', d.sold_properties, 'gold-accent', 'bi-award'],
    ['Registered Buyers', d.total_buyers, '', 'bi-people'],
    ['Brokers (Active/Total)', `${d.active_brokers} / ${d.total_brokers}`, '', 'bi-person-badge'],
    ['Pending / Total Leads', `${d.pending_leads} / ${d.total_leads}`, '', 'bi-funnel'],
    ['Completed Deals', d.completed_deals, 'gold-accent', 'bi-handshake'],
    ['Commission Pool', formatINR(d.total_commissions), 'gold-accent', 'bi-cash-coin'],
    ['Pending Payouts', formatINR(d.pending_payouts), '', 'bi-hourglass-split'],
    ['Referral Rewards', formatINR(d.referral_rewards), '', 'bi-diagram-3'],
    ['Company Revenue', formatINR(d.company_revenue), 'gold-accent', 'bi-bank'],
    ['Total Sales Volume', formatINR(d.total_sales_volume), 'gold-accent', 'bi-graph-up-arrow'],
  ];
  document.getElementById('kpi-grid').innerHTML = cards
    .map(
      ([label, val, cls, icon]) => `
      <div class="col-6 col-md-4 col-xl-3">
        <div class="kpi-card ${cls}">
          <div>
            <div class="small text-muted fw-medium">${escHtml(label)}</div>
            <div class="kpi-value mt-1">${escHtml(val)}</div>
          </div>
          <span class="kpi-icon"><i class="bi ${icon}" aria-hidden="true"></i></span>
        </div>
      </div>`
    )
    .join('');
}

function renderOverviewCharts(d) {
  if (!window.Chart) return;

  const invCtx = document.getElementById('chart-inventory');
  if (invCtx) {
    if (invChartInstance) invChartInstance.destroy();
    const other = Math.max(
      0,
      Number(d.total_properties || 0) -
        Number(d.active_properties || 0) -
        Number(d.sold_properties || 0) -
        Number(d.pending_verification || 0)
    );
    invChartInstance = new window.Chart(invCtx, {
      type: 'doughnut',
      data: {
        labels: ['Active', 'Pending Verify', 'Sold', 'Draft / Other'],
        datasets: [
          {
            data: [
              Number(d.active_properties || 0),
              Number(d.pending_verification || 0),
              Number(d.sold_properties || 0),
              other,
            ],
            backgroundColor: ['#0F2544', '#C9A227', '#198754', '#94A3B8'],
            borderWidth: 0,
          },
        ],
      },
      options: {
        responsive: true,
        maintainAspectRatio: false,
        plugins: { legend: { position: 'bottom' } },
      },
    });
  }

  const finCtx = document.getElementById('chart-financials');
  if (finCtx) {
    if (finChartInstance) finChartInstance.destroy();
    finChartInstance = new window.Chart(finCtx, {
      type: 'bar',
      data: {
        labels: ['Pool', 'Pending', 'Referrals', 'Company Rev'],
        datasets: [
          {
            label: 'INR (₹)',
            data: [
              Number(d.total_commissions || 0),
              Number(d.pending_payouts || 0),
              Number(d.referral_rewards || 0),
              Number(d.company_revenue || 0),
            ],
            backgroundColor: ['#0F2544', '#E4C04A', '#1B3B6B', '#C9A227'],
            borderRadius: 6,
          },
        ],
      },
      options: {
        responsive: true,
        maintainAspectRatio: false,
        plugins: { legend: { display: false } },
      },
    });
  }
}

function renderNotifications(items) {
  const el = document.getElementById('overview-notifications');
  if (!items.length) {
    el.innerHTML = '<p class="text-muted small mb-0">No notifications yet.</p>';
    return;
  }
  el.innerHTML = items
    .slice(0, 10)
    .map(
      (n) => `
      <div class="border-bottom pb-2 mb-2">
        <div class="d-flex justify-content-between">
          <strong class="small text-navy">${escHtml(n.title)}</strong>
          <span class="text-muted" style="font-size:0.72rem">${new Date(n.created_at).toLocaleDateString()}</span>
        </div>
        <div class="small text-muted">${escHtml(n.body)}</div>
      </div>`
    )
    .join('');
}

function renderProperties() {
  const list = cachedData.properties.filter(
    (p) => (propStatusFilter === 'all' || p.status === propStatusFilter) && matchesSearch(p)
  );
  document.getElementById('properties-table-body').innerHTML = list
    .map(
      (p) => `
      <tr>
        <td>
          <div class="fw-semibold text-navy">${escHtml(p.property_code)}</div>
          <div class="small">${escHtml(p.title)}</div>
          <span class="badge text-bg-light border">${escHtml(p.category.replaceAll('_', ' '))}</span>
        </td>
        <td class="small">${escHtml(p.locality)}, ${escHtml(p.city)}<div class="text-muted">${escHtml(p.exact_plot_number || '')}</div></td>
        <td class="small">${escHtml(p.owner_name || 'Unlinked')}<div class="text-muted">${escHtml(p.owner_phone || '')}</div></td>
        <td class="small">
          <div>Display: <strong>${formatINR(p.public_display_price)}</strong></div>
          <div class="text-muted">Base: ${formatINR(p.broker_base_price)}</div>
        </td>
        <td>${statusBadge(p.status)} ${p.is_featured ? '<span class="badge bg-gold text-navy ms-1">Featured</span>' : ''}</td>
        <td class="small">${(p.assigned_brokers || []).map((b) => `<span class="badge text-bg-secondary me-1">${escHtml(b.broker_code)}</span>`).join('') || '<span class="text-muted">None</span>'}</td>
        <td>
          <div class="btn-group btn-group-sm">
            ${p.status === 'pending_verification' ? `<button type="button" class="btn btn-outline-success btn-prop-approve" data-id="${p.id}">Approve</button>` : ''}
            <button type="button" class="btn btn-outline-primary btn-prop-pricing" data-id="${p.id}">Price/Rule</button>
            <button type="button" class="btn btn-outline-secondary btn-prop-history" data-id="${p.id}">History</button>
            <button type="button" class="btn btn-outline-dark btn-prop-assign" data-id="${p.id}">Assign</button>
            <button type="button" class="btn btn-outline-warning btn-prop-owner-grant" data-id="${p.id}">Owner Access</button>
          </div>
        </td>
      </tr>`
    )
    .join('') || '<tr><td colspan="7" class="text-center text-muted py-3">No matching properties.</td></tr>';
}

function renderBrokers() {
  const list = cachedData.brokers.filter(
    (b) => (brokerStatusFilter === 'all' || b.user_status === brokerStatusFilter) && matchesSearch(b)
  );
  document.getElementById('brokers-table-body').innerHTML = list
    .map(
      (b) => `
      <tr>
        <td><div class="fw-semibold text-navy">${escHtml(b.full_name)}</div><div class="small text-muted">${escHtml(b.broker_code)} (${escHtml(b.username)})</div></td>
        <td><span class="badge bg-gold text-navy">${escHtml(b.rank_name || 'Bronze')}</span> ${statusBadge(b.kyc_status)}</td>
        <td class="small">${escHtml(b.referrer_name || 'Direct')}</td>
        <td class="small">${b.assigned_properties_count} props / ${b.closed_deals_count} closed</td>
        <td class="small fw-semibold">${formatINR(b.total_commission)}</td>
        <td>${statusBadge(b.user_status)}</td>
        <td>
          <div class="btn-group btn-group-sm">
            ${b.user_status !== 'active' ? `<button type="button" class="btn btn-outline-success btn-brk-status" data-id="${b.id}" data-status="active">Approve</button>` : ''}
            ${b.user_status === 'active' ? `<button type="button" class="btn btn-outline-danger btn-brk-status" data-id="${b.id}" data-status="suspended">Suspend</button>` : ''}
            <button type="button" class="btn btn-outline-primary btn-brk-eval" data-id="${b.id}">Eval Rank</button>
          </div>
        </td>
      </tr>`
    )
    .join('') || '<tr><td colspan="7" class="text-center text-muted py-3">No matching brokers.</td></tr>';
}

function renderReferralTreeVisual() {
  const container = document.getElementById('referral-tree-visual');
  if (!container) return;
  const approvedRefs = cachedData.referrals.filter((r) => r.status === 'approved');
  if (!approvedRefs.length) {
    container.innerHTML = '<div class="col-12 text-muted small">No approved referral chains yet.</div>';
    return;
  }

  // Group into visual upline chains
  const byReferred = new Map(approvedRefs.map((r) => [r.referred_broker_id, r]));
  const chains = approvedRefs.map((r) => {
    const parent = byReferred.get(r.referrer_broker_id);
    return parent
      ? {
          l3: `${parent.referrer_name} (${parent.referrer_code})`,
          l2: `${r.referrer_name} (${r.referrer_code})`,
          l1: `${r.referred_name} (${r.referred_code})`,
        }
      : {
          l3: null,
          l2: `${r.referrer_name} (${r.referrer_code})`,
          l1: `${r.referred_name} (${r.referred_code})`,
        };
  });

  container.innerHTML = chains
    .map(
      (c) => `
      <div class="col-md-6">
        <div class="referral-chain-card small">
          <div class="fw-bold text-navy mb-2">Approved Earning Chain</div>
          <div class="d-flex flex-wrap align-items-center gap-2">
            ${c.l3 ? `<span class="badge bg-navy text-gold">L3 (5%): ${escHtml(c.l3)}</span> <i class="bi bi-arrow-right" aria-hidden="true"></i>` : ''}
            <span class="badge bg-secondary">L2 (15%): ${escHtml(c.l2)}</span>
            <i class="bi bi-arrow-right" aria-hidden="true"></i>
            <span class="badge bg-gold text-navy fw-bold">L1 Seller (70%): ${escHtml(c.l1)}</span>
          </div>
        </div>
      </div>`
    )
    .join('');
}

function renderReferrals() {
  document.getElementById('referrals-table-body').innerHTML = cachedData.referrals
    .map(
      (r) => `
      <tr>
        <td class="small"><strong>${escHtml(r.referrer_name)}</strong> (${escHtml(r.referrer_code)})</td>
        <td class="small"><strong>${escHtml(r.referred_name)}</strong> (${escHtml(r.referred_code)})</td>
        <td>${statusBadge(r.status)}</td>
        <td>
          ${r.status === 'pending' ? `<button type="button" class="btn btn-sm btn-outline-success btn-ref-status" data-id="${r.id}" data-status="approved">Approve</button>` : ''}
          ${r.status === 'approved' ? `<button type="button" class="btn btn-sm btn-outline-danger btn-ref-status" data-id="${r.id}" data-status="revoked">Revoke</button>` : ''}
        </td>
      </tr>`
    )
    .join('');
}

function renderRanks() {
  document.getElementById('ranks-table-body').innerHTML = cachedData.ranks
    .map(
      (rk) => `
      <tr>
        <td class="fw-bold text-navy">${escHtml(rk.name)}</td>
        <td>${rk.min_completed_deals}</td>
        <td>${formatINR(rk.min_sales_volume)}</td>
        <td>${rk.commission_bonus_pct}%</td>
        <td class="small">${escHtml(rk.gift_eligibility_rules?.gift || '-')}</td>
      </tr>`
    )
    .join('');
}

function renderLeads() {
  const list = cachedData.leads.filter(matchesSearch);
  document.getElementById('leads-table-body').innerHTML = list
    .map(
      (l) => `
      <tr>
        <td class="fw-semibold text-navy">${escHtml(l.lead_code)}</td>
        <td class="small">${escHtml(l.buyer_name)}<div class="text-muted">${escHtml(l.buyer_phone)}</div></td>
        <td class="small">${escHtml(l.property_code)} - ${escHtml(l.property_title)}</td>
        <td><span class="badge text-bg-light border">${escHtml((l.source || 'buyer_enquiry').replaceAll('_', ' '))}</span></td>
        <td class="small">${escHtml(l.broker_name || 'Unassigned (Admin Review)')}</td>
        <td>${statusBadge(l.status)}</td>
        <td>
          <select class="form-select form-select-sm lead-assign-select" data-lead-id="${l.id}" aria-label="Assign broker for ${escHtml(l.lead_code)}">
            <option value="">Assign broker...</option>
            ${cachedData.brokers
              .filter((b) => b.user_status === 'active')
              .map((b) => `<option value="${b.id}" ${b.id === l.assigned_broker_id ? 'selected' : ''}>${escHtml(b.full_name)}</option>`)
              .join('')}
          </select>
        </td>
      </tr>`
    )
    .join('') || '<tr><td colspan="7" class="text-center text-muted py-3">No leads recorded yet.</td></tr>';
}

function renderVisits() {
  const tbody = document.getElementById('visits-table-body');
  if (!tbody) return;
  const list = cachedData.visits.filter(matchesSearch);
  tbody.innerHTML = list
    .map(
      (v) => `
      <tr>
        <td class="small fw-semibold">${escHtml(v.property_code)} - ${escHtml(v.property_title)}</td>
        <td class="small">${escHtml(v.lead_code)} &bull; ${escHtml(v.buyer_name)}<div class="text-muted">${escHtml(v.buyer_phone)}</div></td>
        <td class="small">${escHtml(v.broker_name || 'Pending Assignment')}</td>
        <td class="small text-nowrap">${new Date(v.requested_date || v.scheduled_at).toLocaleString()}</td>
        <td>${v.exact_location_released ? '<span class="badge text-bg-success">Released</span>' : '<span class="badge text-bg-secondary">Locked</span>'}</td>
        <td>${statusBadge(v.status)}</td>
        <td>
          <div class="btn-group btn-group-sm">
            ${v.status === 'requested' ? `<button type="button" class="btn btn-success btn-visit-review" data-id="${v.id}" data-status="approved">Approve &amp; Release</button>` : ''}
            ${['requested', 'approved', 'scheduled'].includes(v.status) ? `<button type="button" class="btn btn-outline-primary btn-visit-reschedule" data-id="${v.id}">Reschedule</button>` : ''}
            ${v.status === 'requested' ? `<button type="button" class="btn btn-outline-danger btn-visit-review" data-id="${v.id}" data-status="rejected">Reject</button>` : ''}
          </div>
        </td>
      </tr>`
    )
    .join('') || '<tr><td colspan="7" class="text-center text-muted py-3">No site visit requests yet.</td></tr>';
}

function populateCommercialSettings(s) {
  if (!s) return;
  document.getElementById('cs-direct').value = s.default_direct_broker_pct ?? 50;
  document.getElementById('cs-admin').value = s.default_admin_share_pct ?? 40;
  document.getElementById('cs-l1').value = s.default_level1_referral_pct ?? 5;
  document.getElementById('cs-l2').value = s.default_level2_referral_pct ?? 5;
  document.getElementById('cs-expense').value = s.expense_treatment || 'deduct_before_distribution';
  document.getElementById('cs-payout').value = s.payout_timing || 'after_full_owner_settlement';
}

function renderBookings() {
  document.getElementById('bookings-table-body').innerHTML = cachedData.bookings
    .filter(matchesSearch)
    .map(
      (b) => `
      <tr>
        <td class="fw-semibold text-navy">${escHtml(b.booking_code)}</td>
        <td class="small">${escHtml(b.property_code)} - ${escHtml(b.property_title)}</td>
        <td class="small">${escHtml(b.buyer_name)}</td>
        <td class="small">${escHtml(b.broker_name)}</td>
        <td class="fw-semibold">${formatINR(b.agreed_sale_price)}</td>
        <td>${formatINR(b.booking_amount)}</td>
        <td>${statusBadge(b.status)}</td>
        <td>
          ${b.status === 'requested' ? `
            <button type="button" class="btn btn-sm btn-success btn-bkg-verify" data-id="${b.id}" data-approve="true">Verify &amp; Create Deal</button>
            <button type="button" class="btn btn-sm btn-outline-danger btn-bkg-verify" data-id="${b.id}" data-approve="false">Reject</button>
          ` : '-'}
        </td>
      </tr>`
    )
    .join('');
}

function renderTransactions() {
  document.getElementById('transactions-table-body').innerHTML = cachedData.transactions
    .filter(matchesSearch)
    .map(
      (t) => `
      <tr>
        <td class="fw-semibold text-navy">${escHtml(t.transaction_code)}</td>
        <td class="small">${escHtml(t.property_code)}</td>
        <td class="small">${escHtml(t.buyer_name)}</td>
        <td class="small">${escHtml(t.broker_name)}</td>
        <td class="fw-semibold">${formatINR(t.agreed_sale_price)}</td>
        <td>${statusBadge(t.stage)}</td>
        <td>${t.evidence_verified ? '<span class="badge text-bg-success"><i class="bi bi-check2 me-1" aria-hidden="true"></i>Verified</span>' : '<span class="badge text-bg-secondary">Pending</span>'}</td>
        <td>
          ${t.stage === 'admin_verification' ? `<button type="button" class="btn btn-sm btn-outline-primary btn-txn-stage" data-id="${t.id}" data-stage="token_payment_confirmation">Confirm Token</button>` : ''}
          ${t.stage === 'token_payment_confirmation' ? `<button type="button" class="btn btn-sm btn-outline-primary btn-txn-stage" data-id="${t.id}" data-stage="agreement_processing">Agreement</button>` : ''}
          ${t.stage === 'agreement_processing' ? `<button type="button" class="btn btn-sm btn-success btn-open-complete-deal" data-id="${t.id}">Verify &amp; Complete</button>` : ''}
        </td>
      </tr>`
    )
    .join('');

  document.getElementById('overview-txns-body').innerHTML = cachedData.transactions
    .slice(0, 6)
    .map(
      (t) => `
      <tr>
        <td class="fw-semibold text-navy">${escHtml(t.transaction_code)}</td>
        <td class="small">${escHtml(t.property_code)}</td>
        <td class="small">${escHtml(t.broker_name)}</td>
        <td class="small fw-semibold">${formatINR(t.agreed_sale_price)}</td>
        <td>${statusBadge(t.stage)}</td>
      </tr>`
    )
    .join('') || '<tr><td colspan="5" class="text-center text-muted py-3">No deals recorded yet.</td></tr>';
}

function renderCommissions() {
  document.getElementById('commissions-table-body').innerHTML = cachedData.commissions
    .filter(matchesSearch)
    .map(
      (c) => `
      <tr>
        <td class="fw-semibold text-navy">${escHtml(c.transaction_code)}</td>
        <td class="small">${escHtml(c.broker_name)} (${escHtml(c.broker_code)})</td>
        <td class="small">${formatINR(c.gross_price_difference)}</td>
        <td class="small">${formatINR(c.commission_pool)}</td>
        <td class="small fw-semibold text-success">${formatINR(c.direct_broker_net_payable)}</td>
        <td class="small">${formatINR(c.referral_rewards_total)} (${(c.referral_rewards || []).length} tiers)</td>
        <td class="small">${formatINR(c.company_revenue)}</td>
        <td>${statusBadge(c.status)}</td>
        <td>
          <div class="btn-group btn-group-sm">
            <button type="button" class="btn btn-outline-secondary btn-comm-breakdown" data-id="${c.id}">Breakdown</button>
            ${c.status === 'pending_approval' || c.status === 'calculated' ? `<button type="button" class="btn btn-outline-success btn-comm-approve" data-id="${c.id}">Approve</button>` : ''}
            ${c.status === 'approved' ? `<button type="button" class="btn btn-gold btn-comm-pay" data-id="${c.id}">Mark Paid</button>` : ''}
          </div>
        </td>
      </tr>`
    )
    .join('') || '<tr><td colspan="9" class="text-center text-muted py-3">No commission entries yet.</td></tr>';
}

function renderGifts() {
  document.getElementById('gifts-table-body').innerHTML = cachedData.gifts
    .map(
      (g) => `
      <tr>
        <td class="small">${escHtml(g.broker_name)}</td>
        <td class="small fw-semibold">${escHtml(g.gift_name)}</td>
        <td class="small">${formatINR(g.estimated_value)}</td>
        <td class="small">${escHtml(g.eligibility_reason)}</td>
        <td>${statusBadge(g.status)}</td>
        <td>
          ${g.status === 'pending_approval' ? `<button type="button" class="btn btn-sm btn-outline-success btn-gift-approve" data-id="${g.id}">Approve Budget</button>` : ''}
        </td>
      </tr>`
    )
    .join('') || '<tr><td colspan="6" class="text-center text-muted py-3">No gift rewards triggered yet.</td></tr>';
}

function renderKyc() {
  document.getElementById('kyc-table-body').innerHTML = cachedData.kyc
    .filter(matchesSearch)
    .map(
      (k) => `
      <tr>
        <td class="small"><strong>${escHtml(k.full_name)}</strong><div class="text-muted">${escHtml(k.phone || k.email)}</div></td>
        <td>${escHtml(k.user_role)}</td>
        <td>${escHtml(k.document_type.replaceAll('_', ' '))}</td>
        <td><code>${escHtml(k.document_number_masked || '****')}</code></td>
        <td class="small">${new Date(k.retention_until).toLocaleDateString()}</td>
        <td>${statusBadge(k.verification_status)}</td>
        <td>
          ${k.verification_status === 'pending' ? `
            <button type="button" class="btn btn-sm btn-outline-success btn-kyc-review" data-id="${k.id}" data-status="verified">Verify</button>
            <button type="button" class="btn btn-sm btn-outline-danger btn-kyc-review" data-id="${k.id}" data-status="rejected">Reject</button>
          ` : '-'}
        </td>
      </tr>`
    )
    .join('') || '<tr><td colspan="7" class="text-center text-muted py-3">No KYC submissions.</td></tr>';
}

function renderAuditLogs(logs) {
  document.getElementById('audit-table-body').innerHTML = logs
    .filter(matchesSearch)
    .map(
      (a) => `
      <tr>
        <td class="small text-nowrap">${new Date(a.created_at).toLocaleString()}</td>
        <td class="small">${escHtml(a.actor_name || a.actor_email || 'System')}</td>
        <td class="small">${escHtml(a.actor_role || '-')}</td>
        <td><code>${escHtml(a.action)}</code></td>
        <td class="small">${escHtml(a.entity_type)}</td>
        <td class="small">${escHtml(a.reason || '-')}</td>
      </tr>`
    )
    .join('');
}

function populateOwnerDropdown() {
  const sel = document.getElementById('p-owner');
  sel.innerHTML = '<option value="">-- Select Owner --</option>' +
    cachedData.owners.map((o) => `<option value="${o.id}">${escHtml(o.full_name)} (${escHtml(o.phone)})</option>`).join('');
}

function populateBrokerDropdowns() {
  const opts = cachedData.brokers
    .filter((b) => b.user_status === 'active')
    .map((b) => `<option value="${b.id}">${escHtml(b.full_name)} (${escHtml(b.broker_code)})</option>`)
    .join('');
  document.getElementById('ab-broker').innerHTML = opts;
  const ogBroker = document.getElementById('og-broker');
  if (ogBroker) ogBroker.innerHTML = opts;
  document.getElementById('b-ref').innerHTML = '<option value="">-- No Referrer (Direct) --</option>' + opts;
  document.getElementById('r-parent').innerHTML = opts;
  document.getElementById('r-child').innerHTML = cachedData.brokers
    .map((b) => `<option value="${b.id}">${escHtml(b.full_name)} (${escHtml(b.broker_code)})</option>`)
    .join('');
}

async function previewReport(type) {
  try {
    const res = await apiRequest(`/reports/${type}?format=json`);
    const r = res.data;
    document.getElementById('report-preview-title').textContent = r.title;
    const thead = `<thead><tr>${r.columns.map((c) => `<th scope="col">${escHtml(c.replaceAll('_', ' '))}</th>`).join('')}</tr></thead>`;
    const tbody = `<tbody>${r.rows.map((row) => `<tr>${r.columns.map((c) => `<td class="small">${escHtml(row[c] ?? '-')}</td>`).join('')}</tr>`).join('')}</tbody>`;
    document.getElementById('report-preview-table').innerHTML = thead + tbody;
  } catch (err) {
    showToast(err.message, 'danger');
  }
}

async function downloadReport(type, format) {
  try {
    const res = await apiRequest(`/reports/${type}?format=${format}`, { rawResponse: true });
    const blob = await res.blob();
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = `property-network-${type}.${format === 'pdf' ? 'pdf' : 'xlsx'}`;
    a.click();
    URL.revokeObjectURL(url);
  } catch (err) {
    showToast(err.message, 'danger');
  }
}

// ============================================================================
// AUTHENTICATION & EVENT WIRING
// ============================================================================

function enterAuthenticatedShell(user) {
  document.getElementById('login-view').classList.add('d-none');
  document.getElementById('app-shell').classList.remove('d-none');
  document.getElementById('admin-name-display').textContent = user.fullName || 'Admin';
  document.getElementById('admin-email-display').textContent = user.email || '';
  document.getElementById('current-role-badge').textContent = String(user.role || 'ADMIN').replaceAll('_', ' ').toUpperCase();
  loadAllData();
  previewReport('inventory');
}

document.getElementById('toggle-pw-btn').addEventListener('click', (e) => {
  const input = document.getElementById('login-password');
  const show = input.type === 'password';
  input.type = show ? 'text' : 'password';
  e.currentTarget.setAttribute('aria-pressed', String(show));
});

document.querySelectorAll('.quick-role-btn').forEach((btn) => {
  btn.addEventListener('click', () => {
    document.getElementById('login-email').value = btn.dataset.email;
    document.getElementById('login-password').value = 'Admin@1234';
  });
});

document.getElementById('login-form').addEventListener('submit', async (e) => {
  e.preventDefault();
  const fd = new FormData(e.target);
  try {
    const res = await apiRequest('/auth/login', {
      method: 'POST',
      body: JSON.stringify({
        identifier: fd.get('identifier'),
        password: fd.get('password'),
        portal: 'admin',
      }),
    });
    if (res.data.requiresTwoFactor) {
      tempTwoFaToken = res.data.tempToken;
      document.getElementById('twofa-panel').classList.remove('d-none');
      document.getElementById('twofa-hint').textContent = res.data.devOtp
        ? `Enter OTP code (Dev OTP: ${res.data.devOtp})`
        : 'Enter the 6-digit OTP sent to your verified device.';
      document.getElementById('twofa-code').focus();
      return;
    }
    store.token = res.data.accessToken;
    store.user = res.data.user;
    enterAuthenticatedShell(res.data.user);
  } catch (err) {
    showToast(err.message, 'danger');
  }
});

document.getElementById('twofa-form').addEventListener('submit', async (e) => {
  e.preventDefault();
  const code = document.getElementById('twofa-code').value;
  try {
    const res = await apiRequest('/auth/admin/verify-2fa', {
      method: 'POST',
      body: JSON.stringify({ tempToken: tempTwoFaToken, otpCode: code }),
    });
    store.token = res.data.accessToken;
    store.user = res.data.user;
    enterAuthenticatedShell(res.data.user);
  } catch (err) {
    showToast(err.message, 'danger');
  }
});

document.getElementById('btn-logout').addEventListener('click', async () => {
  try { await apiRequest('/auth/logout', { method: 'POST' }); } catch {}
  store.token = '';
  store.user = null;
  location.reload();
});

document.getElementById('sidebar-toggle-btn').addEventListener('click', (e) => {
  const sidebar = document.getElementById('app-sidebar');
  const open = sidebar.classList.toggle('open');
  e.currentTarget.setAttribute('aria-expanded', String(open));
});

document.getElementById('sidebar-nav').addEventListener('click', (e) => {
  const btn = e.target.closest('[data-section]');
  if (btn) showSection(btn.dataset.section);
});

// Global '/' search shortcut & filter binding
const globalSearchEl = document.getElementById('global-search-input');
document.addEventListener('keydown', (e) => {
  if (e.key === '/' && document.activeElement?.tagName !== 'INPUT' && document.activeElement?.tagName !== 'TEXTAREA') {
    e.preventDefault();
    globalSearchEl?.focus();
  }
});
globalSearchEl?.addEventListener('input', () => {
  globalQuery = globalSearchEl.value.trim().toLowerCase();
  renderProperties();
  renderBrokers();
  renderLeads();
  renderBookings();
  renderTransactions();
  renderCommissions();
  renderKyc();
});

document.getElementById('prop-status-filters')?.addEventListener('click', (e) => {
  const btn = e.target.closest('[data-prop-filter]');
  if (!btn) return;
  propStatusFilter = btn.dataset.propFilter;
  document.querySelectorAll('#prop-status-filters .pn-filter-pill').forEach((b) => b.classList.toggle('active', b === btn));
  renderProperties();
});

document.getElementById('broker-status-filters')?.addEventListener('click', (e) => {
  const btn = e.target.closest('[data-brk-filter]');
  if (!btn) return;
  brokerStatusFilter = btn.dataset.brkFilter;
  document.querySelectorAll('#broker-status-filters .pn-filter-pill').forEach((b) => b.classList.toggle('active', b === btn));
  renderBrokers();
});

document.getElementById('btn-refresh-all').addEventListener('click', loadAllData);
document.getElementById('btn-quick-add-prop').addEventListener('click', () => openDialog('dlg-add-property'));
document.getElementById('btn-open-prop-modal').addEventListener('click', () => openDialog('dlg-add-property'));
document.getElementById('btn-open-owner-modal').addEventListener('click', () => openDialog('dlg-add-owner'));
document.getElementById('btn-quick-add-broker').addEventListener('click', () => openDialog('dlg-add-broker'));
document.getElementById('btn-open-broker-modal').addEventListener('click', () => openDialog('dlg-add-broker'));
document.getElementById('btn-open-referral-modal').addEventListener('click', () => openDialog('dlg-link-referral'));
document.getElementById('btn-open-admin-user-modal').addEventListener('click', () => openDialog('dlg-add-admin'));

document.querySelectorAll('.dlg-close-btn').forEach((btn) => {
  btn.addEventListener('click', (e) => e.target.closest('dialog').close());
});

document.getElementById('btn-toggle-2fa').addEventListener('click', async () => {
  const label = document.getElementById('label-2fa');
  const nextState = label.textContent.includes('Off');
  try {
    await apiRequest('/auth/admin/toggle-2fa', {
      method: 'POST',
      body: JSON.stringify({ enabled: nextState }),
    });
    label.textContent = `2FA: ${nextState ? 'On' : 'Off'}`;
    showToast(`Two-Factor Authentication ${nextState ? 'enabled' : 'disabled'}`, 'success');
  } catch (err) {
    showToast(err.message, 'danger');
  }
});

// Forms
document.getElementById('form-add-property').addEventListener('submit', async (e) => {
  e.preventDefault();
  const fd = new FormData(e.target);
  try {
    await apiRequest('/properties/admin', {
      method: 'POST',
      body: JSON.stringify({
        title: fd.get('title'),
        description: fd.get('description'),
        category: fd.get('category'),
        status: fd.get('status'),
        state: fd.get('state'),
        city: fd.get('city'),
        locality: fd.get('locality'),
        pinCode: fd.get('pinCode'),
        approximateLocation: fd.get('approximateLocation'),
        exactPlotNumber: fd.get('exactPlotNumber') || undefined,
        publicDisplayPrice: Number(fd.get('publicDisplayPrice')),
        brokerBasePrice: Number(fd.get('brokerBasePrice')),
        minAcceptablePrice: Number(fd.get('minAcceptablePrice')),
        ownerId: fd.get('ownerId') || undefined,
        isFeatured: fd.get('isFeatured') === 'on',
        isNegotiable: fd.get('isNegotiable') === 'on',
      }),
    });
    closeAllDialogs();
    e.target.reset();
    showToast('Property created successfully', 'success');
    loadAllData();
  } catch (err) {
    showToast(err.message, 'danger');
  }
});

document.getElementById('form-add-owner').addEventListener('submit', async (e) => {
  e.preventDefault();
  const fd = new FormData(e.target);
  try {
    await apiRequest('/properties/admin/owners', {
      method: 'POST',
      body: JSON.stringify({
        fullName: fd.get('fullName'),
        phone: fd.get('phone'),
        email: fd.get('email') || undefined,
        panNumber: fd.get('panNumber') || undefined,
      }),
    });
    closeAllDialogs();
    e.target.reset();
    showToast('Owner added to private vault', 'success');
    loadAllData();
  } catch (err) {
    showToast(err.message, 'danger');
  }
});

document.getElementById('form-pricing-commission').addEventListener('submit', async (e) => {
  e.preventDefault();
  const fd = new FormData(e.target);
  const propId = fd.get('propertyId');
  try {
    await apiRequest(`/properties/admin/${propId}/pricing-commission`, {
      method: 'PATCH',
      body: JSON.stringify({
        publicDisplayPrice: Number(fd.get('publicDisplayPrice')),
        brokerBasePrice: Number(fd.get('brokerBasePrice')),
        minAcceptablePrice: Number(fd.get('minAcceptablePrice')),
        ownerBrokerageAmount: Number(fd.get('ownerBrokerageAmount') || 0),
        brokerageTreatment: fd.get('brokerageTreatment') || 'separate_from_margin',
        reason: fd.get('reason'),
        commissionRule: {
          name: 'Admin Configured Rule',
          calculationBasis: 'eligible_commission_base',
          slabs: [{ min_price: 0, max_price: null, rate_pct: 100 }],
          directBrokerSharePct: Number(fd.get('directBrokerSharePct')),
          level2ReferrerSharePct: Number(fd.get('level2ReferrerSharePct')),
          level3ReferrerSharePct: Number(fd.get('level3ReferrerSharePct')),
          companyReservePct: Number(fd.get('companyReservePct')),
          tdsTaxPct: 5,
        },
      }),
    });
    closeAllDialogs();
    showToast('Pricing & commission rule updated and audited', 'success');
    loadAllData();
  } catch (err) {
    showToast(err.message, 'danger');
  }
});

document.getElementById('form-assign-broker').addEventListener('submit', async (e) => {
  e.preventDefault();
  const fd = new FormData(e.target);
  try {
    await apiRequest(`/properties/admin/${fd.get('propertyId')}/assign-broker`, {
      method: 'POST',
      body: JSON.stringify({
        brokerId: fd.get('brokerId'),
        canViewOwnerDetails: fd.get('canViewOwnerDetails') === 'on',
        canViewDocuments: fd.get('canViewDocuments') === 'on',
      }),
    });
    closeAllDialogs();
    showToast('Broker assigned to property', 'success');
    loadAllData();
  } catch (err) {
    showToast(err.message, 'danger');
  }
});

document.getElementById('form-add-broker').addEventListener('submit', async (e) => {
  e.preventDefault();
  const fd = new FormData(e.target);
  try {
    await apiRequest('/brokers/admin', {
      method: 'POST',
      body: JSON.stringify({
        fullName: fd.get('fullName'),
        username: fd.get('username'),
        email: fd.get('email'),
        phone: fd.get('phone'),
        temporaryPassword: fd.get('temporaryPassword'),
        referrerBrokerId: fd.get('referrerBrokerId') || undefined,
        approveReferralImmediately: fd.get('approveReferralImmediately') === 'on',
      }),
    });
    closeAllDialogs();
    e.target.reset();
    showToast('Broker account created', 'success');
    loadAllData();
  } catch (err) {
    showToast(err.message, 'danger');
  }
});

document.getElementById('form-link-referral').addEventListener('submit', async (e) => {
  e.preventDefault();
  const fd = new FormData(e.target);
  try {
    await apiRequest('/brokers/referrals/admin', {
      method: 'POST',
      body: JSON.stringify({
        referrerBrokerId: fd.get('referrerBrokerId'),
        referredBrokerId: fd.get('referredBrokerId'),
        status: 'approved',
        notes: fd.get('notes') || undefined,
      }),
    });
    closeAllDialogs();
    showToast('Referral relationship linked & approved', 'success');
    loadAllData();
  } catch (err) {
    showToast(err.message, 'danger');
  }
});

document.getElementById('form-add-admin').addEventListener('submit', async (e) => {
  e.preventDefault();
  const fd = new FormData(e.target);
  try {
    await apiRequest('/admin/users', {
      method: 'POST',
      body: JSON.stringify(Object.fromEntries(fd)),
    });
    closeAllDialogs();
    e.target.reset();
    showToast('Admin staff account created', 'success');
    loadAllData();
  } catch (err) {
    showToast(err.message, 'danger');
  }
});

// Delegated Table Actions
document.getElementById('main-content').addEventListener('click', async (e) => {
  const btn = e.target.closest('button');
  if (!btn) return;
  try {
    if (btn.classList.contains('btn-jump-section')) {
      showSection(btn.dataset.section);
    } else if (btn.classList.contains('btn-prop-approve')) {
      await apiRequest(`/properties/admin/${btn.dataset.id}`, {
        method: 'PATCH',
        body: JSON.stringify({ status: 'active' }),
      });
      showToast('Property approved & published to buyers', 'success');
      loadAllData();
    } else if (btn.classList.contains('btn-prop-pricing')) {
      const p = cachedData.properties.find((x) => x.id === btn.dataset.id);
      document.getElementById('pc-prop-id').value = p.id;
      document.getElementById('pc-pub').value = p.public_display_price;
      document.getElementById('pc-base').value = p.broker_base_price;
      document.getElementById('pc-min').value = p.min_acceptable_price;
      openDialog('dlg-pricing-commission');
    } else if (btn.classList.contains('btn-prop-history')) {
      const hRes = await apiRequest(`/properties/admin/${btn.dataset.id}/price-history`);
      const rows = hRes.data || [];
      document.getElementById('price-history-body').innerHTML = rows.length
        ? rows
            .map(
              (h) => `<div class="border-bottom pb-2 mb-2">
                <div class="d-flex justify-content-between"><strong>${escHtml(h.field_changed)}</strong><span class="text-muted">${new Date(h.changed_at).toLocaleString()}</span></div>
                <div class="text-muted">By: ${escHtml(h.admin_name || 'Admin')} &bull; Reason: ${escHtml(h.reason)}</div>
                <div>Prev: ${formatINR(h.previous_value?.publicDisplayPrice)} &rarr; New: <strong>${formatINR(h.new_value?.publicDisplayPrice)}</strong></div>
              </div>`
            )
            .join('')
        : '<p class="text-muted mb-0">No price or commission modifications recorded yet.</p>';
      openDialog('dlg-price-history');
    } else if (btn.classList.contains('btn-prop-assign')) {
      document.getElementById('ab-prop-id').value = btn.dataset.id;
      openDialog('dlg-assign-broker');
    } else if (btn.classList.contains('btn-prop-owner-grant')) {
      document.getElementById('og-prop-id').value = btn.dataset.id;
      await refreshOwnerGrantsModal(btn.dataset.id);
      openDialog('dlg-owner-grant');
    } else if (btn.classList.contains('btn-revoke-owner-grant')) {
      await apiRequest(`/properties/admin/${btn.dataset.propId}/owner-grants/${btn.dataset.grantId}/revoke`, { method: 'POST' });
      showToast('Owner access revoked immediately', 'warning');
      await refreshOwnerGrantsModal(btn.dataset.propId);
      loadAllData();
    } else if (btn.classList.contains('btn-visit-review')) {
      await apiRequest(`/leads/admin/visits/${btn.dataset.id}`, {
        method: 'PATCH',
        body: JSON.stringify({
          status: btn.dataset.status,
          adminNotes: btn.dataset.status === 'rejected' ? 'Rejected by Admin' : 'Approved by Admin & exact location released',
        }),
      });
      showToast(`Site visit ${btn.dataset.status}`, 'success');
      loadAllData();
    } else if (btn.classList.contains('btn-visit-reschedule')) {
      const nextDate = prompt('Enter new ISO/date-time (e.g., 2026-12-12T11:00:00Z):', new Date(Date.now() + 86400000 * 2).toISOString());
      if (!nextDate) return;
      await apiRequest(`/leads/admin/visits/${btn.dataset.id}`, {
        method: 'PATCH',
        body: JSON.stringify({ status: 'rescheduled', approvedDate: new Date(nextDate).toISOString(), adminNotes: 'Rescheduled by Admin' }),
      });
      showToast('Site visit rescheduled & exact location released', 'success');
      loadAllData();
    } else if (btn.classList.contains('btn-open-complete-deal')) {
      document.getElementById('cd-txn-id').value = btn.dataset.id;
      openDialog('dlg-complete-deal');
    } else if (btn.classList.contains('btn-ref-reward-status')) {
      await apiRequest(`/commissions/admin/referrals/${btn.dataset.id}/status`, {
        method: 'PATCH',
        body: JSON.stringify({ status: btn.dataset.status, reason: `Admin updated to ${btn.dataset.status}` }),
      });
      showToast(`Referral reward ${btn.dataset.status}`, 'success');
      loadAllData();
    } else if (btn.classList.contains('btn-brk-status')) {
      await apiRequest(`/brokers/admin/${btn.dataset.id}/status`, {
        method: 'PATCH',
        body: JSON.stringify({ status: btn.dataset.status }),
      });
      showToast(`Broker status updated to ${btn.dataset.status}`, 'success');
      loadAllData();
    } else if (btn.classList.contains('btn-brk-eval')) {
      const res = await apiRequest(`/brokers/ranks/evaluate/${btn.dataset.id}`, { method: 'POST' });
      showToast(`Rank evaluated: ${res.data.currentRank?.name || 'Bronze'}`, 'info');
      loadAllData();
    } else if (btn.classList.contains('btn-ref-status')) {
      await apiRequest(`/brokers/referrals/admin/${btn.dataset.id}`, {
        method: 'PATCH',
        body: JSON.stringify({ status: btn.dataset.status }),
      });
      showToast(`Referral ${btn.dataset.status}`, 'success');
      loadAllData();
    } else if (btn.classList.contains('btn-bkg-verify')) {
      await apiRequest(`/bookings/${btn.dataset.id}/verify`, {
        method: 'POST',
        body: JSON.stringify({ approve: btn.dataset.approve === 'true' }),
      });
      showToast('Booking processed', 'success');
      loadAllData();
    } else if (btn.classList.contains('btn-txn-stage')) {
      await apiRequest(`/transactions/${btn.dataset.id}/stage`, {
        method: 'PATCH',
        body: JSON.stringify({
          stage: btn.dataset.stage,
          evidenceVerified: btn.dataset.evidence === 'true',
        }),
      });
      showToast('Transaction stage updated', 'success');
      loadAllData();
    } else if (btn.classList.contains('btn-comm-breakdown')) {
      const c = cachedData.commissions.find((x) => x.id === btn.dataset.id);
      if (c) {
        const b = c.calculation_breakdown || {};
        const refRows = (c.referral_rewards || []).map((rr) => `
          <div class="list-group-item d-flex justify-content-between align-items-center">
            <span>Tier ${rr.referral_level === 2 ? '1' : '2'} Ref (${escHtml(rr.beneficiary_name)}) ${statusBadge(rr.status)}</span>
            <div class="d-flex align-items-center gap-2">
              <strong>${formatINR(rr.net_amount)}</strong>
              ${rr.status === 'on_hold' ? `<button type="button" class="btn btn-sm btn-outline-success py-0 btn-ref-reward-status" data-id="${rr.id}" data-status="approved">Release</button>` : ''}
            </div>
          </div>`).join('');
        document.getElementById('comm-breakdown-body').innerHTML = `
          <div class="list-group list-group-flush small">
            <div class="list-group-item d-flex justify-content-between"><span>Actual Closing Price</span><strong>${formatINR(c.closing_price)}</strong></div>
            <div class="list-group-item d-flex justify-content-between"><span>Owner Net / Base Price</span><strong>${formatINR(c.broker_base_price)}</strong></div>
            <div class="list-group-item d-flex justify-content-between"><span>1. Gross Price Difference</span><strong>${formatINR(c.gross_price_difference)}</strong></div>
            <div class="list-group-item d-flex justify-content-between"><span>2. Approved Expenses Deducted</span><strong>-${formatINR(c.approved_expenses || 0)}</strong></div>
            <div class="list-group-item d-flex justify-content-between"><span>3. Distributable Pool (${escHtml(b.matchedSlab?.rate_pct ?? '100')}% slab)</span><strong>${formatINR(c.commission_pool)}</strong></div>
            <div class="list-group-item d-flex justify-content-between"><span>4. Direct Broker Gross + Rank Bonus</span><strong>${formatINR(Number(c.direct_broker_gross) + Number(c.rank_bonus_amount || 0))}</strong></div>
            <div class="list-group-item d-flex justify-content-between"><span>5. Referral Rewards (Level 1 + Level 2)</span><strong>${formatINR(c.referral_rewards_total)}</strong></div>
            ${refRows}
            <div class="list-group-item d-flex justify-content-between"><span>6. Admin Share</span><strong>${formatINR(c.company_revenue)}</strong></div>
            <div class="list-group-item d-flex justify-content-between"><span>7. Unallocated Reserve</span><strong>${formatINR(c.unallocated_reserve || 0)}</strong></div>
            <div class="list-group-item d-flex justify-content-between"><span>Separate Owner Brokerage (${escHtml(b.brokerageTreatment || 'separate')})</span><strong>${formatINR(c.owner_brokerage_amount || 0)}</strong></div>
            <div class="list-group-item d-flex justify-content-between text-danger"><span>Taxes (TDS)</span><strong>-${formatINR(c.tax_deduction_tds)}</strong></div>
            <div class="list-group-item d-flex justify-content-between bg-light fw-bold text-navy"><span>Direct Broker Net Payable</span><span>${formatINR(c.direct_broker_net_payable)}</span></div>
          </div>`;
        openDialog('dlg-comm-breakdown');
      }
    } else if (btn.classList.contains('btn-comm-approve')) {
      await apiRequest(`/commissions/admin/${btn.dataset.id}/approve`, { method: 'POST' });
      showToast('Commission & referrals approved', 'success');
      loadAllData();
    } else if (btn.classList.contains('btn-comm-pay')) {
      const ref = prompt('Enter Bank / NEFT Payout Reference:', `NEFT-${Date.now()}`);
      if (!ref) return;
      await apiRequest(`/commissions/admin/${btn.dataset.id}/payout`, {
        method: 'POST',
        body: JSON.stringify({ payoutReference: ref }),
      });
      showToast('Commission payout recorded', 'success');
      loadAllData();
    } else if (btn.classList.contains('btn-gift-approve')) {
      await apiRequest(`/brokers/gifts/admin/${btn.dataset.id}`, {
        method: 'PATCH',
        body: JSON.stringify({ status: 'approved', budgetApproved: true, taxCompliant: true }),
      });
      showToast('Gift reward approved', 'success');
      loadAllData();
    } else if (btn.classList.contains('btn-kyc-review')) {
      await apiRequest(`/kyc/admin/${btn.dataset.id}/review`, {
        method: 'PATCH',
        body: JSON.stringify({
          status: btn.dataset.status,
          rejectionReason: btn.dataset.status === 'rejected' ? 'Document unclear' : undefined,
        }),
      });
      showToast(`KYC marked ${btn.dataset.status}`, 'success');
      loadAllData();
    }
  } catch (err) {
    showToast(err.message, 'danger');
  }
});

document.getElementById('form-owner-grant')?.addEventListener('submit', async (e) => {
  e.preventDefault();
  const fd = new FormData(e.target);
  const propId = fd.get('propertyId');
  const fieldsAllowed = [];
  if (fd.get('f_name') === 'on') fieldsAllowed.push('full_name');
  if (fd.get('f_phone') === 'on') fieldsAllowed.push('phone');
  if (fd.get('f_email') === 'on') fieldsAllowed.push('email');
  if (!fieldsAllowed.length) fieldsAllowed.push('full_name');
  const hrs = Number(fd.get('expiresInHours') || 0);
  try {
    await apiRequest(`/properties/admin/${propId}/owner-grants`, {
      method: 'POST',
      body: JSON.stringify({
        brokerId: fd.get('brokerId'),
        fieldsAllowed,
        ...(hrs > 0 ? { expiresInHours: hrs } : {}),
        reason: fd.get('reason') || 'Authorized owner permission',
      }),
    });
    showToast('Time-bound owner access granted & logged', 'success');
    await refreshOwnerGrantsModal(propId);
    loadAllData();
  } catch (err) {
    showToast(err.message, 'danger');
  }
});

async function refreshOwnerGrantsModal(propId) {
  const el = document.getElementById('owner-grants-list');
  if (!el) return;
  try {
    const res = await apiRequest(`/properties/admin/${propId}/owner-grants`);
    const rows = res.data || [];
    el.innerHTML = rows.length
      ? rows.map((g) => `
          <div class="d-flex justify-content-between align-items-center border-bottom py-2">
            <div>
              <strong>${escHtml(g.broker_name)} (${escHtml(g.broker_code)})</strong>
              <div class="text-muted">Fields: ${(g.fields_allowed || []).join(', ')} ${g.expires_at ? `&bull; Exp: ${new Date(g.expires_at).toLocaleString()}` : ''}</div>
              ${g.revoked_at ? '<span class="badge text-bg-danger">Revoked</span>' : '<span class="badge text-bg-success">Active</span>'}
            </div>
            ${!g.revoked_at ? `<button type="button" class="btn btn-sm btn-outline-danger btn-revoke-owner-grant" data-prop-id="${propId}" data-grant-id="${g.id}">Revoke</button>` : ''}
          </div>`).join('')
      : '<p class="text-muted mb-0">No owner access grants yet (owner PII is hidden by default).</p>';
  } catch (err) {
    el.innerHTML = `<p class="text-danger mb-0">${escHtml(err.message)}</p>`;
  }
}

document.getElementById('form-complete-deal')?.addEventListener('submit', async (e) => {
  e.preventDefault();
  const fd = new FormData(e.target);
  const txnId = fd.get('transactionId');
  const ovrRaw = String(fd.get('manualCommissionOverride') || '').trim();
  try {
    await apiRequest(`/transactions/${txnId}/stage`, {
      method: 'PATCH',
      body: JSON.stringify({
        stage: 'registry_completion',
        evidenceVerified: true,
        approvedExpenses: Number(fd.get('approvedExpenses') || 0),
        ...(ovrRaw !== '' ? {
          manualCommissionOverride: Number(ovrRaw),
          manualOverrideReason: String(fd.get('manualOverrideReason') || 'Admin override'),
        } : {}),
        reason: String(fd.get('manualOverrideReason') || 'Deal verified and completed by Admin'),
      }),
    });
    closeAllDialogs();
    showToast('Deal verified, commission ledger & referral tiers generated', 'success');
    loadAllData();
  } catch (err) {
    showToast(err.message, 'danger');
  }
});

document.getElementById('form-commercial-settings')?.addEventListener('submit', async (e) => {
  e.preventDefault();
  const fd = new FormData(e.target);
  try {
    await apiRequest('/admin/settings', {
      method: 'PATCH',
      body: JSON.stringify({
        defaultDirectBrokerPct: Number(fd.get('defaultDirectBrokerPct')),
        defaultAdminSharePct: Number(fd.get('defaultAdminSharePct')),
        defaultLevel1ReferralPct: Number(fd.get('defaultLevel1ReferralPct')),
        defaultLevel2ReferralPct: Number(fd.get('defaultLevel2ReferralPct')),
        expenseTreatment: fd.get('expenseTreatment'),
        payoutTiming: fd.get('payoutTiming'),
        reason: fd.get('reason') || 'Admin commercial update',
      }),
    });
    showToast('Commercial settings saved & audited', 'success');
    loadAllData();
  } catch (err) {
    showToast(err.message, 'danger');
  }
});

document.getElementById('main-content').addEventListener('change', async (e) => {
  if (e.target.classList.contains('lead-assign-select') && e.target.value) {
    try {
      await apiRequest(`/leads/admin/${e.target.dataset.leadId}/assign`, {
        method: 'POST',
        body: JSON.stringify({ brokerId: e.target.value }),
      });
      showToast('Lead assigned to broker', 'success');
      loadAllData();
    } catch (err) {
      showToast(err.message, 'danger');
    }
  }
});

document.getElementById('report-filter-form').addEventListener('submit', (e) => {
  e.preventDefault();
  previewReport(document.getElementById('report-type-select').value);
});
document.getElementById('btn-export-pdf').addEventListener('click', () => {
  downloadReport(document.getElementById('report-type-select').value, 'pdf');
});
document.getElementById('btn-export-xlsx').addEventListener('click', () => {
  downloadReport(document.getElementById('report-type-select').value, 'xlsx');
});

if (store.token && store.user) {
  enterAuthenticatedShell(store.user);
}
