# Breathe

Air quality intelligence platform for India — live AQI, GCN-TransGRU ML forecasts (29 cities), trip planning, and wellness insights.

## Monorepo layout

```
breathe/
├── apps/
│   ├── mobile/          Flutter client (iOS / Android) + on-device ONNX
│   ├── web/             React + Vite user SPA
│   └── admin/           React + Vite ML ops dashboard
├── services/
│   ├── api/             NestJS REST API (PostgreSQL, Redis, Garage S3)
│   └── ml-serving/      FastAPI + ONNX Runtime (GCN-TransGRU student)
├── ml/
│   └── training/        PyTorch teacher→student pipeline, data, export
├── infrastructure/
│   ├── docker/          Garage config, OSRM data directory
│   └── scripts/         docker-up, ml-serve, osrm-build
├── docs/                Architecture, API, UI, environment, security
├── docker-compose.yml   Full stack orchestration
└── package.json         Root scripts
```

## Quick start (local development)

### 1. Prerequisites

- Node.js 20+, Python 3.12+, Flutter 3.11+, Docker Desktop

### 2. Configuration

```bash
cp .env.example .env
cp infrastructure/docker/garage.toml.example infrastructure/docker/garage.toml
cp services/api/.env.example services/api/.env
cp services/ml-serving/.env.example services/ml-serving/.env   # if present
# apps/web, apps/admin, apps/mobile — copy .env.example → .env
```

Set `JWT_SECRET`, `JWT_REFRESH_SECRET`, `ML_API_KEY` / `ML_SERVICE_API_KEY`, and `ADMIN_EMAIL`. See [docs/environment.md](docs/environment.md).

### 3. Start services

```bash
npm run ml:install          # Python venv for ml-serving (first time)
npm run docker:up           # Postgres, Redis, Garage, ML, API, OSRM (OSRM build can take a while)
# Or run individually:
npm run api:dev             # API — PORT from services/api/.env (3000 or 8080)
npm run ml:serve            # ML serving on :8500
```

### 4. Clients

```bash
npm run web:dev             # http://localhost:5173
npm run admin:dev           # http://localhost:5174
cd apps/mobile && flutter run
```

### 5. Smoke tests

```bash
npm run e2e:smoke           # API + ML health checks
npm run ml:accuracy         # Live 2h accuracy eval
```

## ML training & export

```bash
cd ml/training
python -m venv .venv && .venv\Scripts\activate   # Windows
pip install -r requirements.txt
inv train-student           # or inv train-teacher then inv train-student
inv export-serving          # → services/ml-serving/artifacts/
inv parity                  # ONNX vs PyTorch gate
```

## Documentation

| Doc | Purpose |
|-----|---------|
| [**docs/README.md**](docs/README.md) | Documentation index |
| [**docs/model.md**](docs/model.md) | **Model architecture, charts, offline & live evaluation** |
| [**docs/architecture.md**](docs/architecture.md) | **System design — ML model, serving, API, clients** |
| [**docs/api-reference.md**](docs/api-reference.md) | **REST + ML serving endpoints** |
| [**docs/ui-guide.md**](docs/ui-guide.md) | **Web, mobile, admin screens & flows** |
| [docs/environment.md](docs/environment.md) | Environment variables (all services) |
| [docs/security-and-pending.md](docs/security-and-pending.md) | Security audit + deploy checklist |
| [services/api/docs/openapi.yaml](services/api/docs/openapi.yaml) | OpenAPI 3 spec |
| [services/api/README.md](services/api/README.md) | API service quick start |
| [services/ml-serving/README.md](services/ml-serving/README.md) | ML inference service |
| [apps/web/README.md](apps/web/README.md) · [apps/mobile/README.md](apps/mobile/README.md) · [apps/admin/README.md](apps/admin/README.md) | Client apps |
| [ml/training/README.md](ml/training/README.md) | Training pipeline |

Legacy build logs and old integration guides live in `docs/development/` (gitignored, local only).

## Architecture

```mermaid
flowchart LR
  subgraph clients [Clients]
    Mobile[apps/mobile]
    Web[apps/web]
    Admin[apps/admin]
  end
  subgraph services [Services]
    API[services/api]
    ML[services/ml-serving]
  end
  subgraph data [Data]
    PG[(Postgres)]
    Redis[(Redis)]
    Garage[Garage S3]
  end
  Mobile -->|API + on-device ONNX| API
  Web --> API
  Admin --> API
  API --> PG
  API --> Redis
  API --> Garage
  API --> ML
  ML --> OpenMeteo[Open-Meteo]
```

## Security notes

- Set strong `JWT_SECRET` / `JWT_REFRESH_SECRET` before production.
- Set `ML_API_KEY` on ml-serving and `ML_SERVICE_API_KEY` on the API.
- Do not commit `.env` or `infrastructure/docker/garage.toml`.
- See [docs/security-and-pending.md](docs/security-and-pending.md).

## License

Private / thesis project.
