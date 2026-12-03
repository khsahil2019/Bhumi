const BASE_URL = '/api/v1';

export const store = {
  get token() {
    return sessionStorage.getItem('pn_admin_token') || '';
  },
  set token(val) {
    if (val) sessionStorage.setItem('pn_admin_token', val);
    else sessionStorage.removeItem('pn_admin_token');
  },
  get user() {
    const raw = sessionStorage.getItem('pn_admin_user');
    return raw ? JSON.parse(raw) : null;
  },
  set user(u) {
    if (u) sessionStorage.setItem('pn_admin_user', JSON.stringify(u));
    else sessionStorage.removeItem('pn_admin_user');
  },
};

export async function apiRequest(path, options = {}) {
  const headers = { ...(options.headers || {}) };
  if (!(options.body instanceof FormData)) {
    headers['Content-Type'] = 'application/json';
  }
  if (store.token) {
    headers['Authorization'] = `Bearer ${store.token}`;
  }

  const res = await fetch(`${BASE_URL}${path}`, { ...options, headers });
  if (options.rawResponse) {
    if (!res.ok) throw new Error(`Export failed (${res.status})`);
    return res;
  }

  const json = await res.json().catch(() => ({}));
  if (!res.ok || json.success === false) {
    throw new Error(json?.error?.message || `Request failed (${res.status})`);
  }
  return json;
}

export function formatINR(amount) {
  const num = Number(amount || 0);
  return '₹' + num.toLocaleString('en-IN', { maximumFractionDigits: 2 });
}

export function escHtml(str) {
  return String(str ?? '')
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;');
}
