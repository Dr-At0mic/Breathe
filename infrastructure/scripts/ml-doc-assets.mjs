#!/usr/bin/env node
/**
 * Generate model documentation assets (charts + live eval JSON).
 * Usage: npm run ml:doc-assets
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

if (!fs.existsSync(venvPython)) {
  console.error('ML venv not found. Run: npm run ml:install');
  process.exit(1);
}

// matplotlib only needed for doc asset generation
spawnSync(venvPython, ['-m', 'pip', 'install', 'matplotlib', '-q'], {
  cwd: mlRoot,
  stdio: 'inherit',
});

const result = spawnSync(venvPython, ['scripts/generate_doc_assets.py'], {
  cwd: mlRoot,
  stdio: 'inherit',
  env: process.env,
});
process.exit(result.status ?? 1);
