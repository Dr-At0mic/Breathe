/**
 * One-shot Docker bring-up: postgres, redis, garage, OSRM.
 * If docker/osrm-data/map.osrm is missing, downloads a Geofabrik extract
 * (default: India — covers Kerala/Thiruvananthapuram; ~1.5GB+) and runs
 * osrm-extract / partition / customize. Override with OSRM_PBF_URL (e.g. Liechtenstein for tiny CI).
 *
 * Usage (from repo root): npm run docker:up
 * Env: OSRM_PBF_URL=... (override extract), OSRM_IMAGE=..., OSRM_SKIP_DOWNLOAD=1 (fail if no map.osrm)
 *
 * Download uses (in order): system curl → Docker curl image → Node fetch.
 * If Node shows ENOTFOUND, system curl often still works on Windows, or place
 * map.osm.pbf manually in docker/osrm-data/ and re-run (build only).
 */
import { spawnSync } from 'child_process';
import fs from 'fs';
import path from 'path';
import { fileURLToPath } from 'url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, '..', '..');
const osrmDataDir = path.join(repoRoot, 'infrastructure', 'docker', 'osrm-data');

/** Load OSRM_* from services/api/.env when not already set in the shell. */
function hydrateOsrmEnvFromDotenv() {
  const envPath = path.join(repoRoot, 'services', 'api', '.env');
  if (!fs.existsSync(envPath)) return;
  const text = fs.readFileSync(envPath, 'utf8');
  for (const line of text.split(/\n/)) {
    const t = line.trim();
    if (!t || t.startsWith('#')) continue;
    const eq = t.indexOf('=');
    if (eq <= 0) continue;
    const key = t.slice(0, eq).trim();
    if (!key.startsWith('OSRM_')) continue;
    if (process.env[key] !== undefined) continue;
    let val = t.slice(eq + 1).trim();
    if (
      (val.startsWith('"') && val.endsWith('"')) ||
      (val.startsWith("'") && val.endsWith("'"))
    ) {
      val = val.slice(1, -1);
    }
    process.env[key] = val;
  }
}
/** Pinned tag that exists on Docker Hub (`5.27.1` etc. are invalid). Override with OSRM_IMAGE. */
const OSRM_IMAGE = process.env.OSRM_IMAGE || 'osrm/osrm-backend:v5.24.0';
const CURL_IMAGE = process.env.DOCKER_CURL_IMAGE || 'curlimages/curl:8.11.1';
/** Fewer threads = lower peak RAM during extract (India on 20GB Docker often needs ≤8). */
const OSRM_THREADS = process.env.OSRM_THREADS || '8';

/** Prefer .de first — some networks cannot resolve download.geofabrik.eu */
const DEFAULT_PBF_DE =
  'https://download.geofabrik.de/asia/india-latest.osm.pbf';
const DEFAULT_PBF_EU =
  'https://download.geofabrik.eu/asia/india-latest.osm.pbf';

/** Tiny extract for bandwidth-constrained dev (does NOT cover India). */
const TINY_PBF_DE =
  'https://download.geofabrik.de/europe/liechtenstein-latest.osm.pbf';

const SKIP_DOWNLOAD = process.env.OSRM_SKIP_DOWNLOAD === '1';

function candidateUrls() {
  const env = process.env.OSRM_PBF_URL?.trim();
  if (env) return [env];
  return [DEFAULT_PBF_DE, DEFAULT_PBF_EU];
}

const COMPOSE = ['-f', 'docker-compose.yml', '-f', 'docker-compose.dev.yml'];

function runDockerCompose(args) {
  const r = spawnSync('docker', ['compose', ...COMPOSE, ...args], {
    stdio: 'inherit',
    cwd: repoRoot,
    shell: false,
  });
  if (r.error) {
    console.error(r.error.message);
    process.exit(1);
  }
  if (r.status !== 0) process.exit(r.status ?? 1);
}

function runDocker(args) {
  const r = spawnSync('docker', args, {
    stdio: 'inherit',
    cwd: repoRoot,
    shell: false,
  });
  if (r.error) {
    console.error(r.error.message);
    process.exit(1);
  }
  if (r.status !== 0) process.exit(r.status ?? 1);
}

/** MLD routing needs partition + customize outputs, not extract-only map.osrm. */
const OSRM_MLD_FILES = [
  'map.osrm',
  'map.osrm.ramIndex',
  'map.osrm.fileIndex',
  'map.osrm.edges',
  'map.osrm.geometry',
  'map.osrm.icd',
];

function mapOsrmReady() {
  return OSRM_MLD_FILES.every((name) =>
    fs.existsSync(path.join(osrmDataDir, name)),
  );
}

function mapOsrmExtractComplete() {
  return fs.existsSync(path.join(osrmDataDir, 'map.osrm.ebg'));
}

function mapOsrmExtractOnly() {
  return (
    fs.existsSync(path.join(osrmDataDir, 'map.osrm')) &&
    mapOsrmExtractComplete() &&
    !mapOsrmReady()
  );
}

function cleanOsrmArtifacts() {
  if (!fs.existsSync(osrmDataDir)) return;
  for (const name of fs.readdirSync(osrmDataDir)) {
    if (name.startsWith('map.osrm')) {
      fs.unlinkSync(path.join(osrmDataDir, name));
    }
  }
}

function logSavedPbf(targetPath) {
  const st = fs.statSync(targetPath);
  console.log(
    `OSRM: saved ${(st.size / (1024 * 1024)).toFixed(2)} MB → map.osm.pbf`,
  );
}

function downloadWithSystemCurl(url, targetPath) {
  const r = spawnSync(
    'curl',
    [
      '-L',
      '--fail',
      '--retry',
      '2',
      '--connect-timeout',
      '30',
      '-o',
      targetPath,
      '-A',
      'BreatheDockerUp/1.0',
      url,
    ],
    { stdio: 'inherit', shell: false },
  );
  if (r.error) return false;
  return r.status === 0 && fs.existsSync(targetPath) && fs.statSync(targetPath).size > 1000;
}

function downloadWithDockerCurl(url, targetPath) {
  const name = path.basename(targetPath);
  const vol = `${osrmDataDir}:/data`;
  const r = spawnSync(
    'docker',
    [
      'run',
      '--rm',
      '-v',
      vol,
      CURL_IMAGE,
      '-fSL',
      '--retry',
      '2',
      '--connect-timeout',
      '30',
      '-A',
      'BreatheDockerUp/1.0',
      '-o',
      `/data/${name}`,
      url,
    ],
    { stdio: 'inherit', shell: false },
  );
  if (r.error) {
    console.warn(`OSRM: Docker curl: ${r.error.message}`);
    return false;
  }
  return r.status === 0 && fs.existsSync(targetPath) && fs.statSync(targetPath).size > 1000;
}

async function downloadWithFetch(url, targetPath) {
  const res = await fetch(url, {
    redirect: 'follow',
    headers: { 'User-Agent': 'BreatheDockerUp/1.0 (local dev)' },
  });
  if (!res.ok) throw new Error(`HTTP ${res.status}`);
  const buf = Buffer.from(await res.arrayBuffer());
  fs.writeFileSync(targetPath, buf);
}

async function downloadPbf(targetPath) {
  let lastErr = null;

  for (const url of candidateUrls()) {
    console.log(`OSRM: downloading extract…\n  ${url}`);

    if (downloadWithSystemCurl(url, targetPath)) {
      logSavedPbf(targetPath);
      return;
    }
    console.warn('OSRM: system curl failed or unavailable — trying Docker curl…');

    if (downloadWithDockerCurl(url, targetPath)) {
      logSavedPbf(targetPath);
      return;
    }
    console.warn('OSRM: Docker curl failed — trying Node fetch…');

    try {
      await downloadWithFetch(url, targetPath);
      logSavedPbf(targetPath);
      return;
    } catch (e) {
      lastErr = e;
      console.warn(`OSRM: fetch failed (${e.message})`);
    }
  }

  console.error(`
OSRM: could not download the map extract.

What usually fixes ENOTFOUND / DNS errors:
  • Check internet and VPN (try disconnecting VPN).
  • Windows: open PowerShell as Admin →  ipconfig /flushdns
  • Set DNS to 8.8.8.8 on your adapter, or try another network.

Smaller download (Europe demo only — not for India trips):
  set OSRM_PBF_URL=${TINY_PBF_DE}

Manual setup:
  1. Download a .osm.pbf (e.g. from https://download.geofabrik.de/ in a browser).
  2. Copy/rename to:  ${path.join(osrmDataDir, 'map.osm.pbf')}
  3. Run again:  npm run docker:up
     (it will build map.osrm from that file and skip the download step.)
`);
  throw lastErr || new Error('OSRM download failed');
}

function buildOsrmExtract() {
  const vol = `${osrmDataDir}:/data`;
  console.log(`OSRM: osrm-extract (threads=${OSRM_THREADS})…`);
  runDocker([
    'run',
    '--rm',
    '-t',
    '-v',
    vol,
    OSRM_IMAGE,
    'osrm-extract',
    '-p',
    '/opt/car.lua',
    '-t',
    OSRM_THREADS,
    '/data/map.osm.pbf',
  ]);
}

function buildOsrmPartitionCustomize() {
  const vol = `${osrmDataDir}:/data`;
  console.log('OSRM: osrm-partition…');
  runDocker([
    'run',
    '--rm',
    '-t',
    '-v',
    vol,
    OSRM_IMAGE,
    'osrm-partition',
    '/data/map.osrm',
  ]);
  console.log('OSRM: osrm-customize…');
  runDocker([
    'run',
    '--rm',
    '-t',
    '-v',
    vol,
    OSRM_IMAGE,
    'osrm-customize',
    '/data/map.osrm',
  ]);
}

function buildOsrmGraph() {
  buildOsrmExtract();
  buildOsrmPartitionCustomize();
}

async function ensureOsrmGraph() {
  if (mapOsrmReady()) {
    console.log('OSRM: MLD graph ready — skip build.\n');
    return;
  }

  if (mapOsrmExtractOnly()) {
    console.log(
      'OSRM: extract complete but MLD files missing — partition + customize only…\n' +
        '      (India may take 10–30+ min)\n',
    );
    buildOsrmPartitionCustomize();
    if (mapOsrmReady()) {
      console.log('OSRM: MLD graph ready.\n');
      return;
    }
    console.error('OSRM: partition/customize finished but MLD files still missing.');
    process.exit(1);
  }

  const pbfPath = path.join(osrmDataDir, 'map.osm.pbf');
  const hasPartialExtract =
    fs.existsSync(path.join(osrmDataDir, 'map.osrm')) && !mapOsrmExtractComplete();

  if (hasPartialExtract && fs.existsSync(pbfPath)) {
    console.log(
      'OSRM: incomplete extract (missing map.osrm.ebg) — re-running extract from map.osm.pbf…\n' +
        '      (India ~1.6GB PBF: extract + partition may take 30–60+ min)\n',
    );
    cleanOsrmArtifacts();
    buildOsrmGraph();
    if (mapOsrmReady()) {
      console.log('OSRM: MLD graph ready.\n');
      return;
    }
    console.error('OSRM: build finished but MLD files still missing.');
    process.exit(1);
  }

  fs.mkdirSync(osrmDataDir, { recursive: true });

  if (!process.env.OSRM_PBF_URL?.trim()) {
    console.log(
      'OSRM: default extract is India (~1.5GB+). First run may take a while.\n' +
        '    For a tiny demo graph only, set OSRM_PBF_URL to Liechtenstein (see .env.example).\n' +
        '    Rebuilding after switching region: delete docker/osrm-data/map.osrm and map.osm.pbf first.\n',
    );
  }

  if (SKIP_DOWNLOAD) {
    console.error(
      'OSRM: map.osrm missing and OSRM_SKIP_DOWNLOAD=1 — place map.osm.pbf in docker/osrm-data/ or unset OSRM_SKIP_DOWNLOAD.',
    );
    process.exit(1);
  }

  if (fs.existsSync(pbfPath) && fs.statSync(pbfPath).size > 1000) {
    console.log(
      'OSRM: using existing map.osm.pbf — building graph only (no download).\n',
    );
  } else {
    await downloadPbf(pbfPath);
  }

  buildOsrmGraph();
  console.log('OSRM: graph ready.\n');
}

async function main() {
  hydrateOsrmEnvFromDotenv();
  console.log('── Breathe docker:up ──\n');
  console.log('Starting core stack (PostgreSQL, Redis, Garage, Garage WebUI)…\n');
  runDockerCompose(['up', '-d']);

  await ensureOsrmGraph();

  if (!mapOsrmReady()) {
    console.warn('OSRM: no map.osrm — skipping OSRM container.');
  } else {
    console.log('Starting OSRM (profile osrm)…\n');
    runDockerCompose(['--profile', 'osrm', 'up', '-d', 'osrm']);
  }

  console.log('── Done ──\n');
  console.log('Endpoints    URL');
  console.log('───────────  ───────────────────────');
  console.log('PostgreSQL   localhost:5432  (breathe/breathe)');
  console.log('Redis        localhost:6379');
  console.log('Garage S3    localhost:3900');
  console.log('Garage UI    localhost:3909');
  console.log('OSRM         localhost:5001  (set OSRM_BASE_URL in .env)\n');
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
