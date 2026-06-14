# Breathe — Environment configuration reference
#
# Quick copy:
#   cp .env.example .env
#   cp services/api/.env.example services/api/.env
#   cp services/ml-serving/.env.example services/ml-serving/.env
#   cp apps/web/.env.example apps/web/.env
#   cp apps/admin/.env.example apps/admin/.env
#   cp apps/mobile/.env.example apps/mobile/.env
#   cp infrastructure/docker/garage.toml.example infrastructure/docker/garage.toml
#   Place Firebase JSON at infrastructure/secrets/firebase-service-account.json

---

## Port alignment (important)

Your local setup uses **API `PORT=8080`**. All clients must use the same port:

| Client | Variable | Your value |
|--------|----------|------------|
| API | `PORT` | `8080` |
| Web | `VITE_API_BASE_URL` | `http://localhost:8080/v1` |
| Admin | `VITE_API_BASE_URL` | `http://localhost:8080/v1` |
| Mobile (phone) | `API_BASE_URL` | `http://192.168.1.6:8080/v1` |
| Mobile (emulator) | `API_BASE_URL` | `http://10.0.2.2:8080/v1` |

Docker Compose (root `.env`) publishes API on **3000** by default — use that only when running API in Docker, not `npm run start:dev` on the host.

---

## File map

| File | Used by |
|------|---------|
| `.env` | `docker compose` (Postgres, Redis, Garage, ML, API in containers) |
| `services/api/.env` | NestJS API (`npm run api:dev` / `npm run start:dev`) |
| `services/ml-serving/.env` | FastAPI ML (`npm run ml:serve`) |
| `apps/web/.env` | User SPA (`npm run web:dev`) |
| `apps/admin/.env` | Admin SPA (`npm run admin:dev`) |
| `apps/mobile/.env` | Flutter app (`flutter run`) |
| `infrastructure/secrets/firebase-service-account.json` | API push sender (gitignored) |
| `apps/mobile/android/app/google-services.json` | Android FCM client |
| `apps/mobile/ios/Runner/GoogleService-Info.plist` | iOS Firebase (update after iOS app registration) |

---

## Root `.env` (Docker Compose)

| Variable | Required | Notes |
|----------|----------|-------|
| `JWT_SECRET` | Yes | ≥32 chars; distinct from refresh |
| `JWT_REFRESH_SECRET` | Yes | ≥32 chars |
| `ML_API_KEY` | Yes | Same as `ML_SERVICE_API_KEY` in API `.env` |
| `ML_REQUIRE_AUTH` | Prod | `true` on ml-serving in production |
| `GARAGE_ADMIN_TOKEN` | Yes | Matches `admin_token` in `garage.toml` |
| `GARAGE_ACCESS_KEY` / `GARAGE_SECRET_KEY` | Yes | From `setup-garage` script |
| `CORS_ORIGINS` | Prod | `http://localhost:5173,http://localhost:5174` for dev |
| `ADMIN_EMAIL` | Dev | Promotes user to admin on API boot |
| `SMTP_*` | Prod | OTP emails; dev logs OTP if unset |
| `ML_DRIFT_SCHEDULER_ENABLED` | Optional | `true` in dev overlay |
| `API_PUBLISH_PORT` | Optional | Host port for API container (default 3000) |

Firebase path is hardcoded in `docker-compose.yml`: `/run/secrets/firebase-service-account.json` (mounts `infrastructure/secrets/`).

---

## `services/api/.env`

### Core

| Variable | Default / yours | Notes |
|----------|-------------------|-------|
| `PORT` | `8080` | Listen port |
| `API_PREFIX` | `v1` | Global route prefix |
| `NODE_ENV` | `development` | `production` enables strict validation |
| `DATABASE_URL` | `postgresql://breathe:breathe@localhost:5432/breathe` | Matches Docker Postgres |
| `REDIS_URL` | `redis://localhost:6379` | OTP + token denylist + LLM cache |

### Auth & admin

| Variable | Notes |
|----------|-------|
| `JWT_SECRET` / `JWT_REFRESH_SECRET` | Change before production |
| `ADMIN_EMAIL` | Register account first; promoted to `admin` on startup |
| `CORS_ORIGINS` | Must include web (:5173) and admin (:5174) origins |

### ML

| Variable | Notes |
|----------|-------|
| `ML_SERVICE_URL` | `http://localhost:8500` local; `http://ml-serving:8500` in Docker |
| `ML_SERVICE_API_KEY` | Must match `ML_API_KEY` on ml-serving |
| `ML_DRIFT_SCHEDULER_ENABLED` | `true` = 6h drift capture cron |

### Storage & media

| Variable | Notes |
|----------|-------|
| `GARAGE_*` | S3-compatible object storage |
| `PUBLIC_MEDIA_BASE_URL` | **LAN IP:3900** for phone avatar URLs (not 3909 web UI) |

### Push

| Variable | Notes |
|----------|-------|
| `FIREBASE_SERVICE_ACCOUNT_PATH` | Relative to `services/api/` → `../../infrastructure/secrets/firebase-service-account.json` |

When set and file exists: `/v1/config` returns `pushNotifications: true`, API log shows `Firebase push ready`.

### Optional integrations

| Variable | Notes |
|----------|-------|
| `SMTP_*` | Gmail app password for OTP |
| `LLM_API_KEY` | OpenAI-compatible insights; unset = templates |
| `GEMINI_API_KEY` | Saved-location tiles |
| `GEOCODING_PROVIDER` | `nominatim` (OSM) or `stub` |
| `NOMINATIM_USER_AGENT` | Required by OSM policy |
| `OSRM_BASE_URL` | Trip routing (`http://localhost:5001`) |

---

## `services/ml-serving/.env`

| Variable | Default | Notes |
|----------|---------|-------|
| `PORT` | `8500` | |
| `ML_API_KEY` | | Must match API `ML_SERVICE_API_KEY` |
| `ML_REQUIRE_AUTH` | `false` | Set `true` in production |
| `ARTIFACTS_DIR` | `./artifacts` | ONNX + scalers + metadata |
| `TIMEZONE` | `Asia/Kolkata` | |

---

## Client env

### Web / Admin (`VITE_API_BASE_URL`)

- Must end with `/v1`
- Must match API `PORT`
- Uses HttpOnly cookies (`X-Auth-Mode: cookie`)

### Mobile (`API_BASE_URL`, `LAN_HOST`, `IS_EMULATOR`)

- `API_BASE_URL` — full base including `/v1`
- `LAN_HOST` — PC IPv4 when `IS_EMULATOR=false` (physical device)
- `IS_EMULATOR=true` — rewrites `localhost` → `10.0.2.2` for avatars
- Push — no env vars; uses Firebase native config

---

## Secrets checklist (never commit)

- [ ] `services/api/.env`
- [ ] `apps/*/.env`
- [ ] `.env` (root)
- [ ] `infrastructure/docker/garage.toml`
- [ ] `infrastructure/secrets/firebase-service-account.json`
- [ ] `apps/mobile/android/key.properties` (release signing)

---

## Verify after setup

```bash
# API health
curl http://localhost:8080/v1/config/health

# Push enabled?
curl http://localhost:8080/v1/config

# ML health
curl http://localhost:8500/healthz

# E2E smoke
API_BASE_URL=http://localhost:8080/v1 npm run e2e:smoke
```

---

## Production differences

1. `NODE_ENV=production` on API
2. Strong `JWT_*` secrets + `CORS_ORIGINS` allowlist
3. `ML_REQUIRE_AUTH=true` on ml-serving
4. `docker compose -f docker-compose.yml up` (no `docker-compose.dev.yml`)
5. SMTP required for OTP delivery
6. Rotate Garage tokens; use `garage.toml.example`
7. Android `key.properties` for Play Store builds
8. Register iOS app in Firebase; update `GoogleService-Info.plist` and `firebase_options.dart`
