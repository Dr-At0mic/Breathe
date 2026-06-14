#!/usr/bin/env node
/**
 * Phase 3 retrain pipeline — run on a GPU host or manually via GitHub Actions.
 * Steps: data refresh → train → export → parity → register version (optional API call).
 *
 * Usage (from repo root, with ml/training venv active):
 *   node infrastructure/scripts/ml-retrain-pipeline.mjs
 *
 * Env:
 *   SKIP_TRAIN=1        — only export + parity (artifacts already trained)
 *   REGISTER_VERSION=1  — POST version to API after parity
 *   API_BASE_URL, ADMIN_TOKEN
 */
import { spawnSync } from 'child_process';
import fs from 'fs';
import path from 'path';
import { fileURLToPath } from 'url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
const training = path.join(root, 'ml', 'training');
const artifacts = path.join(root, 'services', 'ml-serving', 'artifacts');

function run(cmd, args, cwd) {
  console.log(`\n▶ ${cmd} ${args.join(' ')}`);
  const r = spawnSync(cmd, args, { cwd, stdio: 'inherit', shell: process.platform === 'win32' });
  if (r.status !== 0) process.exit(r.status ?? 1);
}

function inv(task) {
  const invBin = process.platform === 'win32' ? 'inv.exe' : 'inv';
  run(invBin, [task], training);
}

if (!fs.existsSync(training)) {
  console.error('ml/training not found');
  process.exit(1);
}

if (process.env.SKIP_TRAIN !== '1') {
  inv('data-cities');
  inv('train');
}
inv('export-serving');
run('python', ['scripts/parity_check_serving.py'], training);

const meta = JSON.parse(fs.readFileSync(path.join(artifacts, 'model_metadata.json'), 'utf8'));
const version = meta.model_version || meta.modelVersion || 'unknown';
console.log(`\n✓ Parity OK — model version ${version}`);

if (process.env.REGISTER_VERSION === '1') {
  const base = process.env.API_BASE_URL || 'http://localhost:3000/v1';
  const token = process.env.ADMIN_TOKEN;
  if (!token) {
    console.warn('REGISTER_VERSION=1 but ADMIN_TOKEN unset — skip API register');
  } else {
    const res = await fetch(`${base}/admin/ml/versions/register`, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ version, parityOk: true, notes: 'retrain-pipeline' }),
    });
    console.log('Register version:', res.status, await res.text());
  }
}

console.log('\nRetrain pipeline complete.');
