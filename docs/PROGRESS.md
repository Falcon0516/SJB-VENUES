# SJB Venue Hub — Build Progress

Every agent updates only its own section below and logs any cross-agent needs under **Requests to other agents**.

## A01 — Backend foundation
- Status: done
- Contracts published: `docs/contracts/enums.md`, `docs/contracts/permissions.md`, `docs/contracts/settings_keys.md`, `docs/contracts/error_codes.md`, and `backend/app/core/enums.py` are complete — all downstream agents may proceed.
- Completed:
  - Infra (`infra/docker-compose.yml`, `infra/docker-compose.prod.yml`, `infra/docker/postgres/init.sql`, `infra/nginx/nginx.conf`, `Makefile`, `.env.example`, `.gitignore`, `backend/Dockerfile`, `backend/pyproject.toml`).
  - Core (`backend/app/core/*`: config with production dev-adapter guard + `NoDecode` CSV origins, async SQLAlchemy 2.x + UUID v7 + mixins, 46-table v1 models, Redis, structlog JSON + PII redaction + security headers, `AppError` JSON encoding + handlers, Argon2id/JWT/OTP/TOTP/Fernet security, Redis idempotency & token-bucket rate limiter, opaque cursor pagination, paise/INR/words helpers, UTC/IST/tstzrange/FY helpers, EventBus + Redis pub/sub, health/readiness/metrics, OpenAPI exporter, idempotent `seed_min`).
  - Alembic v1 migration `0001_v1_initial` (`backend/alembic/versions/0001_v1_initial_schema.py`) with `bookings_no_overlap` & `blocks_no_overlap` GiST exclusion constraints, `booking_reference_seq` + `trg_bookings_before_write`, and `trg_audit_log_immutable` + `REVOKE UPDATE, DELETE`.
  - Adapters (`backend/app/adapters/*`): `DevAuthProvider`/`FirebaseAuthProvider`, `MockPaymentProvider`/`RazorpayPaymentProvider`, `ConsoleSMSAdapter`/`GatewaySMSAdapter`, `SMTPEmailAdapter`/`SendGridEmailAdapter`, `S3StorageAdapter`, `LogPushAdapter`/`FCMPushAdapter`, `NoneLLMAdapter`/OpenAI/Gemini/Anthropic.
  - Modules: `auth` (renter Firebase/dev, email OTP, phone OTP + dev demo bypass `123456`, password, rotating refresh tokens with reuse detection + `FOR UPDATE`, staff 2FA with TOTP/recovery/email/`000000` local bypass, microsecond session revocation, staff portal enforcement), `rbac` (5 seeded roles, 36 permissions, `require_permission`, `require_any_permission`, `require_venue_access`, `/staff/me`, `/admin/roles`), `audit` (append-only + cursor query), `settings` (typed Pydantic registry, versioning, restore, Redis cache, `/settings/public`, `/admin/settings`).
  - Worker entrypoint (`backend/app/workers/worker.py`) and FastAPI entrypoint (`backend/app/main.py`).
- Verification: `make up` (all 6 containers `Up (healthy)`), `make reset-db` (downgrade base -> upgrade head -> `seed_min`), `make lint` (`ruff` clean, `mypy --strict` 0 issues across 63 files), `make test` (31/31 passed, 90% coverage), live `/docs`, `/readyz`, Mailpit OTP, dev Google auth, staff 2FA `000000`, and MinIO presigned PUT + public read all passed.

## A02 — Catalog, pricing, media & seed
- Status: pending

## A03 — Availability, bookings & approvals
- Status: pending

## A04 — Payments, invoices & notifications
- Status: pending

## A05 — AI customiser, reports, realtime & OpenAPI
- Status: pending

## A06 — Flutter design system & core packages
- Status: pending

## A07 — Renter app (part 1)
- Status: pending

## A08 — Renter app (part 2)
- Status: pending

## A09 — Staff console core
- Status: pending

## A10 — Admin, superadmin & QA
- Status: pending

## Requests to other agents
_(None yet)_
