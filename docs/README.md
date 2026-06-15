# Breathe documentation

Canonical project documentation lives in this folder.

**Full thesis cross-check:** [../README.md#project-report](../README.md#project-report) (root README — Project report section).

| Doc | Description |
|-----|-------------|
| [architecture.md](./architecture.md) | System design — ML, serving, API, clients |
| [**model.md**](./model.md) | **Model architecture, visualizations, offline & live evaluation** |
| [api-reference.md](./api-reference.md) | REST + ML serving endpoints |
| [ui-guide.md](./ui-guide.md) | Web, mobile, admin screens |
| [environment.md](./environment.md) | Environment variables |
| [security-and-pending.md](./security-and-pending.md) | Security audit + deploy checklist |

Per-service quick starts: `services/api/README.md`, `services/ml-serving/README.md`, `apps/web/README.md`, `apps/mobile/README.md`, `apps/admin/README.md`.

**Legacy notes** (gap analysis, build logs, old API integration guides) are kept locally under `docs/development/` — that folder is gitignored and not part of the published doc set.
