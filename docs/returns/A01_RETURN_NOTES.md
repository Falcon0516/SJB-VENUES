# A01 — Backend Foundation & Gate 2 Integration Return Notes

## 1. Completion Status

- **Complete (Phase 1 Foundation)**:
  - **Contracts (`docs/contracts/`)**: `enums.md`, `permissions.md`, `settings_keys.md`, `error_codes.md`, mirrored in `backend/app/core/enums.py`.
  - **Infra & Tooling (`infra/`, `Makefile`, `.env.example`, `.gitignore`, `backend/Dockerfile`, `backend/pyproject.toml`, `tools/generate_api_client.sh`)**:
    - Docker Compose stack (`postgres:16`, `redis:7-alpine`, `pgsty/minio`, `pgsty/mc`, `axllent/mailpit`, `api`, `worker`, plus `prod` profile `nginx:alpine` and `infra/docker-compose.prod.yml`).
    - Added read-only `../assets_src:/assets_src:ro` and `../tools:/tools:ro` volume mounts on both `api` and `worker` in `infra/docker-compose.yml` so `make seed` (`scripts/seed.py`) uploads assets via `/tools/seed_media.py` inside the container cleanly.
    - Created executable `tools/generate_api_client.sh` wrapping `python3 backend/scripts/export_openapi.py --generate-dart-client` (and `--check` / `--check-dart-client` modes) referenced by `make api-client`.
  - **Core (`backend/app/core/`)**:
    - `config.py`, loop-safe async SQLAlchemy engine/session (`database.py`) and loop-safe async Redis pool (`redis.py`), 46-table `models/`, `errors.py`, `security.py`, `idempotency.py`, `rate_limit.py`, `pagination.py`, `money.py`, `time.py`, `logging.py`, `events.py`, `health.py`, `openapi.py`, and `seed.py` (`seed_invoice_defaults` now seeds canonical `DEFAULT_INVOICE_TEMPLATE_DICT` with legacy fallback).
  - **Migrations (`backend/alembic/versions/0001_v1_initial_schema.py`)**: exclusion constraints (`bookings_no_overlap`, `blocks_no_overlap`), `booking_reference_seq` + `trg_bookings_before_write`, and immutable `audit_log` triggers/revocations.
  - **Adapters & Foundation Modules (`backend/app/adapters/`, `backend/app/modules/{auth,rbac,audit,settings}/`)**:
    - Enhanced `audit` (`schemas.py`, `service.py`, `router.py`): computed field-level `diff` via `app.core.publishing.compute_diff`, deterministic human-readable `summary` strings, backwards-compatible `actor`/`from`/`to` query parameter aliases alongside `actor_id`/`from_dt`/`to_dt`, and `GET /api/v1/admin/audit/export` (`PermissionCode.AUDIT_VIEW`) producing formula-safe UTF-8 CSV attachments.
- **Complete (Phase 2 Gate 2 Integration)**:
  - **`backend/app/main.py`**: Mounted all A01–A05 routers under `/api/v1` respecting route precedence (`availability.public_router` ahead of filtered `venues.public_router`, `availability.holds_router` ahead of `bookings.router`, `bookings.staff_router` ahead of `approvals.staff_router`, plus all `catalog`, `pricing`, `media`, `cms`, `forms`, `contact`, `payments`, `invoices`, `notifications`, `customiser`, `reports`, and `realtime` routers). Confirmed 199 OpenAPI paths with zero duplicate routes or OpenAPI warnings.
  - **`backend/app/workers/worker.py`**: Wired and deduplicated all 20 ARQ worker functions (`heartbeat`, `BOOKING_JOB_FUNCTIONS`, `process_media_job`, `reconcile_pending_payments_job`, `process_webhook_retry_job`, `generate_invoice_pdf_job`, `dispatch_notification_job`, `sweep_pending_notifications_job`, `dispatch_event_notifications_job`, `process_venue_media_variants_job`, `generate_report_export_job`, `run_retention_cleanup_job`, `retry_failed_webhook_job`, `sweep_webhook_retries_job`, plus dynamic `app.workers.jobs.WORKER_FUNCTIONS`) and all 9 cron jobs (`BOOKING_CRON_JOBS`, daily 02:30 IST / 21:00 UTC `run_retention_cleanup_job`, 5-minute `sweep_pending_notifications_job` & `sweep_webhook_retries_job`, plus `app.workers.jobs.CRON_JOBS`).
  - **Tests (`backend/tests/unit/core/`)**: Updated `test_rbac_matrix.py` to test all 125 registered `/api/v1/admin/*` + `/api/v1/staff/me` routes (including `GET /api/v1/admin/jobs` and `GET /api/v1/admin/audit/export`) plus all 39 protected non-auth `/api/v1/staff/*` routes; added OpenAPI uniqueness + ARQ registry assertions (`test_core_primitives.py`), audit diff/summary/alias/CSV export assertions (`test_settings_audit_idempotency_ratelimit.py`), and family-scoped refresh rotation verification (`test_auth_and_refresh.py`).
- **Partial**: None within A01 ownership.
- **Blocked**: None.

## 2. Contract Changes

No edits were made to `docs/contracts/{enums,permissions,settings_keys,error_codes}.md`. `docs/api/openapi.json` was regenerated via `make openapi` (`199` paths).

## 3. Requests / Handoff Notes for Other Agents

- **Phase 3 / A05**: `make api-client` (`tools/generate_api_client.sh`) is ready to regenerate `packages/api_client/lib/src/generated/` against the updated 199-path `docs/api/openapi.json` (`sh tools/generate_api_client.sh` / `--check-dart-client`). Note A05's optional `openpyxl` dependency request remains open (`reports/exporters.py` built-in OOXML writer already passes all tests).
- **Running Docker stack**: All 6 services (`api`, `worker`, `postgres`, `redis`, `minio`, `mailpit`) remain running and healthy.

## 4. Verification Commands Run

Executed inside `sjb-venue-hub/` after the final code changes:

```sh
chmod +x tools/generate_api_client.sh
sh -n tools/generate_api_client.sh
DART_OUT_DIR=/tmp/sjb_dart_smoke sh tools/generate_api_client.sh
DART_OUT_DIR=/tmp/sjb_dart_smoke sh tools/generate_api_client.sh --check-dart-client
rm -rf /tmp/sjb_dart_smoke
make seed-min          # seed_min_complete
make seed              # idempotent demo seed (catalog=6 venues, 18+12 media, 13 bookings)
make openapi           # Exported 199 paths to docs/api/openapi.json
make lint              # ruff check app tests alembic -> All checks passed!
                       # mypy app -> Success: no issues found in 174 source files
make test              # pytest -v --cov=app --cov-report=term-missing -> 171 passed (86% total coverage)
docker compose -f infra/docker-compose.yml ps
```

Also verified live against the running stack:
- `GET http://localhost:8000/healthz` -> `200 {"status":"ok","env":"local"}`
- `GET http://localhost:8000/readyz` -> `200 {"status":"ready","checks":{"database":"ok","redis":"ok","storage":"ok"}}`
- `GET http://localhost:8000/openapi.json` -> `200` (`199` paths, zero duplicate `(method, path)` routes, zero OpenAPI warnings)
- `worker` container logs -> `arq_worker_started` with `function_count=20`, `cron_count=9`, and executed cron/job dispatches cleanly.

## 5. Key Implementation Decisions

1. **Loop-scoped database & Redis clients (`app/core/database.py`, `app/core/redis.py`)**: Scoped cached `AsyncEngine` and `Redis` clients to the active running asyncio event loop while pruning closed loops, preserving single-pool reuse in production while preventing cross-test closed-loop `/readyz` `503` failures when function-scoped pytest loops trigger `event_bus` or health checks.
2. **Guarded lazy `DEFAULT_INVOICE_TEMPLATE_DICT` import in `app/core/seed.py`**: Keeps `app.core.seed` decoupled at module import time while seeding the canonical A04 invoice template definition out-of-the-box.
3. **Resilient route precedence helper (`_router_without_routes` in `app/main.py`)**: Excludes superseded `GET /venues/{venue_id}/availability` route cleanly if present while mounting `availability.public_router` ahead of `venues.public_router`, guaranteeing zero OpenAPI path/method collisions.
4. **Full protected-route coverage in `tests/unit/core/test_rbac_matrix.py`**: Explicitly tests unauthenticated (`401`), renter (`403`), unpermitted staff (`403`), and allowed staff (`<500`, non-`401/403`) across all 125 `/api/v1/admin/*` + `/staff/me` routes and all 39 non-auth `/api/v1/staff/*` routes, asserting 1-to-1 parity with `app.openapi()["paths"]`.
