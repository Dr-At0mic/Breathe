# API Reference

REST API for Breathe (`services/api`) and the ML inference service (`services/ml-serving`).

**Base URL (local):** `http://localhost:<PORT>/v1` — default `PORT=3000`; this repo's `.env` often uses **8080**.  
**ML serving (local):** `http://localhost:8500`

OpenAPI spec: [`services/api/docs/openapi.yaml`](../services/api/docs/openapi.yaml)

---

## Authentication

| Client | Method | Notes |
|--------|--------|-------|
| **Mobile** | `Authorization: Bearer <accessToken>` | Tokens from login / register / refresh |
| **Web / Admin** | HttpOnly cookies | `access_token`, `refresh_token` set on login; `credentials: 'include'` |

**Admin routes** require JWT + `role: admin`. Set `ADMIN_EMAIL` in API env; that user is promoted on startup after first registration.

**Refresh:** `POST /v1/auth/refresh` — body `{ refreshToken }` (mobile) or cookie (web/admin).

---

## Auth

| Method | Path | Auth | Description |
|--------|------|------|-------------|
| POST | `/auth/login` | No | Email + password → tokens + user |
| POST | `/auth/register/request-otp` | No | Start signup; OTP via SMTP (logged in dev) |
| POST | `/auth/register/verify` | No | Verify OTP → account + tokens |
| POST | `/auth/password-reset/request-otp` | No | Send reset OTP |
| POST | `/auth/password-reset/verify` | No | OTP + new password |
| POST | `/auth/refresh` | No | New access token |
| POST | `/auth/logout` | Yes | Revokes refresh token server-side |

---

## User

| Method | Path | Auth | Description |
|--------|------|------|-------------|
| GET | `/users/me` | Yes | Current profile |
| PATCH | `/users/me` | Yes | Update `displayName`, `avatarUrl` |
| POST | `/users/me/avatar` | Yes | Multipart avatar upload → Garage S3 |
| GET | `/users/me/health-preferences` | Yes | Asthma, sensitivity, etc. |
| PATCH | `/users/me/health-preferences` | Yes | Update health prefs |
| GET | `/users/me/notifications` | Yes | Notification settings |
| PATCH | `/users/me/notifications` | Yes | Toggle channels |
| POST | `/users/me/push-token` | Yes | Register FCM device token |

---

## Location

| Method | Path | Auth | Description |
|--------|------|------|-------------|
| GET | `/locations/current` | Yes | Reverse-geocode client lat/lon |
| GET | `/locations/search` | Yes | Place search (`q`, `limit`) |
| GET | `/locations/places/:placeId` | Yes | Place details |
| GET | `/locations/saved` | Yes | Saved locations list |
| POST | `/locations/saved` | Yes | Create saved location |
| GET | `/locations/saved/:id` | Yes | Get one |
| PATCH | `/locations/saved/:id` | Yes | Update label / coords |
| DELETE | `/locations/saved/:id` | Yes | Delete |
| POST | `/locations/saved/:id/set-primary` | Yes | Set primary home |

Optional headers: `X-Client-Lat`, `X-Client-Lon` — merged into air-quality context.

---

## Air quality

| Method | Path | Auth | Description |
|--------|------|------|-------------|
| GET | `/air-quality/home-bundle` | Yes | Home screen aggregate (current, forecast, recommendations) |
| GET | `/air-quality/forecast-extras` | Yes | Extended forecast tiles |
| GET | `/air-quality/current` | Yes | Live readings for lat/lon |
| GET | `/air-quality/forecast/hourly` | Yes | Hourly forecast |
| GET | `/air-quality/forecast/daily` | Yes | Daily forecast |
| GET | `/air-quality/historical` | Yes | Historical series |
| GET | `/air-quality/predicted` | Yes | **ML model-first** next-hour AQI (`source: model` \| `heuristic` \| mobile `on_device`) |
| GET | `/air-quality/recommendations` | Yes | Health tips (rules + optional LLM) |
| GET | `/air-quality/regional-comparison` | Yes | Compare nearby cities |
| GET | `/air-quality/peaks` | Yes | Peak pollution windows |
| GET | `/air-quality/composition` | Yes | Pollutant breakdown |

**Predicted response (key fields):**

```json
{
  "aqi": 170,
  "category": "Unhealthy",
  "source": "model",
  "modelVersion": "student-29city-v1",
  "nextHour": { "pm25": 92.5, "pm10": 120.1, "no2": 45.2 },
  "model": { "city": "Delhi", "lat": 28.61, "lon": 77.21 }
}
```

---

## Trips

| Method | Path | Auth | Description |
|--------|------|------|-------------|
| GET | `/trips` | Yes | List trips (`status` filter) |
| POST | `/trips/drafts` | Yes | Create draft |
| POST | `/trips` | Yes | Create trip |
| GET | `/trips/:id` | Yes | Trip detail |
| PATCH | `/trips/:id` | Yes | Update draft / trip |
| POST | `/trips/:id/confirm` | Yes | Confirm planned trip |
| POST | `/trips/:id/complete` | Yes | Mark completed |
| DELETE | `/trips/:id` | Yes | Delete |
| GET | `/trips/:id/driving-route` | Yes | OSRM polyline + waypoints |

---

## Routing

| Method | Path | Auth | Description |
|--------|------|------|-------------|
| GET | `/routing/driving` | Yes | OSRM driving route (`originLat`, `originLon`, `destLat`, `destLon`) |

---

## Archive

| Method | Path | Auth | Description |
|--------|------|------|-------------|
| GET | `/archive/summary` | Yes | Journey stats |
| GET | `/archive/journeys` | Yes | Paginated history |
| GET | `/archive/journeys/:id` | Yes | Journey detail |
| GET | `/archive/preservation` | Yes | CO₂ avoided (from completed trips) |
| POST | `/archive/export-carbon-report` | Yes | Generate PDF → Garage URL |

---

## Notifications

| Method | Path | Auth | Description |
|--------|------|------|-------------|
| GET | `/notifications` | Yes | Inbox (`unreadOnly`, pagination) |
| PATCH | `/notifications/:id/read` | Yes | Mark read |
| POST | `/notifications/read-all` | Yes | Mark all read |

---

## Content & config

| Method | Path | Auth | Description |
|--------|------|------|-------------|
| GET | `/content/help` | No | FAQ / help items |
| GET | `/config` | No | Client feature flags |
| GET | `/config/health` | No | Liveness for load balancers |

---

## Admin (role: admin)

Prefix: `/v1/admin` — proxies ml-serving where noted.

| Method | Path | Description |
|--------|------|-------------|
| GET | `/admin/ml/graph` | 29-city spatial graph |
| GET | `/admin/ml/forecast` | All-city ML forecast |
| GET | `/admin/ml/live-accuracy` | Live 2h accuracy vs Open-Meteo |
| GET | `/admin/ml/health` | ML service health |
| GET | `/admin/ml/drift` | Latest drift snapshot |
| POST | `/admin/ml/drift/capture` | Trigger drift capture |
| GET | `/admin/ml/drift/history` | Drift time series |
| GET | `/admin/ml/versions` | Registered model versions |
| POST | `/admin/ml/versions/register` | Register new version |
| GET | `/admin/air-quality/composition` | Admin pollutant view |
| GET | `/admin/users` | User listing (`limit`, `offset`) |
| GET | `/admin/trips` | Trip listing (`limit`, `offset`, `status`) |

---

## ML serving API (`services/ml-serving`)

FastAPI on port **8500**. Optional auth via `X-API-Key` or `Authorization: Bearer` when `ML_API_KEY` is set.

### Health

| Method | Path | Auth | Response |
|--------|------|------|----------|
| GET | `/`, `/healthz`, `/readyz` | No | `{ status, model_version, cities, window, features }` |

### POST `/infer`

Low-level tensor inference.

**Request:**

```json
{
  "tensor": [[[...]]] 
}
```

Shape: `(1, 29, 48, 14)` float32, **already normalized** per-city.

**Response:**

```json
{
  "output": [[[pm25, pm10, no2], ...]],
  "model_version": "student-29city-v1"
}
```

Shape: `(1, 29, 3)` normalized pollutants.

### GET `/forecast`

Fetches live Open-Meteo, builds window, runs ONNX, returns physical units.

| Query | Description |
|-------|-------------|
| `lat`, `lon` | Optional — returns nearest city only |

**Response:**

```json
{
  "model_version": "student-29city-v1",
  "asof": "2026-06-14T12:00:00+05:30",
  "target_cols": ["pm25", "pm10", "no2"],
  "predictions": [
    {
      "city": "Delhi",
      "lat": 28.61,
      "lon": 77.21,
      "pm25": 92.5,
      "pm10": 120.1,
      "no2": 45.2,
      "us_aqi": 170,
      "category": "Unhealthy"
    }
  ]
}
```

### GET `/graph`

City nodes + weighted edges for visualization (matches training graph params).

### GET `/evaluate/live-2h`

Compares model predictions (window ending 2h ago) against current Open-Meteo readings. Returns per-pollutant MAE, RMSE, R², MAPE.

---

## Error codes

| Code | Meaning |
|------|---------|
| 400 | Validation error |
| 401 | Missing / invalid auth |
| 403 | Forbidden (e.g. non-admin) |
| 404 | Not found |
| 409 | Conflict (email taken) |
| 422 | ML tensor shape mismatch |
| 502 | Upstream failure (Open-Meteo, ML) |
| 503 | Model not loaded |

---

## Related

- [architecture.md](./architecture.md) — system design
- [environment.md](./environment.md) — `ML_SERVICE_URL`, `ML_SERVICE_API_KEY`, ports
- [ui-guide.md](./ui-guide.md) — which screens call which endpoints
