# Razorpay Test-Mode Verification Report

**Branch:** `feat/razorpay-test-mode` (branched from `main` at `d4ed8e1`)  
**Scope:** End-to-end Razorpay Test Mode preparation (P0–P10) inside §2.1 Scope Fence.

---

## 1. Automated Verification Summary

| Suite / Check | Command | Observed Result |
|---|---|---|
| Preflight (mock baseline) | `docker compose --env-file .env -f infra/docker-compose.yml exec -T api python scripts/payments/preflight.py` | Exit `0` — `payments: provider=mock mode=MOCK key=MOCK webhook_secret=MOCK env=local` |
| Backend Lint (`ruff`) | `docker compose --env-file .env -f infra/docker-compose.yml exec -T api ruff check app tests alembic` | Exit `0` — `All checks passed!` |
| Backend Types (`mypy`) | `docker compose --env-file .env -f infra/docker-compose.yml exec -T api mypy app` | Exit `0` — `Success: no issues found in 178 source files` |
| Backend Payment Tests | `docker compose --env-file .env -f infra/docker-compose.yml exec -T api pytest tests/unit/payments -v` | Exit `0` — `33 passed, 1 skipped` (only `test_live_razorpay_test_mode_order_creation_contract` skipped when `RAZORPAY_INTEGRATION_TESTS` != `1`) |
| Backend Full Unit Suite | `docker compose --env-file .env -f infra/docker-compose.yml exec -T api pytest tests/unit -q` | Exit `0` — `188 passed, 1 skipped` (gated live contract test) |
| Workspace Static Analysis | `dart run melos exec -c 1 -- "flutter analyze --fatal-infos"` | Exit `0` — `SUCCESS` across all `9` packages |
| Design System Token Lint | `dart run packages/design_system/tool/check_tokens.dart` | Exit `0` — `Token check passed: 0 violations outside design_system.` |
| Renter Payment Widget & Loopback Tests | `flutter test --no-pub test/features/payments_gateway_test.dart test/features/payments_idempotency_test.dart test/features/payments_bookings_test.dart` (`apps/venue_booking_app`) | Exit `0` — `13 passed, 0 failed` |
| Renter App Full Test Suite | `flutter test --no-pub` (`apps/venue_booking_app`) | `51 passed, 5 failed` — exact 5 pre-existing Windows golden PNG pixel diffs (`explore_test.dart` 4 files, `venue_detail_test.dart` 1 file; 1.46%–4.64% pixel diff unchanged from P0 baseline); all functional, booking, and payment tests passed |
| Staff Console Full Suite | `flutter test --no-pub` (`apps/staff_console`) | Exit `0` — `37 passed, 0 failed` |
| Renter Web Release Build + Leak Scan | `flutter build web --release --dart-define=USE_FAKE_API=false` + string scan on `build/web` | Exit `0` — `Built build\web`, `BUNDLE_LEAK_CHECK=CLEAN` |
| Staff Web Release Build + Leak Scan | `flutter build web --release --dart-define=USE_FAKE_API=false` + string scan on `build/web` | Exit `0` — `Built build\web`, `STAFF_BUNDLE_LEAK_CHECK=CLEAN` |

---

## 2. Scenario Verification Matrix

| Scenario | How Verified | Status |
|---|---|---|
| Placeholder / missing / malformed Razorpay creds rejected fail-closed | Unit tests in `test_payment_config_guard.py` (11 parametrized cases) | **Passed (Unit)** |
| Live-prefix keys forbidden in `local` & `staging`; `test` allowed in all envs; fallback forbidden in `production` / `live` | Unit tests in `test_payment_config_guard.py` | **Passed (Unit)** |
| Key masking (`rzp_test_****<last4>`) and non-secret startup/preflight logging | `test_payment_config_guard.py` + `preflight.py` execution | **Passed (Unit + CLI)** |
| `RazorpayPaymentProvider` receipt truncation (`<=40`), PII note scrubbing (`<=15`, `<=256`), `payment_capture=1`, SDK 10s timeout -> safe 504 | `test_razorpay_provider.py` (with fake SDK client) | **Passed (Unit)** |
| Constant-time checkout & webhook HMAC-SHA256 verification; pending refund status fidelity; `pay_*` & `order_*` fetch | `test_razorpay_provider.py` | **Passed (Unit)** |
| `Idempotency-Key` sent in HTTP header (not body), reused across retry & reload recovery; `MockCheckoutSheet` regression | `payments_idempotency_test.dart` & `payments_bookings_test.dart` | **Passed (Loopback Widget)** |
| Renter `RazorpayCheckoutGateway` state machine (success -> verify -> polling confirm, dismissed -> retry without duplicate order, error/timeout -> `pendingConfirmation`, Test Mode banner) | `payments_gateway_test.dart` | **Passed (Loopback Widget)** |
| Webhook amount & currency mismatch rejected with HTTP `200` `status="mismatch"` and `payment.amount_mismatch` audit log | `test_webhook_hardening.py` | **Passed (DB + FastAPI ASGI)** |
| `order.paid` preserves existing `razorpay_payment_id`, deduplicates oversized `X-Razorpay-Event-Id` (`<=255`), and emits `payment.captured` SSE (`venue_id` included) | `test_webhook_hardening.py` | **Passed (DB + Redis + EventBus)** |
| Balance capture on already-`CONFIRMED` booking without `payment.captured_late_terminal` noise | `test_webhook_hardening.py` | **Passed (DB + FastAPI ASGI)** |
| Gated `RAZORPAY_DEMO_VERIFY_FALLBACK` (`false` -> `"processing"`, `true` in local/staging -> pull-verifies & drives idempotent webhook handler, mismatch rejected) | `test_verify_fallback.py` | **Passed (Unit + DB + Redis)** |
| Staff Console realtime refresh on `payment.captured` across ledger tabs & `"Processing at gateway"` pending refund chip | `staff_console` `flutter analyze --fatal-infos` + `37 passed` widget/router tests | **Passed (Widget)** |
| Live Razorpay Test Mode API (`order.all`, `order.create`, hosted `checkout.js` / `razorpay_flutter` UI, real ngrok/cloudflared webhook delivery) | Requires owner's `rzp_test_*` keys + active webhook tunnel (`--check-api` & `RAZORPAY_INTEGRATION_TESTS=1`) | **Pending Owner Keys & Tunnel** |

---

## 3. Out-of-Scope Backlog Recommendations (Not Modified Per §2.1 Scope Fence)

1. **`IntegrationsStatusScreen` (`GET /readyz` / `SuperAdminApiRepository`):** `backend/app/core/health.py` and `apps/staff_console/lib/features/super_admin/data/super_admin_repository.dart` are outside §2.1 Scope Fence, so `payments` status on the System Integrations screen remains static until those files are approved for update.
2. **Webhook 5-Second SLA Budget:** `backend/app/modules/payments/webhooks.py` runs WeasyPrint PDF generation, storage upload/download, and notification dispatches inline before returning HTTP `200`; offloading post-commit invoice/notification work to a background job in `workers/` is recommended for high concurrency.
3. **Cancellation Refund Reason Truncation & Structured Staff Refund Rows:** `backend/app/modules/bookings/pricing_bridge.py:787` does not truncate refund reasons before passing to `create_refund` (safely guarded inside `RazorpayPaymentProvider._sanitize_notes`), and `StaffPaymentRecord` (`staff_console_models.dart`) does not yet carry per-refund objects from `/staff/payments`.
