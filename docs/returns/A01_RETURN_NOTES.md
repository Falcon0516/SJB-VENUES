# A01 — Backend Foundation Return Notes

## 1. Completion Status

- **Complete**:
  - **Contracts (`docs/contracts/`)**: `enums.md`, `permissions.md`, `settings_keys.md`, `error_codes.md`, mirrored in `backend/app/core/enums.py`.
  - **Local & Prod Infrastructure (`infra/`, `Makefile`, `.env.example`, `.gitignore`, `backend/Dockerfile`, `backend/pyproject.toml`)**:
    - Docker Compose stack (`postgres:16`, `redis:7-alpine`, `pgsty/minio`, `pgsty/mc` bucket init for `public-media` and `private-docs`, `axllent/mailpit`, `api`, `worker`, plus `prod` profile `nginx:alpine` and `infra/docker-compose.prod.yml`).
    - `infra/docker/postgres/init.sql` enables `btree_gist`, `pgcrypto`, `pg_trgm` on `sjb_venue_hub` and creates `sjb_venue_hub_test` with the same extensions.
  - **Core (`backend/app/core/`)**:
    - `config.py` (Pydantic Settings with `APP_ENV=production` guard refusing dev adapters, `NoDecode` CSV/JSON `ALLOWED_ORIGINS` parsing).
    - `database.py` (async SQLAlchemy 2.x engine/session, UUID v7 via `uuid-utils`, `TimestampMixin`, `SoftDeleteMixin`).
    - `models/` (all 46 v1 tables across `auth.py`, `rbac.py`, `venues.py`, `bookings.py`, `payments.py`, `content.py`, `system.py`).
    - `errors.py` (`AppError`, canonical `{code, message, details}` envelope, safe `jsonable_encoder` handling of nested exceptions like `ValueError` inside `ValidationError`).
    - `security.py` (Argon2id passwords + strength check, HS256 JWT with microsecond `iat_us`, HMAC-SHA256 OTPs, Fernet encryption, `pyotp` TOTP + QR data URI + recovery codes).
    - `idempotency.py` (Redis `IdempotencyStore` with request payload hash verification and `IDEMPOTENCY_CONFLICT`).
    - `rate_limit.py` (atomic Lua Redis token-bucket rate limiter + `Retry-After` header).
    - `pagination.py` (opaque base64 cursor pagination `CursorPage`).
    - `money.py` (integer-paise conversions forbidding `float`, Indian digit grouping `format_inr`, `round_nearest_rupee_paise`, `amount_in_words_inr`).
    - `time.py` (UTC/IST helpers, `tstzrange` builders, Indian FY label starting 1 April).
    - `logging.py` (structlog JSON output, PII/secret redaction, `X-Request-ID`, security headers).
    - `events.py` (`EventBus` + Redis pub/sub channel `sjb:staff_events` and `subscribe_staff_events()` for SSE).
    - `health.py` (`/healthz`, `/readyz` checking Postgres/Redis/MinIO, `/metrics`).
    - `openapi.py` (`export_openapi_schema`, CLI `--output`/`--stdout`).
    - `seed.py` (idempotent `run_seed_min` seeding 5 roles, 36 permissions, 3 approval policies, 4 escalation rules, 24 settings + v1 history, 4 staff accounts, 2 renter accounts, default FY invoice counter & template v1).
  - **Migrations (`backend/alembic/`)**:
    - `0001_v1_initial_schema.py` (`upgrade` and `downgrade` verified round-trip), including `bookings_no_overlap` and `blocks_no_overlap` GiST exclusion constraints, `booking_reference_seq` + `trg_bookings_before_write`, and `trg_audit_log_immutable` + `REVOKE UPDATE, DELETE ON audit_log`.
  - **Adapters (`backend/app/adapters/`)**: `auth_provider.py`, `payment_provider.py`, `sms.py`, `email.py`, `storage.py`, `push.py`, `llm.py`, `registry.py`.
  - **Modules**:
    - `auth`: renter Google/Phone Firebase + signed dev token exchange (`POST /api/v1/auth/dev/firebase-token`, `/firebase`), email OTP, phone OTP (with `123456` demo bypass restricted to seeded demo phones in `local` + `dev`), password login, rotating refresh tokens with `SELECT ... FOR UPDATE` + family reuse detection, staff login + TOTP/recovery/email/local-`000000` 2FA, staff password reset, account lockout, session revocation (`iat_us`), and staff-on-renter-endpoint 2FA bypass prevention.
    - `rbac`: 5 seeded roles, 36 permissions, `require_permission`, `require_any_permission`, `require_venue_access`, `GET /api/v1/staff/me`, `/api/v1/admin/roles`, `/api/v1/admin/permissions`, `PUT /api/v1/admin/roles/{role_id}/permissions` with versioned Redis cache invalidation.
    - `audit`: append-only `audit.log(...)` with sensitive-field redaction and `GET /api/v1/admin/audit` cursor/filter query.
    - `settings`: typed Pydantic registry (`SETTINGS_REGISTRY` + dynamic `flags.*`), `GET /api/v1/settings/public`, `/api/v1/admin/settings*` with versioning, restore, audit logging, and Redis cache invalidation.
  - **Worker & App Entrypoints**: `backend/app/main.py`, `backend/app/workers/worker.py`.
  - **Tests (`backend/tests/unit/core/`)**: 31 passing tests covering core primitives, Alembic up/down, exclusion constraints, immutable audit trigger, auth/refresh reuse/2FA/lockout/revocation, RBAC full route matrix + venue coordinator scope, settings registry/versioning/restore, idempotency, rate limiter, health/error envelopes.
- **Partial**: None within A01 ownership (`app/modules/media` is owned by A02 and `app/modules/realtime` / `scripts/export_openapi.py` / `docs/api/openapi.json` are owned by A05).
- **Blocked**: None.

## 2. Contract Changes

No changes were made to `docs/contracts/enums.md`, `docs/contracts/permissions.md`, `docs/contracts/settings_keys.md`, or `docs/contracts/error_codes.md` beyond the initial A01 contracts.

## 3. Requests / Handoff Notes for Other Agents

- **A02**: `app/adapters/storage.py` (`S3StorageAdapter` with `presign_put`, `presign_get`, `head_object`, `put_bytes`, `get_bytes`) and `venue_media` / `documents` models & migrations are ready for `app/modules/media`.
- **A05**: `app/core/events.py` (`event_bus`, `STAFF_EVENTS_CHANNEL`, `subscribe_staff_events`) is ready for `/api/v1/staff/stream` SSE. `infra/docker-compose.yml` mounts `../docs:/docs` into `api` so `make openapi` (`scripts/export_openapi.py` or `app.core.openapi`) can write `docs/api/openapi.json` directly on the host.
- **All backend/Flutter agents**: Seeded staff emails use the `.local` domain (`super@sjbit.local`, `admin@sjbit.local`, `principal@sjbit.local`, `finance@sjbit.local`). `backend/app/modules/auth/schemas.py` defines `AppEmailStr` to permit `.local` alongside standard RFC validation; seed passwords and dev TOTP details are in `backend/app/core/seed.py`.

## 4. Verification Commands Run

Executed inside `sjb-venue-hub/` after the final edit:

```sh
make up
make reset-db          # alembic downgrade base -> alembic upgrade head -> python -m app.core.seed
make lint              # ruff check app tests alembic + mypy app (63 files, 0 issues)
make test              # pytest -v --cov=app --cov-report=term-missing (31 passed, 90% coverage)
docker compose -f infra/docker-compose.yml ps
```

Also verified live against running services:
- `GET http://localhost:8000/healthz` -> `200 {"status":"ok","env":"local"}`
- `GET http://localhost:8000/readyz` -> `200 {"status":"ready","checks":{"database":"ok","redis":"ok","storage":"ok"}}`
- `GET http://localhost:8000/docs` and `/openapi.json` -> `200` (30 routes)
- `POST /api/v1/auth/email/request-otp` -> delivered to Mailpit (`http://localhost:8025/api/v1/messages`)
- `POST /api/v1/auth/dev/firebase-token` + `POST /api/v1/auth/firebase` -> `200` session for `renter.org@example.com`
- `POST /api/v1/staff/auth/login` + `POST /api/v1/staff/auth/2fa/verify` (`000000`) + `GET /api/v1/staff/me` -> `200` with `super_admin` and 36 permissions
- MinIO presigned PUT + public read (`http://localhost:9000/public-media/...`) -> `200`

## 5. Decisions Differing from Prompts

1. **MinIO arm64 images (`pgsty/minio:latest` and `pgsty/mc:latest`)**: Used arm64-compatible MinIO/mc images in `infra/docker-compose.yml` for reliable Apple Silicon execution while keeping the S3 API identical (`public-media` anonymous read, `private-docs` private).
2. **`AppEmailStr` for `.local` staff seed emails**: `email-validator` rejects `.local` as a special-use TLD even with `test_environment=True`; `AppEmailStr` runs full `email_validator` local-part/syntax checks while permitting `.local` domains so `super@sjbit.local` etc. work in login/reset schemas.
3. **`setuptools>=69.0,<81.0` & lazy `import razorpay`**: Added `setuptools<81` (for `pkg_resources` required by `razorpay`) and deferred `import razorpay` inside `RazorpayPaymentProvider.__init__` so local `PAYMENT_PROVIDER=mock` startup does not import `razorpay` eagerly.
4. **Microsecond `iat_us` session revocation**: Added `iat_us` to access JWTs and microsecond `auth:revoked_after:{user_id}` timestamps so revoking sessions and immediately re-logging in within the same wall-clock second works deterministically.
5. **Coverage `core = "sysmon"`**: Configured `[tool.coverage.run]` with `core = "sysmon"` in `backend/pyproject.toml` so Python 3.12 tracks `asyncpg` greenlet-switched coroutines accurately.
6. **`BrandingConfig` palette tokens**: Included both blueprint §14 hex codes (`#14233C`, `#B88A44`, `#0D1829`) and `DESIGN_CONCEPT.md` hex codes (`#0F2238`, `#B08D57`, `#0A1827`) in `ALLOWED_ACCENT_TOKENS`.
7. **Live stack left running**: Per workspace rule 9, left the verified Docker Compose stack running (`api`, `worker`, `postgres`, `redis`, `minio`, `mailpit` all healthy) ready for Phase 2 agents.
