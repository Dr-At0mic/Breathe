# Breathe API – Mobile Integration Guide

Base URL: `http://localhost:3000/v1` (dev) | `https://api.breathe.app/v1` (prod)

Configure the Flutter app via project root **`.env`** (`API_BASE_URL`). For Android / BlueStacks pointing at a PC-hosted API, use e.g. `http://10.0.2.2:3000/v1`. See `.env.example`.

---

## Authentication

All endpoints except `/config` and unauthenticated auth routes require:

```
Authorization: Bearer <accessToken>
```

### Auth Endpoints

| Method | Endpoint | Body | Description |
|--------|----------|------|-------------|
| POST | `/auth/login` | `{ email, password }` | Sign in |
| POST | `/auth/register/request-otp` | `{ email, password, displayName }` | Start signup — sends **6-digit OTP** to email (pending data stored in **Redis**, 10 min) |
| POST | `/auth/register/verify` | `{ email, otp }` | Complete signup — `otp` is 6 digits; returns tokens |
| POST | `/auth/refresh` | `{ refreshToken }` | Refresh token |
| POST | `/auth/logout` | — | Logout *(auth required)* |

**Signup:** Configure **SMTP** in production (`SMTP_*` in backend `.env`). In development, if SMTP is not set, the OTP is **logged to the server console** instead.

Google / Apple sign-in and password-reset-by-email flows are **not** part of this API; use email OTP signup above.

### Auth Response (login, register/verify, refresh)

```json
{
  "accessToken": "eyJ...",
  "refreshToken": "eyJ...",
  "expiresIn": 3600,
  "user": {
    "id": "uuid",
    "email": "user@example.com",
    "displayName": "Name",
    "avatarUrl": "https://...",
    "badges": []
  }
}
```

---

## User & Profile

| Method | Endpoint | Description |
|--------|----------|-------------|
| GET | `/users/me` | Current user profile |
| PATCH | `/users/me` | Update profile `{ displayName?, avatarUrl? }` |
| POST | `/users/me/avatar` | Upload avatar *(multipart/form-data, field: file)* |
| GET | `/users/me/health-preferences` | Health preferences |
| PATCH | `/users/me/health-preferences` | Update health `{ pollen?, asthmaFriendly?, uv?, pm25? }` |
| GET | `/users/me/notifications` | Notification settings |
| PATCH | `/users/me/notifications` | Update `{ enabled? }` |
| POST | `/users/me/push-token` | Register `{ token, platform: "android"|"ios" }` |

---

## Location & Geocoding

| Method | Endpoint | Query | Description |
|--------|----------|-------|-------------|
| GET | `/locations/current` | `lat?`, `lon?`, `useDeviceLocation?` (boolean) | Current location |
| GET | `/locations/search` | `q` (required), `limit?` | Place search |
| GET | `/locations/places/:placeId` | — | Place details |
| GET | `/locations/saved` | `search?`, `label?` | List saved locations |
| POST | `/locations/saved` | Body: `{ address, displayName, label, placeId, lat, lon }` | Add saved |
| GET | `/locations/saved/:id` | — | Location detail + AQI + 24h forecast |
| PATCH | `/locations/saved/:id` | Body: `{ displayName?, icon?, label? }` | Update |
| DELETE | `/locations/saved/:id` | — | Delete |
| POST | `/locations/saved/:id/set-primary` | — | Set primary |

**label:** `home` \| `work` \| `gym` \| `family` \| `custom`

---

## Air Quality

All AQ endpoints accept `lat`+`lon` **or** `placeId` as query params.

**Data sources:** With `AIR_QUALITY_PROVIDER=openmeteo` (default in backend `.env.example`), current conditions use **Open-Meteo** air-quality and a separate **weather** snapshot (wind, temperature, humidity) from the Open-Meteo forecast API. Adapters are swappable via env.

**Insights:** `GET /air-quality/current` includes `insights` (`summary`, `tips[]`, `source`: `llm` \| `cache` \| `fallback`). Set `LLM_API_KEY` (OpenAI-compatible) to enable LLM copy; responses are **cached in Redis** to reduce latency and cost. Without a key, template fallback is used.

| Method | Endpoint | Query | Description |
|--------|----------|-------|-------------|
| GET | `/air-quality/current` | `lat`, `lon` or `placeId`, `units?` | Current AQI + `weather` + `insights` |
| GET | `/air-quality/forecast/hourly` | `lat`, `lon` or `placeId`, `hours?` | Hourly (24h) |
| GET | `/air-quality/forecast/daily` | `lat`, `lon` or `placeId`, `startDate`, `endDate` | Daily forecast |
| GET | `/air-quality/historical` | `lat`, `lon` or `placeId`, `startDate`, `endDate`, `granularity?` | Historical |
| GET | `/air-quality/predicted` | `lat`, `lon` or `placeId`, `startDate`, `endDate` | Predicted AQI |
| GET | `/air-quality/recommendations` | `lat`, `lon` or `placeId` | Health tips |
| GET | `/air-quality/composition` | `lat`, `lon` or `placeId` | Air composition |

---

## Trips

| Method | Endpoint | Query/Body | Description |
|--------|----------|------------|-------------|
| GET | `/trips` | `status?` (upcoming \| draft), `limit?`, `offset?` | List trips |
| GET | `/trips/:id` | — | Trip detail |
| POST | `/trips` | `{ destination, placeId?, startDate, endDate, transportMode?, aqiOptimizationEnabled? }` | Create trip |
| POST | `/trips/drafts` | `{ destination, placeId?, startDate?, endDate?, transportMode? }` | Create draft |
| PATCH | `/trips/:id` | `{ tripName?, destination?, startDate?, endDate?, transportMode? }` | Update |
| POST | `/trips/:id/confirm` | — | Confirm draft |
| DELETE | `/trips/:id` | — | Delete |

**transportMode (create):** `car` \| `train` \| `plane`  
**transportMode (update):** `air` \| `sea` \| `rail`

---

## Archive

| Method | Endpoint | Description |
|--------|----------|-------------|
| GET | `/archive/summary` | Archive stats |
| GET | `/archive/journeys` | Past journeys (`limit?`, `offset?`) |
| GET | `/archive/journeys/:id` | Journey detail |
| GET | `/archive/preservation` | CO2 avoided |
| POST | `/archive/export-carbon-report` | Export PDF (returns `downloadUrl`) |

---

## Notifications

| Method | Endpoint | Description |
|--------|----------|-------------|
| GET | `/notifications` | Inbox (`limit?`, `offset?`) |

---

## Content & Config

| Method | Endpoint | Auth | Description |
|--------|----------|------|-------------|
| GET | `/content/help` | Yes | Help & support links |
| GET | `/config` | **No** | App config (feature flags, min version) |

---

## Common Response Shapes

### Current AQI (includes weather + insights)

```json
{
  "aqi": 42,
  "aqiLevel": "Good",
  "narrative": "...",
  "metrics": {
    "pm25": { "value": 8.4, "unit": "μg/m³" }
  },
  "weather": {
    "temperature": { "value": 22, "unit": "°C" },
    "humidity": { "value": 45, "unit": "%" },
    "windSpeed": { "value": 3.2, "unit": "m/s" },
    "windDirectionDegrees": { "value": 180, "unit": "°" },
    "fetchedAt": "2024-03-24T12:00:00Z"
  },
  "insights": {
    "summary": "Short user-facing summary.",
    "tips": ["Tip one", "Tip two"],
    "source": "llm"
  },
  "updatedAt": "2024-03-24T12:00:00Z"
}
```

---

## Error Responses

| Status | Meaning |
|--------|---------|
| 400 | Bad request (validation) |
| 401 | Unauthorized (missing or invalid token) |
| 404 | Not found |
| 409 | Conflict (e.g. email already registered) |
| 500 | Server error |

---

## OpenAPI Spec

Full OpenAPI 3.0 spec: [`docs/openapi.yaml`](./openapi.yaml)

Use with **Swagger UI**, **Postman**, or **openapi-generator** for Dart/Flutter clients.

---

## Flutter app (this repo)

- **Login:** `POST /auth/login`
- **Create account:** `RegisterScreen` → `request-otp` then `verify` (no Google/Apple UI).
