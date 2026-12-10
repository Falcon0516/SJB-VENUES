# A03 — Availability, Bookings & Approvals Return Notes

## 1. Completion Status

- **Complete**:
  - **Availability (`backend/app/modules/availability/`)**: `__init__.py`, `schemas.py`, `repository.py`, `service.py`, `router.py`
    - IST operating-hours validation with fallback to `booking.operating_hours_default`, holiday/blackout enforcement, minimum lead time, max advance days, max duration hours, and venue capacity checks.
    - Anonymised daily calendar (`GET /api/v1/venues/{slug}/availability`), hourly slot inspection (`GET /api/v1/venues/{slug}/availability/slots`), and multi-venue window search (`GET /api/v1/availability/search`).
    - Redis TTL slot holds (`POST /api/v1/bookings/holds`, `DELETE /api/v1/bookings/holds/{hold_id}`).
    - Staff calendar (`GET /api/v1/staff/calendar`) with canonical category/status colours and `venue_coordinator` assigned-venue scoping, plus single and recurring weekly block CRUD (`POST/PATCH/DELETE /api/v1/staff/blocks`, `GET /api/v1/admin/blocks/conflicts`) with overlap detection and `blocks_no_overlap` constraint translation.
  - **Bookings & State Machine (`backend/app/modules/bookings/`)**: `__init__.py`, `state_machine.py`, `pricing_bridge.py`, `schemas.py`, `repository.py`, `service.py`, `router.py`
    - Pure `BookingStateMachine`, legal transition tables, and guard checks for mode, approval policy, reason, and condition acknowledgement (`state_machine.py`).
    - Cross-module bridge (`pricing_bridge.py`) integrating optional A02 `app.modules.pricing.service.calculate_booking_quote`, optional A04 `app.modules.payments.service.issue_refund`, optional A04 `app.modules.notifications.service.dispatch_event`, `Addon` `SELECT ... FOR UPDATE` stock locking/decrementing deferred until after `quote_hash` validation, and idempotent add-on restock coordination via `booking.event_details["stock_committed"]`.
    - Idempotent `POST /api/v1/bookings` with `quote_hash` freshness (`PRICE_CHANGED`) and Postgres `bookings_no_overlap` translation into `SLOT_UNAVAILABLE` with nearest available window alternatives.
    - Renter draft update/resubmit (`PATCH /api/v1/bookings/{id}`, `POST /api/v1/bookings/{id}/submit`) preserving prior `BookingApproval` history, cancellation preview and execution (`GET /cancel-preview`, `POST /cancel`) using exact integer-paise tier math (`168h` / `48h`), reschedule with settlement (`POST /reschedule`, setting `reschedule_balance_due_paise` or issuing partial refund), callback requests (`POST /request-callback`), condition acknowledgement (`POST /acknowledge`), and HMAC-signed booking passes (`GET /api/v1/bookings/{id}/pass`, `GET /api/v1/pass/verify/{token}`).
    - Staff/Principal capabilities: `POST /api/v1/staff/bookings/internal`, `POST/POST .../undo` for Principal priority reservations (`30s` undo token + overlapping `PRIORITY_AFFECTED` tagging), and Principal overrides (`POST /api/v1/staff/bookings/{id}/override`).
  - **Approvals & Escalation (`backend/app/modules/approvals/`)**: `__init__.py`, `schemas.py`, `escalation.py`, `policy_engine.py`, `checks.py`, `repository.py`, `service.py`, `router.py`
    - Escalation rule engine supporting all 11 rule fields and 9 operators, priority ordering (`match_mode` all/any), plain-language rule summaries, admin rule CRUD, and rule tester (`POST /api/v1/admin/escalation-rules/test`).
    - Policy engine supporting `any_one`, `sequential`, and `all_required` modes plus `block_admin_only` enforcement, snapshot isolation on booking submission, and admin policy CRUD.
    - 9 automated pre-review checks (`checks.py`) and concurrency-safe staff decision flow (`POST /api/v1/staff/bookings/{id}/decision`) using `SELECT ... FOR UPDATE`, `ALREADY_DECIDED` / `VERSION_CONFLICT`, `6s` undo token (`POST .../decision/undo`) cancelling delayed notification delivery, staff queue + saved views (`Profile.extra`), bulk decision (`POST /api/v1/staff/bookings/bulk-decision`), internal notes, and call logs.
  - **Booking Background Jobs (`backend/app/workers/jobs/bookings.py` & `backend/app/workers/jobs/__init__.py`)**:
    - Idempotent `FOR UPDATE SKIP LOCKED` jobs: `expire_holds`, `expire_payment_deadlines`, `expire_stale_requests`, `complete_bookings`, `reminders`, `sla_nudges`, plus delayed notification task `deliver_delayed_booking_notification`, exported via `BOOKING_JOB_FUNCTIONS` and `BOOKING_CRON_JOBS`.
  - **Tests (`backend/tests/`)**:
    - `tests/unit/bookings/test_state_machine.py` (5 tests)
    - `tests/unit/bookings/test_bookings_lifecycle.py` (4 tests)
    - `tests/unit/bookings/harness.py` (shared A03 router/test seeder harness)
    - `tests/unit/approvals/test_escalation_engine.py` (3 tests)
    - `tests/unit/approvals/test_approvals_workflow.py` (4 tests including pooled 2-staff concurrent `any_one` race)
    - `tests/unit/availability/test_availability.py` (2 tests)
    - `tests/integration/bookings/test_booking_concurrency.py` (1 test: 50 parallel `POST /bookings` for the same slot -> `1` created, `49` `SLOT_UNAVAILABLE`, stock decremented once)
- **Assets**: None required (`_packs/A03_availability_bookings_approvals/assets/ASSET_MANIFEST.md` specifies `(none)`).
- **Blocked / Partial**: Router mounting in `backend/app/main.py` and job registration in `backend/app/workers/worker.py` are outside A03 file ownership and logged in `docs/PROGRESS.md` (`## Requests to other agents`) and Section 3 below.

## 2. Contract Changes

No changes were made to `docs/contracts/enums.md`, `docs/contracts/permissions.md`, `docs/contracts/settings_keys.md`, or `docs/contracts/error_codes.md`.

## 3. Requests to Other Agents

1. **Mount A03 routers in `backend/app/main.py`** under `/api/v1` in this route-precedence order:
   - `app.modules.availability.router`: `public_router`, `holds_router`, `staff_router`, `admin_router` (`holds_router` must be mounted before `bookings.router.router` so `/bookings/holds` does not collide with `/bookings/{booking_id}`)
   - `app.modules.bookings.router`: `staff_router` (must be mounted before `approvals.router.staff_router` so `/staff/bookings/internal` precedes `/staff/bookings/{booking_id}`)
   - `app.modules.approvals.router`: `admin_escalation_router`, `admin_policies_router`, `staff_router`
   - `app.modules.bookings.router`: `router`, `pass_router`
2. **Register booking worker tasks in `backend/app/workers/worker.py`**:
   - Import `BOOKING_JOB_FUNCTIONS` and `BOOKING_CRON_JOBS` from `app.workers.jobs.bookings` and merge them into `WorkerSettings.functions` and `WorkerSettings.cron_jobs`.
3. **Clear lock contention on `sjb_venue_hub_test` before Gate QA**:
   - During A03 verification, `pg_stat_activity` on `sjb_venue_hub_test` showed a long-lived `idle in transaction` session (PID `3478`) blocking sibling schema/seed queries. A03 verification used an isolated PostgreSQL database (`sjb_venue_hub_a03_test` with `btree_gist`, `pgcrypto`, `pg_trgm`) and Redis DB `/2`.

## 4. Verification Commands Run

Executed inside `sjb-venue-hub/` against the running Compose stack after the final code edit:

1. **Lint (`ruff check`)**:
   ```sh
   docker compose -f infra/docker-compose.yml exec -T api ruff check \
     app/modules/availability app/modules/approvals app/modules/bookings \
     app/workers/jobs/bookings.py \
     tests/unit/bookings tests/unit/approvals tests/unit/availability tests/integration/bookings
   ```
   Result: `All checks passed!` (`0` errors).

2. **Type Check (`mypy --strict`)**:
   ```sh
   docker compose -f infra/docker-compose.yml exec -T api mypy --strict --follow-imports=silent \
     app/modules/availability app/modules/approvals app/modules/bookings \
     app/workers/jobs/bookings.py
   ```
   Result: `Success: no issues found in 21 source files`.

3. **Full A03 Test Suite (`pytest`)**:
   ```sh
   docker compose -f infra/docker-compose.yml exec -T \
     -e TEST_DATABASE_URL=postgresql+asyncpg://sjb:sjb_dev_password@postgres:5432/sjb_venue_hub_a03_test \
     -e REDIS_URL=redis://redis:6379/2 \
     api pytest tests/unit/bookings tests/unit/approvals tests/unit/availability tests/integration/bookings -v --tb=short
   ```
   Result: `19 passed, 56 warnings in 9.31s` (`0` failed, `0` skipped).

4. **50-Parallel Concurrency Verification (`20x` consecutive runs)**:
   ```sh
   docker compose -f infra/docker-compose.yml exec -T \
     -e TEST_DATABASE_URL=postgresql+asyncpg://sjb:sjb_dev_password@postgres:5432/sjb_venue_hub_a03_test \
     -e REDIS_URL=redis://redis:6379/2 \
     api sh -c 'passed=0; failed=0; for i in $(seq 1 20); do if pytest tests/integration/bookings/test_booking_concurrency.py -q --tb=short >/tmp/c2_$i.log 2>&1; then passed=$((passed+1)); echo "run $i: PASS"; else failed=$((failed+1)); echo "run $i: FAIL"; fi; done; echo "SUMMARY: $passed/20 passed, $failed failed"'
   ```
   Result: `SUMMARY: 20/20 passed, 0 failed` (runs 1 through 20 all `PASS`).

## 5. Decisions Differing from Prompts

1. **Deferred `Addon.stock` decrement until after `quote_hash` check**: In `pricing_bridge.calculate_quote_and_lock_addons`, `Addon` rows are locked `FOR UPDATE`, quoted, and validated against `expected_quote_hash` before mutating `addon.stock -= qty`, preventing partial ORM mutations on `409 PRICE_CHANGED`.
2. **Coordinator-aware stock and external service bridges**: Added `event_details["stock_committed"]` coordination with A04 payment webhooks (`payments/webhooks.py`), `reschedule_balance_due_paise` settlement compatibility with A04 payments (`payments/service.py`), fallback pricing/refund/notification paths when optional sibling modules are absent or fail to match rate cards in unit tests, and QR verification support for both `base64.sig` and `SJB-PASS:{ref}:{sig}` formats.
3. **Graceful non-blocking `asyncio_pool` / ARQ worker fallbacks**: Delayed notifications attempt ARQ enqueueing and degrade safely if an external Redis/ARQ pool is unavailable in isolated unit-test environments.
