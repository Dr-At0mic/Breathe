# Breathe Web

React + Vite user SPA — mirrors the Flutter mobile app against the NestJS API.

## Run

```bash
cp .env.example .env   # VITE_API_BASE_URL=http://localhost:8080/v1
npm install
npm run dev             # http://localhost:5173
```

From repo root: `npm run web:dev`

Requires **API** on the URL in `.env`. ML predicted AQI uses the API’s model-first path (ml-serving behind the API).

## Routes

| Area | Paths |
|------|-------|
| Auth | `/login`, `/register`, `/forgot-password` |
| Home | `/home`, `/home/forecast` |
| Trips | `/trips`, `/trips/plan`, `/trips/:id`, `/trips/drafts/:id/edit` |
| Profile | `/profile`, `/profile/health`, `/profile/locations` |
| Other | `/notifications`, `/help`, `/archive/:id` |

## Stack

React Router, TanStack Query, Axios with JWT refresh and HttpOnly cookies.

## Docs

- [UI guide](../../docs/ui-guide.md#web-appsweb) — screens and API mapping
- [API reference](../../docs/api-reference.md) — endpoints
- [Environment](../../docs/environment.md) — `VITE_API_BASE_URL`, CORS
