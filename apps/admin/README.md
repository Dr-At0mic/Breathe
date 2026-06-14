# Breathe Admin

React + Vite internal dashboard for ML operations and spatial visualization.

## Run

```bash
cp .env.example .env   # VITE_API_BASE_URL=http://localhost:8080/v1 (or your API PORT)
npm install
npm run dev            # http://localhost:5174
```

From repo root: `npm run admin:dev`

Requires the **API** running with an **admin** user (`ADMIN_EMAIL` in `services/api/.env` — register that account first). ML panels need **ml-serving** on `:8500`.

## Routes

| Path | Purpose |
|------|---------|
| `/` | ML dashboard — spatial graph, forecasts, live accuracy |
| `/ml-ops` | Drift history, model versions, manual capture |
| `/users-trips` | User and trip listings |

## API (proxied via `/v1/admin/*`)

- `GET /admin/ml/graph` — 29-city GCN graph
- `GET /admin/ml/forecast` — per-city model output
- `GET /admin/ml/live-accuracy` — 2h-lag accuracy vs Open-Meteo
- `GET /admin/ml/drift`, `/drift/history`, `POST /drift/capture`
- `GET /admin/ml/versions`, `GET /admin/users`, `GET /admin/trips`

## Docs

- [Model guide](../../docs/model.md) — architecture & live evaluation charts
- [UI guide](../../docs/ui-guide.md#admin-appsadmin) — screens and flows
- [API reference](../../docs/api-reference.md#admin-role-admin) — admin endpoints
- [Architecture](../../docs/architecture.md) — ML monitoring (Phase 3)

## Manual accuracy check

```bash
npm run ml:accuracy    # from repo root
```
