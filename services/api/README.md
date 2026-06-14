# Breathe API

NestJS modular monolith — REST API for web, mobile, and admin clients.

**Base URL:** `http://localhost:<PORT>/v1` (default `PORT=3000`; local `.env` often uses `8080`)

## Quick start

```bash
cp .env.example .env
npm install
npm run start:dev
```

From repo root: `npm run api:dev`

Full stack (Postgres, Redis, Garage, ML, OSRM):

```bash
npm run docker:up          # from repo root
npm run api:migrate        # run DB migrations
```

See [docs/environment.md](../../docs/environment.md) for all variables.

## Modules

| Module | Prefix | Description |
|--------|--------|-------------|
| Auth | `/auth` | Login, OTP signup, refresh, logout, password reset |
| User | `/users` | Profile, avatar, health prefs, push tokens |
| Location | `/locations` | Geocoding, search, saved locations |
| Air quality | `/air-quality` | Current, forecast, **predicted** (ML-first), recommendations |
| Trips | `/trips` | Drafts, confirm, complete, driving routes |
| Archive | `/archive` | Journeys, CO₂ stats, carbon PDF export |
| Notifications | `/notifications` | Inbox |
| Admin | `/admin` | ML proxy, drift, users/trips (role: admin) |
| Config | `/config` | Public feature flags + health |

## ML integration

When `ML_SERVICE_URL` is set, `GET /air-quality/predicted` calls ml-serving (`/forecast`) with Redis caching. Falls back to heuristic averages if ML is unavailable.

Admin routes proxy ml-serving for graph, forecast, and live-2h accuracy. Drift snapshots persist to Postgres when `ML_DRIFT_SCHEDULER_ENABLED=true`.

## API documentation

| Resource | Location |
|----------|----------|
| **Canonical reference** | [docs/api-reference.md](../../docs/api-reference.md) |
| OpenAPI 3 spec | [docs/openapi.yaml](./docs/openapi.yaml) |
| Architecture | [docs/architecture.md](../../docs/architecture.md) |
| Security / deploy | [docs/security-and-pending.md](../../docs/security-and-pending.md) |

## Adapters

Geocoding (Nominatim), air quality (Open-Meteo), weather, LLM insights, Garage S3, Firebase push — configured via env. Swap implementations in `AdaptersModule` without changing controllers.

## Key endpoints

```
POST /v1/auth/login
POST /v1/auth/register/request-otp
GET  /v1/air-quality/home-bundle
GET  /v1/air-quality/predicted?lat=&lon=
GET  /v1/trips
POST /v1/archive/export-carbon-report
GET  /v1/config/health
```

Admin (JWT + `role: admin`):

```
GET  /v1/admin/ml/graph
GET  /v1/admin/ml/forecast
GET  /v1/admin/users
```
