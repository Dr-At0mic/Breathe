#!/usr/bin/env node
/**
 * Rebuild OSRM MLD graph from map.osm.pbf (extract + partition + customize).
 * Use when osrm-routed fails with missing .ramIndex / .ebg files.
 */
import { spawnSync } from 'child_process';
import fs from 'fs';
import path from 'path';
import { fileURLToPath } from 'url';

const repoRoot = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
const osrmDataDir = path.join(repoRoot, 'infrastructure', 'docker', 'osrm-data');
const OSRM_IMAGE = process.env.OSRM_IMAGE || 'osrm/osrm-backend:v5.24.0';
const OSRM_THREADS = process.env.OSRM_THREADS || '8';
const vol = `${osrmDataDir}:/data`;
const pbf = path.join(osrmDataDir, 'map.osm.pbf');

if (!fs.existsSync(pbf)) {
  console.error('map.osm.pbf missing — run npm run docker:up to download/build first.');
  process.exit(1);
}

function run(args) {
  const r = spawnSync('docker', args, { stdio: 'inherit', cwd: repoRoot });
  if (r.status !== 0) process.exit(r.status ?? 1);
}

function cleanOsrmArtifacts() {
  for (const name of fs.readdirSync(osrmDataDir)) {
    if (name.startsWith('map.osrm')) {
      fs.unlinkSync(path.join(osrmDataDir, name));
    }
  }
}

console.log('OSRM: cleaning partial map.osrm* files…');
cleanOsrmArtifacts();
console.log(`OSRM: extract + partition + customize (threads=${OSRM_THREADS}; India: 30–60+ min)…\n`);

run([
  'run', '--rm', '-t', '-v', vol, OSRM_IMAGE,
  'osrm-extract', '-p', '/opt/car.lua', '-t', OSRM_THREADS, '/data/map.osm.pbf',
]);
run(['run', '--rm', '-t', '-v', vol, OSRM_IMAGE, 'osrm-partition', '/data/map.osrm']);
run(['run', '--rm', '-t', '-v', vol, OSRM_IMAGE, 'osrm-customize', '/data/map.osrm']);

console.log('\nDone. Start routing:');
console.log('  docker compose -f docker-compose.yml -f docker-compose.dev.yml --profile osrm up -d osrm');
