document.addEventListener('DOMContentLoaded', () => {
  // Password visibility toggle
  document.querySelectorAll('[data-toggle-password]').forEach((btn) => {
    btn.addEventListener('click', () => {
      const targetId = btn.getAttribute('data-toggle-password');
      const input = document.getElementById(targetId);
      if (!input) return;
      const show = input.type === 'password';
      input.type = show ? 'text' : 'password';
      btn.setAttribute('aria-pressed', String(show));
    });
  });

  // Native <dialog> openers & closers
  document.querySelectorAll('[data-open-dialog]').forEach((btn) => {
    btn.addEventListener('click', () => {
      const dlg = document.getElementById(btn.getAttribute('data-open-dialog'));
      if (!dlg) return;
      const enquiryType = btn.getAttribute('data-enquiry-type');
      const enquiryLabel = btn.getAttribute('data-enquiry-label');
      if (enquiryType) {
        const typeInput = dlg.querySelector('input[name="enquiryType"]');
        const titleEl = dlg.querySelector('#enquiry-dialog-title');
        const visitWrap = dlg.querySelector('#visit-date-wrapper');
        if (typeInput) typeInput.value = enquiryType;
        if (titleEl && enquiryLabel) titleEl.textContent = enquiryLabel;
        if (visitWrap) visitWrap.classList.toggle('d-none', enquiryType !== 'schedule_site_visit');
      }
      dlg.showModal();
    });
  });

  document.querySelectorAll('[data-close-dialog]').forEach((btn) => {
    btn.addEventListener('click', () => {
      const dlg = btn.closest('dialog');
      if (dlg) dlg.close();
    });
  });

  // Floating Compare Dock (Persisted in localStorage across Browse & Home)
  const COMPARE_KEY = 'pn_compare_items';
  const dock = document.getElementById('pn-compare-dock');
  const dockList = document.getElementById('pn-compare-dock-list');
  const dockGo = document.getElementById('pn-compare-dock-go');
  const dockClear = document.getElementById('pn-compare-dock-clear');

  function getCompareItems() {
    try {
      return JSON.parse(localStorage.getItem(COMPARE_KEY) || '[]');
    } catch {
      return [];
    }
  }

  function saveCompareItems(items) {
    localStorage.setItem(COMPARE_KEY, JSON.stringify(items));
    syncCompareUI();
  }

  function syncCompareUI() {
    const items = getCompareItems();
    document.querySelectorAll('.btn-compare-toggle').forEach((btn) => {
      const id = btn.getAttribute('data-prop-id');
      const active = items.some((x) => x.id === id);
      btn.setAttribute('aria-pressed', String(active));
      btn.classList.toggle('btn-navy', active);
      btn.classList.toggle('btn-outline-secondary', !active);
      btn.innerHTML = active
        ? '<i class="bi bi-check2-square me-1" aria-hidden="true"></i>Comparing'
        : '<i class="bi bi-columns-gap me-1" aria-hidden="true"></i>Compare';
    });

    if (dock && dockList && dockGo) {
      if (items.length === 0) {
        dock.classList.add('d-none');
      } else {
        dock.classList.remove('d-none');
        dockList.textContent = items.map((x) => x.code).join(' • ');
        dockGo.href = '/compare.php?ids=' + encodeURIComponent(items.map((x) => x.id).join(','));
      }
    }
  }

  document.addEventListener('click', (e) => {
    const btn = e.target.closest('.btn-compare-toggle');
    if (!btn) return;
    e.preventDefault();
    const id = btn.getAttribute('data-prop-id');
    const code = btn.getAttribute('data-prop-code') || 'Property';
    let items = getCompareItems();
    if (items.some((x) => x.id === id)) {
      items = items.filter((x) => x.id !== id);
    } else {
      if (items.length >= 4) items.shift();
      items.push({ id, code });
    }
    saveCompareItems(items);
  });

  if (dockClear) {
    dockClear.addEventListener('click', () => saveCompareItems([]));
  }
  syncCompareUI();

  // Interactive EMI & Budget Estimator (Intro Page & Property Details)
  const emiPrice = document.getElementById('emi-price');
  const emiDown = document.getElementById('emi-down');
  const emiRate = document.getElementById('emi-rate');
  const emiYears = document.getElementById('emi-years');
  const emiMonthlyOut = document.getElementById('emi-monthly-out');
  const emiLoanOut = document.getElementById('emi-loan-out');
  const emiSearchLink = document.getElementById('emi-search-link');

  function formatINRShort(num) {
    if (num >= 10000000) return '₹' + (num / 10000000).toFixed(2) + ' Cr';
    if (num >= 100000) return '₹' + (num / 100000).toFixed(2) + ' L';
    return '₹' + Math.round(num).toLocaleString('en-IN');
  }

  function recalcEmi() {
    if (!emiPrice || !emiMonthlyOut) return;
    const price = Number(emiPrice.value || 10000000);
    const downPct = Number(emiDown ? emiDown.value : 20);
    const annualRate = Number(emiRate ? emiRate.value : 8.5);
    const years = Number(emiYears ? emiYears.value : 20);

    const priceLabel = document.getElementById('emi-price-label');
    const downLabel = document.getElementById('emi-down-label');
    const rateLabel = document.getElementById('emi-rate-label');
    const yearsLabel = document.getElementById('emi-years-label');

    if (priceLabel) priceLabel.textContent = formatINRShort(price);
    if (downLabel) downLabel.textContent = downPct + '%';
    if (rateLabel) rateLabel.textContent = annualRate.toFixed(1) + '%';
    if (yearsLabel) yearsLabel.textContent = years + ' yrs';

    const loan = Math.max(0, price * (1 - downPct / 100));
    const r = annualRate / 12 / 100;
    const n = years * 12;
    const emi = r > 0 ? (loan * r * Math.pow(1 + r, n)) / (Math.pow(1 + r, n) - 1) : loan / n;

    emiMonthlyOut.textContent = '₹' + Math.round(emi).toLocaleString('en-IN') + '/mo';
    if (emiLoanOut) emiLoanOut.textContent = formatINRShort(loan);
    if (emiSearchLink) emiSearchLink.href = '/properties.php?maxBudget=' + Math.round(price);
  }

  [emiPrice, emiDown, emiRate, emiYears].forEach((el) => {
    if (el) el.addEventListener('input', recalcEmi);
  });
  recalcEmi();

  // Property Detail Gallery Thumbnails
  const carouselEl = document.getElementById('propCarousel');
  if (carouselEl && window.bootstrap) {
    const carousel = bootstrap.Carousel.getOrCreateInstance(carouselEl);
    document.querySelectorAll('.pn-thumb-btn').forEach((btn) => {
      btn.addEventListener('click', () => {
        const idx = Number(btn.getAttribute('data-slide-idx') || 0);
        carousel.to(idx);
      });
    });
  }

  // OTP Request Helper on Buyer Registration / Forgot Password
  const otpBtn = document.getElementById('btn-send-otp');
  if (otpBtn) {
    otpBtn.addEventListener('click', async () => {
      const targetInput = document.getElementById(otpBtn.getAttribute('data-target-input'));
      const purpose = otpBtn.getAttribute('data-purpose') || 'register';
      const statusEl = document.getElementById('otp-status-msg');
      const target = targetInput ? targetInput.value.trim() : '';
      if (!target) {
        if (statusEl) statusEl.textContent = 'Please enter mobile number or email first.';
        return;
      }
      otpBtn.disabled = true;
      if (statusEl) statusEl.textContent = 'Sending verification OTP...';
      try {
        const res = await fetch('/otp_proxy.php', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            target,
            channel: target.includes('@') ? 'email' : 'sms',
            purpose,
          }),
        });
        const json = await res.json();
        if (json.ok) {
          const hint = json.data && json.data.devOtp ? ` (Demo OTP: ${json.data.devOtp})` : '';
          if (statusEl) {
            statusEl.className = 'small text-success mt-1';
            statusEl.textContent = `OTP sent to ${target}${hint}`;
          }
        } else {
          if (statusEl) {
            statusEl.className = 'small text-danger mt-1';
            statusEl.textContent = json.error || 'Could not send OTP';
          }
        }
      } catch {
        if (statusEl) {
          statusEl.className = 'small text-danger mt-1';
          statusEl.textContent = 'Network error sending OTP';
        }
      } finally {
        otpBtn.disabled = false;
      }
    });
  }
});
