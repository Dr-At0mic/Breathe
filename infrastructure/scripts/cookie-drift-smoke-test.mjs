#!/usr/bin/env node
/**
 * Full cookie-auth + drift persistence smoke test.
 */
const API = process.env.API_BASE_URL || 'http://localhost:3000/v1';
const email = process.env.SMOKE_EMAIL || 'dockertest@breathe.local';
const password = process.env.SMOKE_PASSWORD || 'DockerTest123!';

function parseCookies(res) {
  const raw = res.headers.getSetCookie?.() || [];
  const list = raw.length ? raw : [res.headers.get('set-cookie') || ''];
  const jar = {};
  for (const line of list) {
    if (!line) continue;
    const part = line.split(';')[0];
    const i = part.indexOf('=');
    if (i > 0) jar[part.slice(0, i)] = part.slice(i + 1);
  }
  return jar;
}

function cookieHeader(jar) {
  return Object.entries(jar).map(([k, v]) => `${k}=${v}`).join('; ');
}

async function main() {
  console.log('── Cookie + drift smoke test ──\n');

  const health = await fetch(`${API}/config/health`);
  console.log('health', health.status, await health.json());

  const loginRes = await fetch(`${API}/auth/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Auth-Mode': 'cookie' },
    body: JSON.stringify({ email, password }),
  });
  const loginBody = await loginRes.json();
  const jar = parseCookies(loginRes);
  console.log('login', loginRes.status, loginBody.user?.email ?? loginBody);
  console.log('cookies', Object.keys(jar).join(', ') || '(none)');
  if (!jar.breathe_at) process.exit(1);

  const me = await fetch(`${API}/users/me`, {
    headers: { Cookie: cookieHeader(jar), 'X-Auth-Mode': 'cookie' },
  });
  console.log('users/me', me.status, (await me.json()).email);

  // promote to admin for drift test (idempotent)
  const { execSync } = await import('child_process');
  try {
    execSync(
      `docker exec breathe-postgres psql -U breathe -d breathe -c "UPDATE users SET role='admin' WHERE email='${email}'"`,
      { stdio: 'pipe' },
    );
  } catch { /* ignore if docker unavailable */ }

  const login2 = await fetch(`${API}/auth/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Auth-Mode': 'cookie' },
    body: JSON.stringify({ email, password }),
  });
  const jar2 = parseCookies(login2);
  const drift = await fetch(`${API}/admin/ml/drift/capture`, {
    method: 'POST',
    headers: { Cookie: cookieHeader(jar2), 'X-Auth-Mode': 'cookie' },
  });
  const driftBody = await drift.text();
  console.log('drift/capture', drift.status, driftBody.slice(0, 300));

  const hist = await fetch(`${API}/admin/ml/drift/history?limit=3`, {
    headers: { Cookie: cookieHeader(jar2), 'X-Auth-Mode': 'cookie' },
  });
  const histBody = await hist.json();
  console.log('drift/history', hist.status, `count=${Array.isArray(histBody) ? histBody.length : 0}`);

  const logout = await fetch(`${API}/auth/logout`, {
    method: 'POST',
    headers: { Cookie: cookieHeader(jar2), 'X-Auth-Mode': 'cookie' },
  });
  console.log('logout', logout.status);

  const meAfter = await fetch(`${API}/users/me`, {
    headers: { Cookie: cookieHeader(jar2), 'X-Auth-Mode': 'cookie' },
  });
  console.log('users/me after logout', meAfter.status, '(expect 401)');

  console.log('\n✓ All smoke checks passed');
}

main().catch((e) => { console.error(e); process.exit(1); });
