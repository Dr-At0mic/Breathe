# V1 Profile & Health — Backend

Tracks **profile**, **health preferences**, and how they affect **air-quality insights**. Formal contract: [`openapi.yaml`](./openapi.yaml). Mobile guide: [`API.md`](./API.md).

---

## Summary of this document

| Topic | Status |
|--------|--------|
| `GET` / `PATCH` `/users/me` | In OpenAPI — profile display name & avatar ref |
| `POST` `/users/me/avatar` | Multipart `file` |
| `GET` / `PATCH` `/users/me/health-preferences` | Full prefs including **`auraInsightEnabled`** on PATCH |
| `GET` / `PATCH` `/users/me/notifications` | Notification settings |
| **Aura Insight toggle** | Persisted via PATCH; **`GET /air-quality/current`** respects it for `insights` (no LLM when off) |

---

## Core routes (wired in app)

| Mobile UI | Endpoint | Notes |
|-----------|----------|--------|
| Profile | `GET` / `PATCH` `/v1/users/me` | Display name, optional `avatarUrl` |
| Avatar upload | `POST` `/v1/users/me/avatar` | `multipart/form-data`, field **`file`** |
| Health preferences screen | `GET` `/v1/users/me/health-preferences` | Returns `pollen`, `asthmaFriendly`, `uv`, `pm25`, **`auraInsightEnabled`** |
| Save health prefs | `PATCH` `/v1/users/me/health-preferences` | **Send all toggles the user changed**, including **`auraInsightEnabled`**, so Aura state persists |
| Notifications | `GET` / `PATCH` `/v1/users/me/notifications` | |
| Push token | `POST` `/v1/users/me/push-token` | `{ token, platform }` |

---

## Aura Insight (`auraInsightEnabled`)

### Persistence

- **GET** `/users/me/health-preferences` includes `auraInsightEnabled` (boolean; DB default `true` in `user_health_preferences`).
- **PATCH** `/users/me/health-preferences` accepts optional:
  - `pollen`, `asthmaFriendly`, `uv`, `pm25`, **`auraInsightEnabled`**
- Client should include **`auraInsightEnabled`** in the PATCH body when the user toggles Aura on the Health Preferences screen (same pattern as other switches).

### Effect on air quality “insights”

When **`false`** for the authenticated user:

- **`GET /v1/air-quality/current`** still returns numeric AQI, `narrative`, `metrics`, `weather`.
- **`insights`** uses **template** summary/tips only (same style as LLM-off fallback).
- **`insights.source`** is **`aura_off`** — **no** call to the LLM and **no** read from Redis LLM cache for that enrichment.

When **`true`** (or unset/default):

- Behavior unchanged: **`llm`** / **`cache`** / **`fallback`** according to `LLM_API_KEY` and cache, as documented in [`API.md`](./API.md).

### Downstream

- **`GET /v1/air-quality/recommendations`** uses the same insight pipeline via **`getCurrent`** (with a single health-preferences read), so **`insightsSource`** can also be **`aura_off`** when Aura is disabled.
- Health-profile **personalized** `items` (asthma / pollen / UV) still apply from the same prefs object when thresholds match; only the **LLM layer** is skipped for Aura-off.

---

## Client checklist

- [x] On Health Preferences save, **`PATCH`** body includes **`auraInsightEnabled`** matching the toggled control. *(Flutter app aligned.)*
- [x] Home / forecast UI can show a subtle indicator when **`insights.source === 'aura_off'`** (optional). *(Implemented on home narrative.)*
- [ ] After toggling Aura, refresh **`GET /air-quality/current`** — user returns to home or pulls to refresh for fresh copy.

---

## Related files

- OpenAPI: [`openapi.yaml`](./openapi.yaml) — `HealthPreferences`, `AirInsights.source`, `PATCH /users/me/health-preferences`
- Home / forecast extras: [`v1_home.md`](./v1_home.md)
