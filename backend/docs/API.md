# Breathe API – Mobile Integration Guide

Base URL: `http://localhost:3000/v1` (dev) | `https://api.breathe.app/v1` (prod)

---

## Authentication

All endpoints except `/config` and auth endpoints require:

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

**Signup:** Configure **SMTP** in production (`SMTP_*` in `.env`). In development, if SMTP is not set, the OTP is **logged to the server console** instead.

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
| PATCH | `/users/me/health-preferences` | Update health `{ pollen?, asthmaFriendly?, uv?, pm25?, auraInsightEnabled? }` — see [`profile_v1.md`](./profile_v1.md) |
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

**Data sources:** With `AIR_QUALITY_PROVIDER=openmeteo` (default in `.env.example`), current conditions use **Open-Meteo** air-quality and a separate **weather** snapshot (wind, temperature, humidity) from the Open-Meteo forecast API. Adapters are swappable via env.

**Insights:** `GET /air-quality/current` includes `insights` (`summary`, `tips[]`, `source`: `llm` \| `cache` \| `fallback` \| `aura_off`). `aura_off` applies when the user turns off Aura in **`PATCH /users/me/health-preferences`** (`auraInsightEnabled: false`). Otherwise, with `LLM_API_KEY`, LLM + Redis cache apply as usual.

**Profile / Aura:** see **[`docs/profile_v1.md`](./profile_v1.md)**.

**Home / forecast extras:** see **[`docs/v1_home.md`](./v1_home.md)** — regional comparison, peak windows, and recommendation personalization.

| Method | Endpoint | Query | Description |
|--------|----------|-------|-------------|
| GET | `/air-quality/current` | `lat`, `lon` or `placeId`, `units?` | Current AQI + `weather` + `insights` |
| GET | `/air-quality/forecast/hourly` | `lat`, `lon` or `placeId`, `hours?` | Hourly (24h) |
| GET | `/air-quality/forecast/daily` | `lat`, `lon` or `placeId`, `startDate`, `endDate` | Daily forecast |
| GET | `/air-quality/historical` | `lat`, `lon` or `placeId`, `startDate`, `endDate`, `granularity?` | Historical |
| GET | `/air-quality/predicted` | `lat`, `lon` or `placeId`, `startDate`, `endDate` | Predicted AQI |
| GET | `/air-quality/recommendations` | `lat`, `lon` or `placeId` *(auth)* | Health tips + health-profile `items` (see v1_home) |
| GET | `/air-quality/regional-comparison` | same + `radiusKm?`, `limit?` *(auth)* | Peer AQI cards |
| GET | `/air-quality/peaks` | same + `windowDays?` *(auth)* | Peak bands from hourly forecast |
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

### User Profile
```json
{
  "id": "uuid",
  "email": "email@example.com",
  "displayName": "Name",
  "avatarUrl": "https://...",
  "badges": [],
  "createdAt": "2024-03-24T00:00:00Z"
}
```

### Current AQI (shape includes weather + insights)
```json
{
  "aqi": 42,
  "aqiLevel": "Good",
  "narrative": "...",
  "metrics": {
    "pm25": { "value": 8.4, "unit": "μg/m³" },
    "pm10": { "value": 12, "unit": "μg/m³" },
    "humidity": { "value": 45, "unit": "%" },
    "temperature": { "value": 22, "unit": "°C" },
    "windSpeed": { "value": 3.2, "unit": "m/s" },
    "windDirectionDegrees": { "value": 180, "unit": "°" }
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

### Saved Location
```json
{
  "id": "uuid",
  "title": "Home",
  "address": "...",
  "label": "PRIMARY RESIDENCE",
  "icon": "home",
  "aqi": 12,
  "aqiStatus": "Good",
  "isPrimary": true
}
```

### Trip (list item)
```json
{
  "id": "uuid",
  "tripName": "Sydney, AU",
  "destination": "Sydney, Australia",
  "placeId": "...",
  "startDate": "2024-11-02",
  "endDate": "2024-11-10",
  "dates": "Nov 02 - 10",
  "aqi": 64,
  "aqiLevel": "Moderate",
  "temperature": 24,
  "temperatureUnit": "C",
  "weatherCondition": "cloud"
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

Use with:
- **Swagger UI** – view and test interactively
- **Postman** – Import → Link
- **Code generators** – e.g. `openapi-generator` for Dart/Flutter clients
