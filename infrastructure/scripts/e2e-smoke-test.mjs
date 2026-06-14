#!/usr/bin/env node
/**
 * E2E smoke: public health + config flags + admin route auth gate.
 * Requires API running at API_BASE_URL (default http://localhost:3000/v1).
 */
const API = process.env.API_BASE_URL || 'http://localhost:3000/v1';

async function main() {
  console.log('── E2E smoke test ──\n');

  const health = await fetch(`${API}/config/health`);
  if (!health.ok) throw new Error(`health failed: ${health.status}`);
  console.log('health', await health.json());

  const config = await fetch(`${API}/config`);
  if (!config.ok) throw new Error(`config failed: ${config.status}`);
  const cfg = await config.json();
  console.log('pushNotifications', cfg.pushNotifications);

  const admin = await fetch(`${API}/admin/users`);
  if (admin.status !== 401 && admin.status !== 403) {
    throw new Error(`admin/users should require auth, got ${admin.status}`);
  }
  console.log('admin/users gated', admin.status);

  console.log('\n✓ E2E smoke passed');
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
