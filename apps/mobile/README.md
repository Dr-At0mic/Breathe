# Breathe Mobile

Flutter client (iOS / Android) for air quality, trips, and wellness — package `com.breathe.user`.

## Run

```bash
cp .env.example .env   # API_BASE_URL — use LAN IP for physical devices
flutter pub get
flutter run
```

From repo root, ensure API and (optionally) ml-serving are up. See [docs/environment.md](../../docs/environment.md) for `API_BASE_URL`, `LAN_HOST`, `ON_DEVICE_ML`, Firebase.

## Features

| Area | Notes |
|------|-------|
| Home | Live AQI, forecasts, recommendations via `home-bundle` |
| Predicted AQI | On-device ONNX first (`OnDeviceMlService`), then API |
| Trips | Plan, edit drafts, OSRM driving routes |
| Profile | Health prefs, saved locations, archive, carbon PDF export |
| Push | FCM — token registered after login (`POST /users/me/push-token`) |

On-device ML assets: `assets/ml/student_air_quality.onnx`, `scalers.json`, `model_metadata.json`. Disable with `ON_DEVICE_ML=false` in `.env`.

## Navigation

Bottom tabs: **Home**, **Trips**, **Profile** (profile + archive + settings in one hub). Auth: login, register (OTP), forgot password.

## Docs

- [UI guide](../../docs/ui-guide.md#mobile-appsmobile) — screens and flows
- [API reference](../../docs/api-reference.md) — endpoints used by the app
- [Architecture](../../docs/architecture.md) — on-device ONNX + server ML
- [Environment](../../docs/environment.md) — mobile env vars

## Release

Android signing: `android/key.properties.example` → `key.properties` (gitignored). iOS: replace placeholder `GoogleService-Info.plist` with your Firebase app config.
