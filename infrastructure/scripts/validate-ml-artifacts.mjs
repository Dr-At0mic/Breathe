#!/usr/bin/env node
/**
 * CI gate: verify ML serving artifact contract (no GPU / checkpoint required).
 */
import fs from 'fs';
import path from 'path';
import { fileURLToPath } from 'url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
const artifacts = path.join(root, 'services', 'ml-serving', 'artifacts');

function readJson(name) {
  const p = path.join(artifacts, name);
  if (!fs.existsSync(p)) {
    console.error(`Missing ${p}`);
    process.exit(1);
  }
  return JSON.parse(fs.readFileSync(p, 'utf8'));
}

const meta = readJson('model_metadata.json');
const scalers = readJson('scalers.json');

const requiredMeta = ['model_version', 'cities', 'window_size', 'feature_cols', 'target_cols'];
for (const k of requiredMeta) {
  if (meta[k] == null) {
    console.error(`model_metadata.json missing key: ${k}`);
    process.exit(1);
  }
}

if (!Array.isArray(meta.cities) || meta.cities.length < 1) {
  console.error('model_metadata.json cities must be a non-empty array');
  process.exit(1);
}

if (!scalers.scalers || typeof scalers.scalers !== 'object') {
  console.error('scalers.json must contain a "scalers" object');
  process.exit(1);
}

const onnx = path.join(artifacts, 'student_air_quality.onnx');
if (fs.existsSync(onnx)) {
  const mb = (fs.statSync(onnx).size / (1024 * 1024)).toFixed(2);
  console.log(`OK — artifact contract valid; ONNX present (${mb} MB). Run inv parity for full gate.`);
} else {
  console.log('OK — artifact contract valid; ONNX not in repo (export via inv export-serving for parity).');
}
