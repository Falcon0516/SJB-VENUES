# A05 — Customiser & AI, Reports, Realtime, Workers & OpenAPI Return Notes

## 1. Completion Status

- **Complete**:
  - **Customiser & AI (`backend/app/modules/customiser/`)**:
    - Offline rule-based parser (`rules_parser.py`) supporting occupancy, event types, stage, facilities & synonyms, AC, accessibility, Indian currency & word budgets (`40k`, `₹1,20,000`, `forty thousand`, `1.5 lakh`), clock ranges, and relative IST (`Asia/Kolkata`) date resolution clamped to `booking.min_lead_hours` / `booking.advance_window_days`.
    - PII redaction (`emails`, `phones`, `PAN`, `Aadhaar`, `GSTIN`, self-introduced names) and prompt-injection neutralization (`redaction.py`) enforced before persistence and before any LLM call.
    - Optional `LLMClient.generate_json(system, user, schema)` (`llm_parser.py`) with JSON schema generated dynamically from the published `FormDefinition(key="customiser")`, one-retry validation fallback to rules, Redis monthly spend guard (`ai.monthly_budget_paise`) with staff alert on exhaustion, Redis text-hash parse caching, and token-bucket rate limiting.
    - SQL capacity filter (`>= 90%` of requested attendance, flagging `< 100%` as `tight_capacity`), GiST `tstzrange` overlap check against blocking `Booking` and active `Block` rows (plus nearest-slot alternatives when requested), booking window/operating hours check, required facility match, integer-paise worked-example pricing (`pricing_helper.py`), `<= 1.15x` budget filter (`over_budget` flag), deterministic weighted scoring (`scorer.py`) using `ai.weights`, suggested layout/add-ons, missing-preference prompts, and `prefill` booking payload.
    - Fact-bound explainer (`explainer.py`) for top 3 matches with post-validation rejecting unknown venue names or invented numbers/prices and falling back to deterministic templates.
    - Endpoints: `POST /api/v1/customiser/parse`, `POST /api/v1/customiser/recommend`, `DELETE /api/v1/me/customiser-history`.
  - **Reports, Staff Dashboard & Exports (`backend/app/modules/reports/`)**:
    - `GET /api/v1/staff/dashboard`: KPI tiles (`pending`, `needs_principal`, `todays_events`, `revenue_this_month`, `utilisation`) with 7-day sparklines & deltas, SLA-breached queue, today's schedule, upcoming 7 days, and recent activity feed, scoped for `venue_coordinator`.
    - `GET /api/v1/staff/reports/{type}` supporting all 9 canonical types (`utilisation` with 7x24 IST heatmap, `revenue` by venue/add-on/month, `peak_hours`, `approval_turnaround` median & p90 per role, `internal_vs_external`, `top_renters`, `cancellations_and_refunds`, `deposits` with release eligibility, and `executive_summary` gated by `reports.executive` with plain-language summary and 6 Principal headline numbers).
    - `GET /api/v1/staff/reports/{type}/export?format=pdf|xlsx` (WeasyPrint branded PDF and XLSX via `openpyxl` or zero-dependency OOXML fallback, synchronous stream or `?async=true` background job + `GET /api/v1/staff/reports/exports/{job_id}`).
    - `GET /api/v1/admin/jobs` (`config.integrations` / Super Admin only): worker metrics, cron schedules, and failed-job dead-letter list.
  - **Realtime SSE (`backend/app/modules/realtime/`)**:
    - `POST /api/v1/staff/stream/token` (120s Redis-backed token capturing staff RBAC permissions and `venue_coordinator` venue scope) and `GET /api/v1/staff/stream` (token or Bearer auth, permission-scoped Redis pub/sub channels for `request.created`, `request.updated`, `request.decided`, `calendar.changed`, `payment.captured`, `notification.created`, `Last-Event-ID` ring-buffer replay, and 20s `: heartbeat`).
  - **Background Jobs (`backend/app/workers/jobs/`)**:
    - `metrics.py` (Redis metrics + DLQ), `reports.py` (async PDF/XLSX export to private bucket), `retention.py` (30-day `customiser_requests`, expired `idempotency_keys`, expired stream tokens/history, stale OTPs), `notifications.py` (retry with exponential backoff + DLQ), `webhooks_retry.py` (retry + DLQ), `images.py` (WebP variant + blurhash processing), and `__init__.py` (`WORKER_FUNCTIONS`, `CRON_JOBS`).
  - **OpenAPI, API Collections & Dart Client (`backend/scripts/export_openapi.py`, `docs/api/`, `packages/api_client/lib/src/generated/`)**:
    - Verified 199-path `docs/api/openapi.json` (`--strict-app --check` after A01 mounted all Phase 2 routers), verified Postman v2.1 (`docs/api/sjb_venue_hub.postman_collection.json`) & Bruno (`docs/api/bruno/`) route alignment against all 199 paths, and regenerated typed Dart Dio DTOs & `SjbApiClient` into `packages/api_client/lib/src/generated/` via `make api-client` (`kOpenApiPathCount = 199`, `--check-dart-client` & `sh tools/generate_api_client.sh --check` verified).
  - **Tests (`backend/tests/unit/{customiser,reports,realtime}/`)**:
    - 60 passing tests covering all A05 features (89% coverage across A05 modules).
- **Partial**: None (A01 also completed mounting A05 routers in `app/main.py`, wiring `WORKER_FUNCTIONS`/`CRON_JOBS` in `app/workers/worker.py`, enhancing `audit`, and adding `tools/generate_api_client.sh`).
- **Blocked**: None.

## 2. Contract Changes

No changes were made to `docs/contracts/enums.md`, `docs/contracts/permissions.md`, `docs/contracts/settings_keys.md`, or `docs/contracts/error_codes.md`.

## 3. Requests for Other Agents

- **Core / Integrator (`backend/pyproject.toml` — optional enhancement)**:
  1. [RESOLVED by A01] Mounted A05 routers under `/api/v1` in `backend/app/main.py` and registered `GET /api/v1/admin/jobs` (`config.integrations`) in `backend/tests/unit/core/test_rbac_matrix.py`.
  2. [RESOLVED by A01] Wired `WORKER_FUNCTIONS` and `CRON_JOBS` from `app.workers.jobs` into `WorkerSettings` in `backend/app/workers/worker.py`.
  3. [RESOLVED by A01/A05] Created `tools/generate_api_client.sh`, refreshed `docs/api/openapi.json` (`199` paths), and regenerated `packages/api_client/lib/src/generated/` via `make api-client`.
  4. (Optional) Add `openpyxl>=3.1.5,<4.0.0` to `backend/pyproject.toml` if preferred over the zero-dependency OOXML `.xlsx` writer in `app/modules/reports/exporters.py`.
- **A01 (`backend/app/modules/audit/`)**:
  - [RESOLVED by A01] Added human-readable summary generation, before/after diff fields, `actor`/`from`/`to` alias query parameters, and CSV export (`GET /admin/audit/export`).

## 4. Verification Commands Run

Executed inside `sjb-venue-hub/` after the final edit:

```sh
docker compose -f infra/docker-compose.yml exec -T api sh -c \
  'ruff check app/modules/customiser app/modules/reports app/modules/realtime app/workers/jobs/metrics.py app/workers/jobs/reports.py app/workers/jobs/retention.py app/workers/jobs/notifications.py app/workers/jobs/webhooks_retry.py app/workers/jobs/images.py scripts/export_openapi.py tests/unit/customiser tests/unit/reports tests/unit/realtime && \
   mypy app/modules/customiser app/modules/reports app/modules/realtime app/workers/jobs/metrics.py app/workers/jobs/reports.py app/workers/jobs/retention.py app/workers/jobs/notifications.py app/workers/jobs/webhooks_retry.py app/workers/jobs/images.py scripts/export_openapi.py'
# Result: All checks passed! Success: no issues found in 28 source files

docker compose -f infra/docker-compose.yml exec -T \
  -e TEST_DATABASE_URL=postgresql+asyncpg://sjb:sjb_dev_password@postgres:5432/sjb_venue_hub_a05_test \
  -e REDIS_URL=redis://redis:6379/5 \
  api pytest -v tests/unit/customiser tests/unit/reports tests/unit/realtime \
  --cov=app/modules/customiser --cov=app/modules/reports --cov=app/modules/realtime \
  --cov=app/workers/jobs/metrics --cov=app/workers/jobs/reports --cov=app/workers/jobs/retention \
  --cov=app/workers/jobs/notifications --cov=app/workers/jobs/webhooks_retry --cov=app/workers/jobs/images \
  --cov-report=term-missing
# Result: 60 passed in 8.51s, 89% total coverage

make openapi
make api-client
docker compose -f infra/docker-compose.yml exec -T api python scripts/export_openapi.py --strict-app --check
python3 backend/scripts/export_openapi.py --check-dart-client
sh tools/generate_api_client.sh --check
dart analyze packages/api_client
(cd packages/api_client && flutter test)
# Result: 199 OpenAPI paths exported & strict-checked; Dart client generated (`kOpenApiPathCount = 199`, SHA-256 f6db5d21031129da841012636f4c5a7e38eb394e421846e873277a492c72062b) & up to date; dart analyze 0 issues; 4/4 Flutter package tests passed
```

## 5. Decisions Differing from Prompts

1. **Zero-dependency OOXML `.xlsx` writer with `openpyxl` preference**: Because `backend/pyproject.toml` is owned by A01 and does not currently list `openpyxl`, `app/modules/reports/exporters.py` uses `openpyxl` when installed and otherwise produces a valid multi-sheet `.xlsx` OOXML ZIP package via stdlib `zipfile` so XLSX exports work out of the box.
2. **Router auto-discovery in `backend/scripts/export_openapi.py`**: During Phase 2 development before Gate 2 mounting in `backend/app/main.py`, `export_openapi.py` safely discovered unmounted module `APIRouter`s when building `docs/api/openapi.json`; once A01 mounted all routers in `create_app()`, `--strict-app --check` passes cleanly on all 199 paths.
3. **Standalone Dart Dio code generator in `backend/scripts/export_openapi.py`**: Because `openapi-generator` CLI is not installed on the local machine and A06 structured `packages/api_client` around `dio` + `FakeApi`, `export_openapi.py --generate-dart-client` generates typed DTO models (`models.g.dart`), `SjbApiClient` (`sjb_api_client.g.dart`), and a SHA-256 freshness file (`openapi_meta.dart`) directly into `packages/api_client/lib/src/generated/` without overwriting A06's package files.
