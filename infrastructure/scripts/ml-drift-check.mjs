#!/usr/bin/env node
/**
 * Phase 3 drift check — calls admin ML drift endpoint (requires admin JWT in env).
 * Usage: ADMIN_TOKEN=... node infrastructure/scripts/ml-drift-check.mjs
 */
const base = process.env.API_BASE_URL || 'http://localhost:3000/v1';
const token = process.env.ADMIN_TOKEN;
if (!token) {
  console.error('Set ADMIN_TOKEN (admin JWT)');
  process.exit(1);
}
const res = await fetch(`${base}/admin/ml/drift`, {
  headers: { Authorization: `Bearer ${token}` },
});
const body = await res.text();
console.log(res.status, body.slice(0, 2000));
process.exit(res.ok ? 0 : 1);
