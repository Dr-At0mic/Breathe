# UI Guide

Screens, navigation, and API usage for **web**, **mobile**, and **admin** clients.

---

## Shared concepts

| Concept | Behavior |
|---------|----------|
| **Primary location** | Saved location marked primary; drives home AQI and trip defaults |
| **Predicted AQI** | ML model-first; mobile may use on-device ONNX (`source: on_device`) before API |
| **Auth** | Web/admin: cookies; mobile: bearer tokens in secure storage |
| **Background refresh** | Mobile polls active tab every ~30s; web uses React Query |

---

## Web (`apps/web`)

**Dev URL:** `http://localhost:5173`  
**API:** `VITE_API_BASE_URL` → e.g. `http://localhost:8080/v1`

### Navigation

```
/login, /register, /forgot-password     (public)
/home                                   Home dashboard
/home/forecast                          Forecast insights
/trips                                  Trip list
/trips/plan                             Plan ahead (new trip)
/trips/:id                              Trip detail + OSRM map
/trips/drafts/:id/edit                  Edit draft
/profile                                Profile + menu
/profile/health                         Health preferences
/profile/locations                      Saved locations
/profile/locations/add                  Add location
/archive/:id                            Journey detail
/notifications                          Notification inbox
/help                                   Help & FAQ
```

### Screen → API map

| Screen | Key endpoints |
|--------|---------------|
| **Home** | `GET /air-quality/home-bundle`, `GET /air-quality/predicted` |
| **Forecast insights** | `GET /air-quality/forecast/hourly`, `/daily`, `/peaks`, `/regional-comparison` |
| **Trips** | `GET /trips` |
| **Plan ahead** | `POST /trips/drafts`, `GET /locations/saved`, `GET /routing/driving` |
| **Trip details** | `GET /trips/:id`, `GET /trips/:id/driving-route` |
| **Edit draft** | `PATCH /trips/:id`, `POST /trips/:id/confirm` |
| **Profile** | `GET /users/me`, `POST /users/me/avatar` |
| **Health prefs** | `GET/PATCH /users/me/health-preferences` |
| **Saved locations** | `GET /locations/saved`, `DELETE`, `set-primary` |
| **Archive journey** | `GET /archive/journeys/:id` |
| **Notifications** | `GET /notifications`, `PATCH :id/read` |
| **Help** | `GET /content/help` |

### Auth flow

1. Register: `request-otp` → `verify` → cookies set → redirect `/home`
2. Login: `POST /auth/login` → cookies
3. Session: silent refresh via cookie on 401

---

## Mobile (`apps/mobile`)

**Package:** `com.breathe.user`  
**API:** `API_BASE_URL` in `apps/mobile/.env` (use LAN IP for physical devices)

### Navigation

Bottom tabs with nested navigators per tab:

| Tab | Label | Root screen | Nested flows |
|-----|-------|-------------|--------------|
| 0 | HOME | `HomeScreen` | Forecast insights, AQI metrics detail |
| 1 | TRIPS | `TripsScreen` | Plan ahead, trip details, edit draft |
| 2 | PROFILE | `ArchiveScreen` | Profile, archive, settings (see below) |

**Auth routes:** `/register`, `/forgot-password` (from login)

The profile tab combines **user profile**, **archive**, and **settings** in one scrollable screen (`ArchiveScreen`), with pushes to:

- Health preferences
- Saved locations (+ add, map picker, edit)
- Notifications inbox
- Help & support
- Trip log / journey details

### Screen → API map

| Screen | Key endpoints |
|--------|---------------|
| **Home** | `home-bundle`, `predicted` (on-device ONNX first if enabled) |
| **Forecast insights** | Hourly/daily forecast, recommendations |
| **Trips** | `GET /trips` |
| **Plan ahead** | Draft create, location search, routing |
| **Trip details** | Trip + driving route polyline |
| **Edit draft** | `PATCH /trips/:id` |
| **Profile / Archive** | `GET /users/me`, `GET /archive/summary`, `GET /archive/journeys` |
| **Health prefs** | `GET/PATCH /users/me/health-preferences` |
| **Saved locations** | CRUD `/locations/saved` |
| **Notifications** | `GET /notifications` |
| **Carbon export** | `POST /archive/export-carbon-report` |
| **Push** | `POST /users/me/push-token` (after login via FCM) |

### On-device ML (mobile only)

When `ON_DEVICE_ML` is not `false`:

1. `OnDeviceMlService` loads `assets/ml/student_air_quality.onnx` + scalers
2. Fetches Open-Meteo window (same logic as ml-serving)
3. Runs ONNX via `onnxruntime` package
4. Returns `source: on_device` in predicted AQI

Falls back to `GET /air-quality/predicted` (server ML) on failure.

### Permissions

- Location: home AQI and trip planning
- Notifications: FCM push (Android/iOS)
- Camera/gallery: avatar upload

---

## Admin (`apps/admin`)

**Dev URL:** `http://localhost:5174`  
**API:** `VITE_API_BASE_URL` — admin JWT via cookies  
**Access:** User must have `role: admin` (`ADMIN_EMAIL` promoted on API startup)

### Routes

| Path | Page | Purpose |
|------|------|---------|
| `/login` | Login | Admin sign-in |
| `/` | Dashboard | ML graph, forecast bars, live accuracy, composition |
| `/ml-ops` | ML Ops | Drift history, model versions, manual drift capture |
| `/users-trips` | Users & Trips | Operational user/trip tables |

### Dashboard (`/`)

| Panel | API |
|-------|-----|
| Spatial graph | `GET /admin/ml/graph` |
| City forecast bars | `GET /admin/ml/forecast` |
| Live 2h accuracy | `GET /admin/ml/live-accuracy` |
| Pollutant composition | `GET /admin/air-quality/composition` |
| ML health badge | `GET /admin/ml/health` |

Refreshes: forecast every 5 min, accuracy every 10 min.

### ML Ops (`/ml-ops`)

| Feature | API |
|---------|-----|
| Drift snapshot | `GET /admin/ml/drift` |
| Capture now | `POST /admin/ml/drift/capture` |
| History chart | `GET /admin/ml/drift/history` |
| Version registry | `GET /admin/ml/versions`, `POST /admin/ml/versions/register` |

### Users & Trips (`/users-trips`)

| Table | API |
|-------|-----|
| Users | `GET /admin/users` |
| Trips | `GET /admin/trips` |

---

## Client comparison

| Feature | Web | Mobile | Admin |
|---------|-----|--------|-------|
| Home AQI + forecast | ✅ | ✅ | — |
| ML predicted AQI | API | On-device + API | All cities |
| Trip planning + OSRM map | ✅ | ✅ | — |
| Profile / archive | ✅ | ✅ | — |
| Push notifications | — | ✅ FCM | — |
| ML graph / drift | — | — | ✅ |
| User/trip ops | — | — | ✅ |

---

## Running the UIs

```bash
npm run web:dev      # :5173
npm run admin:dev    # :5174
cd apps/mobile && flutter run
```

Ensure API and (for admin ML panels) ml-serving are running. See [environment.md](./environment.md) for `VITE_API_BASE_URL`, `API_BASE_URL`, and `ADMIN_EMAIL`.

---

## Related

- [api-reference.md](./api-reference.md) — endpoint details
- [architecture.md](./architecture.md) — ML and data flow
