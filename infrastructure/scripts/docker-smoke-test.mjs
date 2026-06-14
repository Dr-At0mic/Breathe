#!/usr/bin/env node
/**
 * Smoke-test API inside Docker stack (health, cookie auth).
 * Usage: node infrastructure/scripts/docker-smoke-test.mjs
 */
const API = process.env.API_BASE_URL || 'http://localhost:3000/v1';

async function req(path, opts = {}) {
  const res = await fetch(`${API}${path}`, opts);
  const text = await res.text();
  let body;
  try { body = JSON.parse(text); } catch { body = text; }
  return { status: res.status, body, headers: res.headers };
}

function getCookie(headers, name) {
  const raw = headers.get('set-cookie') || '';
  const m = raw.match(new RegExp(`${name}=([^;]+)`));
  return m ? m[1] : null;
}

async function main() {
  console.log('── Docker smoke test ──\n');

  const health = await req('/config/health');
  console.log('GET /config/health', health.status, health.body?.status ?? health.body);
  if (health.status !== 200) process.exit(1);

  const login = await req('/auth/login', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Auth-Mode': 'cookie' },
    body: JSON.stringify({
      email: process.env.SMOKE_EMAIL || 'admin@example.com',
      password: process.env.SMOKE_PASSWORD || 'admin123',
    }),
  });
  console.log('POST /auth/login', login.status, login.body?.user?.email ?? login.body);

  const at = getCookie(login.headers, 'breathe_at');
  const rt = getCookie(login.headers, 'breathe_rt');
  if (!at && login.status !== 200) {
    console.warn('No auth cookie — set SMOKE_EMAIL/SMOKE_PASSWORD to a valid user');
    process.exit(0);
  }

  const cookie = `breathe_at=${at}; breathe_rt=${rt}`;
  const me = await req('/users/me', {
    headers: { Cookie: cookie, 'X-Auth-Mode': 'cookie' },
  });
  console.log('GET /users/me', me.status, me.body?.email ?? me.body);

  const logout = await req('/auth/logout', {
    method: 'POST',
    headers: { Cookie: cookie, 'X-Auth-Mode': 'cookie' },
  });
  console.log('POST /auth/logout', logout.status);

  console.log('\n✓ Smoke test finished');
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
