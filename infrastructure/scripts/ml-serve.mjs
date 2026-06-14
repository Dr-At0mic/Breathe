#!/usr/bin/env node
/**
 * Run ML serving with the project venv (not system Python).
 * Usage (repo root): npm run ml:serve
 */
import { spawnSync } from 'child_process';
import fs from 'fs';
import path from 'path';
import { fileURLToPath } from 'url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, '..', '..');
const mlRoot = path.join(repoRoot, 'services', 'ml-serving');
const win = process.platform === 'win32';
const venvPython = path.join(mlRoot, '.venv', win ? 'Scripts' : 'bin', win ? 'python.exe' : 'python');

function ensureVenv() {
  if (fs.existsSync(venvPython)) return venvPython;
  console.error(
    'ML venv not found. Install deps first:\n\n' +
      '  cd services/ml-serving\n' +
      '  python -m venv .venv\n' +
      `  ${win ? '.venv\\Scripts\\pip' : '.venv/bin/pip'} install -r requirements.txt\n\n` +
      'Or from repo root: npm run ml:install',
  );
  process.exit(1);
}

const py = ensureVenv();
const accuracy = process.argv.includes('--accuracy');
const args = accuracy
  ? ['scripts/live_accuracy_2h.py']
  : ['-m', 'uvicorn', 'app.main:app', '--host', '0.0.0.0', '--port', '8500'];

const result = spawnSync(py, args, { cwd: mlRoot, stdio: 'inherit', env: process.env });
process.exit(result.status ?? 1);
