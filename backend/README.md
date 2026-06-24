# Breathe – Backend API

Modular NestJS backend for the **Breathe** air quality prediction & travel wellness app.

## Architecture

- **Modular monolith** – domain modules within a single deployable app (not microservices)
- **REST API** – base URL: `https://api.breathe.app/v1` (or `http://localhost:3000/v1` for dev)
- **JWT auth** – Bearer token in `Authorization` header; refresh token for renewal
- **PostgreSQL** – primary database
- **Garage** – S3-compatible object storage (avatars, carbon reports)
- **Redis** – signup OTP pending state, LLM insight cache

## Modules

| Module        | Description                      |
|---------------|----------------------------------|
| **Auth**      | Login, email OTP signup, refresh, logout |
| **User**      | Profile, avatar, health prefs, notifications |
| **Location**  | Geocoding, place search, saved locations |
| **Air Quality** | Current AQI, forecasts, historical, recommendations |
| **Trips**     | Upcoming trips, drafts, confirm |
| **Archive**   | Past journeys, preservation, carbon export |
| **Content**   | Help & support |
| **Config**    | App config (no auth) |
| **Notifications** | Notification inbox |

## Quick Start (Docker)

```bash
# 1. Start infrastructure (PostgreSQL + Redis + Garage)
docker compose up -d postgres redis garage

# 2. Create Garage bucket and access keys
./scripts/setup-garage.ps1   # Windows
# or
./scripts/setup-garage.sh    # Linux/Mac

# 3. Add GARAGE_ACCESS_KEY and GARAGE_SECRET_KEY to .env

# 4. Start full stack
./scripts/start.ps1   # Windows
# or
./scripts/start.sh    # Linux/Mac
```

Or run everything at once:

```bash
cp .env.example .env
# Edit .env with JWT secrets, then:
docker compose up -d
```

**Note:** For avatars and carbon reports in Garage, run `setup-garage.ps1` or `setup-garage.sh` after Garage is up, then add the keys to `.env`. Without them, the API falls back to placeholder URLs.

## Local Development (without Docker)

```bash
npm install
cp .env.example .env
# Use SQLite: DATABASE_URL=sqlite:./data/breathe.db
# Or PostgreSQL: DATABASE_URL=postgresql://user:pass@localhost:5432/breathe
npm run start:dev
```

## Environment

| Variable           | Description                 |
|--------------------|-----------------------------|
| `PORT`             | Server port (default 3000)  |
| `API_PREFIX`       | API prefix (default v1)     |
| `JWT_SECRET`       | JWT signing secret          |
| `DATABASE_URL`     | PostgreSQL connection URL   |
| `REDIS_URL`        | Redis, e.g. `redis://localhost:6379` |
| `SMTP_*`           | Nodemailer — required in prod for signup OTP |
| `AIR_QUALITY_PROVIDER` | `openmeteo` (free) or `stub` |
| `LLM_API_KEY`      | Optional — OpenAI-compatible API for AQ tips/summary |
| `GARAGE_ENDPOINT`  | Garage S3 API (e.g. http://garage:3900) |
| `PUBLIC_MEDIA_BASE_URL` | Optional LAN URL for presigned avatars — use **S3 port 3900**, not Web UI 3909 |
| `GARAGE_ACCESS_KEY`| Garage access key           |
| `GARAGE_SECRET_KEY`| Garage secret key           |
| `GEOCODING_PROVIDER` | `nominatim` (OpenStreetMap, cached in DB) or `stub` (coordinate labels only) |
| `NOMINATIM_USER_AGENT` | Identify your app for OSM Nominatim (required in production) |
| `GOOGLE_PLACES_API_KEY` | Reserved for future Google geocoding (optional) |

## API Documentation

- **[API.md](docs/API.md)** – Mobile integration guide (endpoints, auth, examples)
- **[docs/v1_home.md](docs/v1_home.md)** – Home & forecast insights (regional comparison, peaks, personalization)
- **[docs/profile_v1.md](docs/profile_v1.md)** – Profile & health prefs, Aura / `auraInsightEnabled` behavior
- **[openapi.yaml](docs/openapi.yaml)** – OpenAPI 3.0 spec (Swagger, Postman, codegen)

## Third-Party Adapters

The app uses **adapter interfaces** for geocoding, **air quality**, and **weather** (separate providers, loosely coupled). Set `AIR_QUALITY_PROVIDER=openmeteo` for free Open-Meteo air data; weather uses Open-Meteo forecast by default when not `WEATHER_PROVIDER=stub`. Swap implementations in `AdaptersModule` with minimal changes to consumers.

1. Implement `GeocodingAdapter` (e.g. Google Places, Mapbox)
2. Implement `AirQualityAdapter` / `WeatherAdapter` (e.g. enterprise IQAir + separate weather vendor)
3. Wire them in `AdaptersModule` via `providers`

## Key Endpoints

- `POST /v1/auth/login` – Login
- `POST /v1/auth/register/request-otp` – Start signup (email OTP)
- `POST /v1/auth/register/verify` – Complete signup
- `GET /v1/users/me` – Current user
- `GET /v1/locations/current` – Current location
- `GET /v1/locations/search?q=...` – Place search
- `GET /v1/air-quality/current?lat=&lon=` – Current AQI
- `GET /v1/trips` – Trips (upcoming/draft)
- `GET /v1/archive/summary` – Archive stats
- `GET /v1/config` – App config (public)
