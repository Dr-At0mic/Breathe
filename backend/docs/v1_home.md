# V1 Home & Forecast Insights — Backend

This file tracks **home / forecast** API coverage so mobile and backend stay aligned. Full formal spec: [`openapi.yaml`](./openapi.yaml).

---

## Core routes (already wired in typical app flows)

| Mobile UI | Endpoint | Notes |
|-----------|----------|--------|
| AQI gauge + level | `GET /v1/air-quality/current` | `aqi`, `aqiLevel`, `metrics`, `weather`, `insights` |
| Narrative | same | `narrative` + `insights.summary` / `insights.tips`; if user disabled Aura — `insights.source === "aura_off"` (see [`profile_v1.md`](./profile_v1.md)) |
| 24h strip | `GET /v1/air-quality/forecast/hourly` | `slots[]` |
| 7-day trend | `GET /v1/air-quality/forecast/daily` | `days[]` + `startDate` / `endDate` |
| 24h trend (7 bars) | derived client-side from `slots` | optional sampling |
| Health card | `GET /v1/air-quality/recommendations` | `title`, `body`, `imageUrl`, `items[]`; **Bearer required**; merges **`/users/me/health-preferences`** into leading `items` when flags match AQI |

Query context: same as elsewhere — **`lat` + `lon`** or **`placeId`**; optional **`units`** on current.

---

## Implemented V1 extensions (Forecast Insights)

### 1. Regional / peer AQI comparison

Replaces static “Industrial North / 58” style mocks.

```http
GET /v1/air-quality/regional-comparison?lat={lat}&lon={lon}
```

| Query | Default | Description |
|-------|---------|--------------|
| `radiusKm` | `25` | Clamped **5–100** km |
| `limit` | `3` | Max **6** peer cards |

**Behaviour:** Reference point = resolved `lat/lon` (or `placeId`). Three bearings (~38°, ~152°, ~274°) at ~`min(14, radiusKm×0.45)` km fetch **current AQI** at offset coordinates via the configured **air-quality adapter** (e.g. Open-Meteo). Labels from **`GeocodingAdapter.reverseGeocode`** when available; otherwise `"Nearby area (~X km)"`. Peers sorted by distance.

**Limitations:** Not true “named administrative regions” — it’s **directional peers** for fast V1. Swap adapter / add Google Places later without changing the route contract.

### 2. Peak pollution windows

```http
GET /v1/air-quality/peaks?lat={lat}&lon={lon}
```

| Query | Default | Description |
|-------|---------|--------------|
| `windowDays` | `14` | Clamped **1–16** (Open-Meteo hourly forecast cap) |

**Behaviour:** Pulls **hourly forecast** for `windowDays × 24` hours, buckets into:

- `morning_rush` — hours 06–09  
- `midday` — 11–15  
- `evening_rush` — 17–20  

Each band gets `relativeIntensity` = band average AQI ÷ max AQI in the window (0–1), plus a **template `note`**.

**Limitations:** This is **forecast-window aggregation**, not multi-year “typical rush hour” climatology. Option A from the product doc (client-only historical) remains valid for a future iteration.

### 3. Personalized recommendations (no extra query param)

`GET /v1/air-quality/recommendations` is authenticated. Server loads **`GET /users/me/health-preferences`** (same DB as user module) and **prepends** contextual `items` when:

- `asthmaFriendly` and `aqi > 50`  
- `pollen` and `aqi > 75`  
- `uv` and `aqi > 100`  

Response includes:

```json
"personalization": {
  "applied": true,
  "source": "Health profile from GET /users/me/health-preferences; extra items only when AQI crosses relevance thresholds."
}
```

`applied` is **true** only if at least one extra card was added (not merely “user is logged in”).

There is **no** `userPreferences` JSON query string in V1 (keeps mobile simple).

---

## Checklist for mobile integration

- [ ] Home: `current`, `forecast/hourly`, `forecast/daily` — unchanged  
- [ ] Forecast Insights — **regional row:** `GET .../regional-comparison`  
- [ ] Forecast Insights — **peak density:** `GET .../peaks`  
- [ ] Health / insights card: `recommendations` — expect **extra `items`** + **`personalization`**  
- [ ] Ensure **same** `lat`/`lon` or `placeId` as `AirQualityRepository.defaultHomeParams` until location pipeline is unified  

---

## Related files

- OpenAPI: [`openapi.yaml`](./openapi.yaml)  
- Mobile guide: [`API.md`](./API.md)  
