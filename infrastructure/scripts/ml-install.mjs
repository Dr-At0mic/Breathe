#!/usr/bin/env node
/**
 * Create / refresh services/ml-serving/.venv and install requirements.txt
 * Usage (repo root): npm run ml:install
 */
import { spawnSync } from 'child_process';
import fs from 'fs';
import path from 'path';
import { fileURLToPath } from 'url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, '..', '..');
const mlRoot = path.join(repoRoot, 'services', 'ml-serving');
const win = process.platform === 'win32';
const venvDir = path.join(mlRoot, '.venv');
const venvPython = path.join(venvDir, win ? 'Scripts' : 'bin', win ? 'python.exe' : 'python');
const venvPip = path.join(venvDir, win ? 'Scripts' : 'bin', win ? 'pip.exe' : 'pip');

function run(cmd, args, opts = {}) {
  const result = spawnSync(cmd, args, { stdio: 'inherit', ...opts });
  if (result.status !== 0) process.exit(result.status ?? 1);
}

if (!fs.existsSync(venvPython)) {
  console.log('Creating venv at services/ml-serving/.venv …');
  run('python', ['-m', 'venv', '.venv'], { cwd: mlRoot });
}

console.log('Installing ML serving dependencies …');
run(venvPip, ['install', '-r', 'requirements.txt'], { cwd: mlRoot });
console.log('Done. Run: npm run ml:serve');
