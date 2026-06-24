# V1 Home & Forecast Insights — Backend

Tracks **home / forecast** API coverage so mobile and backend stay aligned. Formal paths: [`openapi.yaml`](./openapi.yaml). Profile / Aura / insights: [`v1_profile.md`](./v1_profile.md).

---

## Core routes (typical app flows)

| Mobile UI | Endpoint | Notes |
|-----------|----------|--------|
| AQI gauge + level | `GET /v1/air-quality/current` | `aqi`, `aqiLevel`, `metrics`, `weather`, `insights` |
| Narrative | same | `narrative` + `insights.summary` / `insights.tips` |
| 24h strip | `GET /v1/air-quality/forecast/hourly` | `slots[]` |
| 7-day trend | `GET /v1/air-quality/forecast/daily` | `days[]` + `startDate` / `endDate` |
| 24h trend (7 bars) | derived client-side from `slots` | optional sampling |
| Health card | `GET /v1/air-quality/recommendations` | `title`, `body`, `imageUrl`, `items[]`; authenticated responses merge **`/users/me/health-preferences`** into leading `items` when flags match AQI; **`personalization.applied`** / **`personalization.source`** when extras are added |

Query context: **`lat` + `lon`** or **`placeId`**; optional **`units`** on current.

---

## V1 extensions (Forecast Insights)

### 1. Regional / peer AQI

`GET /v1/air-quality/regional-comparison?lat={lat}&lon={lon}`

| Query | Default | Description |
|-------|---------|-------------|
| `radiusKm` | `25` | Clamped **5–100** km |
| `limit` | `3` | Max **6** |

Response: `reference` + `peers[]` (label, distanceKm, aqi, aqiLevel). Directional offset peers; labels from reverse geocode when available.

### 2. Peak pollution windows

`GET /v1/air-quality/peaks?lat={lat}&lon={lon}`

| Query | Default | Description |
|-------|---------|-------------|
| `windowDays` | `14` | Clamped **1–16** |

Response: `windows[]` with `id`, `label`, `typicalLocalTime`, `relativeIntensity` (0–1), `note`. **Forecast-window** aggregation, not long-term climatology.

### 3. Personalized recommendations

No `userPreferences` query param. Server uses health preferences when the user is authenticated. Extra `items` when e.g. `asthmaFriendly` + AQI, `pollen` + AQI, `uv` + AQI thresholds match. `personalization.applied` is **true** only if at least one extra item was added.

---

## Mobile checklist

- [x] Home: `current`, `forecast/hourly`, `forecast/daily`, `recommendations`
- [x] Forecast Insights: `regional-comparison`, `peaks`
- [x] Health: `recommendations` + **`personalization`**
- [ ] Unify **`locationParams`** with device / saved location (currently `AirQualityRepository.defaultHomeParams`)

---

## Related

- [`openapi.yaml`](./openapi.yaml)
- [`API.md`](./API.md)
- [`v1_profile.md`](./v1_profile.md) — Aura / `insights.source` (`aura_off`, etc.)
- Former “pending” notes: [`PENDING_V1_HOME_API.md`](./PENDING_V1_HOME_API.md) (archive pointer)
