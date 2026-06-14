# Breathe — Status & Security (updated June 2026)

> **Scope:** `apps/`, `services/`, `ml/`, `infrastructure/`

---

## Executive summary

| Area | Status |
|------|--------|
| Server + on-device ML | ✅ |
| TypeORM migrations | ✅ |
| Web + mobile feature parity | ✅ |
| Push notifications (FCM) | ✅ mobile client + API sender |
| Admin ML dashboard + drift/versions UI | ✅ |
| Admin users & trips listing | ✅ |
| CI (build, tests, ML artifacts) | ✅ |
| HttpOnly cookie auth | ✅ |
| Phase 3 drift + retrain pipeline | ✅ |

---

## Deploy-time checklist (operator)

These are **environment / secrets** tasks, not missing code:

- [ ] Strong distinct `JWT_SECRET` / `JWT_REFRESH_SECRET` (≥256 bits)
- [ ] `CORS_ORIGINS` production allowlist
- [ ] `ML_API_KEY` + `ML_REQUIRE_AUTH=true` on ml-serving
- [ ] `docker compose -f docker-compose.yml up` (no dev overlay)
- [ ] `infrastructure/secrets/firebase-service-account.json` present on host for push
- [ ] SMTP for signup OTP emails in production
- [ ] Rotate Garage tokens — use `garage.toml.example`, never commit `garage.toml`
- [ ] Android release: copy `key.properties.example` → `key.properties` + upload keystore
- [ ] iOS push: register iOS app in Firebase, replace `GoogleService-Info.plist` + `firebase_options.dart` ios `appId`
- [ ] `inv parity` after ONNX export in release pipeline

---

## Local testing

See root `README.md` run commands section or ask for the documentation pass.

```bash
npm run docker:up          # Postgres, Redis, Garage, ML, API
npm run api:dev            # API only (local)
npm run ml:serve           # ML serving only
npm run web:dev            # User portal :5173
npm run admin:dev          # Admin portal :5174
cd apps/mobile && flutter run
npm run e2e:smoke          # health + config + admin auth gate
```

---


See [docs/README.md](./README.md). Historical gap analysis and build logs are in `docs/development/` (gitignored).
