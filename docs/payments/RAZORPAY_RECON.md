# Razorpay Test-Mode Integration — P0 Recon & Baseline Report

**Branch:** `feat/razorpay-test-mode` (created from `main` at `d4ed8e1`)  
**Toolchain:** Flutter `3.47.7` · Dart `3.13.5` · Python `3.12` (Docker) · `razorpay` Python SDK (`>=1.4.2,<2.0.0` in `backend/pyproject.toml`)

---

## 1. Path Map (Scope Fence Resolution)

| Scope Area | Actual Repo Path(s) | Status |
|---|---|---|
| Backend config | `backend/app/core/config.py` | Exists (`Settings`, `validate_production_constraints`, `get_settings`) |
| Backend adapter | `backend/app/adapters/payment_provider.py`, `backend/app/adapters/registry.py` | Exists (`MockPaymentProvider`, `RazorpayPaymentProvider`, `build_payment_provider`) |
| Backend payments | `backend/app/modules/payments/{router,schemas,service,webhooks,reconcile}.py` | Exists (siblings `repository.py`, `refunds.py`, `deposits.py` read-only) |
| Backend deps | `backend/pyproject.toml` | Exists (`razorpay>=1.4.2,<2.0.0` already pinned on line 33) |
| Env & ignore files | `.gitignore`, `.env.example`, `.env` (root); `backend/.env*` and `.dockerignore` | Root `.gitignore` & `.env.example` exist; `backend/.env*` and `.dockerignore` do **not** exist (`infra/docker-compose.yml` uses `env_file: ../.env`) |
| Backend payment tests | `backend/tests/unit/payments/{conftest,test_payments_webhooks_and_mock,test_refunds_and_deposits}.py` | Exists |
| Renter App payments | `apps/venue_booking_app/pubspec.yaml`, `apps/venue_booking_app/lib/features/payments/**`, `apps/venue_booking_app/test/features/payments_bookings_test.dart` | Exists; shared workspace lockfile at root `pubspec.lock` |
| Staff Console payments | `apps/staff_console/lib/features/payments_read/{payments_controller,payments_overview_screen}.dart`, `apps/staff_console/lib/features/super_admin/presentation/screens/integrations_status_screen.dart` | Exists |
| Platform targets (`venue_booking_app`) | `web/` (Chrome ready), `android/` (`minSdk = 24`, `compileSdk = 36`, AGP `9.1.0`, no release R8/minify), `ios/` (`IPHONEOS_DEPLOYMENT_TARGET = 15.0`, no `Podfile` committed) | Local Android SDK not installed (`flutter doctor`); Chrome web target ready |

---

## 2. Baseline Verification Results (Pre-Change)

- **Git History Secret Audit (§9.2):**
  - `git log --all --oneline -- '.env' '**/.env' '*.env'` -> **0 hits**
  - `git grep -nIE 'rzp_(test|live)_[A-Za-z0-9]{12,}'` across all commits -> **0 hits**
- **Backend Lint & Type Check:**
  - `ruff check app tests alembic` -> **Passed (0 issues)**
  - `mypy app` -> **Passed (0 issues in 178 source files)**
- **Backend Unit Tests:**
  - `pytest tests/unit/payments -q` -> **7 passed, 0 failed**
  - `pytest tests/unit -q` -> **162 passed, 0 failed**
- **Flutter Analyze & Token Lint:**
  - `dart run melos exec -c 1 -- "flutter analyze --fatal-infos"` -> **0 issues across all 9 workspace packages**
  - `dart run packages/design_system/tool/check_tokens.dart` -> **0 violations**
- **Flutter Unit/Widget Tests:**
  - `apps/staff_console` (`flutter test --no-pub`) -> **37 passed, 0 failed**
  - `apps/venue_booking_app` (`flutter test --no-pub`) -> **43 passed, 5 pre-existing Windows golden pixel diffs** (`explore_light_compact.png`, `explore_dark_compact.png`, `explore_light_expanded.png`, `explore_dark_expanded.png`, `venue_detail_compact.png`; 1.46%–4.64% pixel diff; all functional/payment/booking widget tests passed)

---

## 3. Technical Recon Findings (P0 Audit)

### 3.1 Env & Integrations Status vs. Scope Fence
- **`.env` path:** Docker Compose (`infra/docker-compose.yml`) loads root `.env` (`env_file: ../.env`), while `Settings.model_config` (`config.py:25`) references `env_file=".env"` relative to working directory. No `backend/.env` or `backend/.env.example` exists today. We will document both root `.env.example` and `backend/.env.example` (with placeholders only) while keeping root `.env` untouched per rule S2.
- **`IntegrationsStatus` (`P2.4` / `P8.1`):** There is no `/admin/integrations` endpoint in `backend/app/`. `IntegrationsStatusScreen` reads `GET /readyz` (`backend/app/core/health.py`) via `SuperAdminApiRepository.listIntegrationsStatus()` (`apps/staff_console/lib/features/super_admin/data/super_admin_repository.dart`) and merges into static items (`payments` hardcoded to `"Mock checkout mode"`). Both `health.py` and `super_admin_repository.dart` are **outside** the §2.1 Scope Fence. Per P8 (*"Skip anything that needs files outside the fence"*), `health.py` and `super_admin_repository.dart` must not be touched without explicit owner approval (§2.4).

### 3.2 `RazorpayPaymentProvider`, `WebhookService`, and `verify_client_callback`
- **Timeouts & Error Mapping:** `RazorpayPaymentProvider` (`payment_provider.py:137-210`) calls `asyncio.to_thread(self.client.order.create, ...)` and `client.payment.refund(...)` with no timeout wrapper and no `try/except`, so gateway errors bubble as 500 `INTERNAL_ERROR`. `notes` and `receipt` (`<=40` chars) are not capped/validated inside the adapter. (Note: `pricing_bridge.py:787` outside Scope Fence passes untruncated `reason` to `create_refund` — logged as out-of-scope bug, not modified.)
- **Webhook Dedupe & Raw Bytes (`webhooks.py`):**
  - `router.py:265` reads `raw_body = await request.body()` before JSON parsing.
  - `_extract_event_id` (`webhooks.py:54-73`) uses `X-Razorpay-Event-Id` header first, falling back to `payload["event_id"]`, `{event}:{entity_id}:{created_at}`, or `sha256(raw_body)[:20]`. Dedupe stores `webhook:razorpay:{event_id}` in `idempotency_keys` (`String(255)`).
  - **Missing capture cross-checks:** `payment.captured` / `order.paid` (`webhooks.py:158-210`) does **not** verify `payment_entity["amount"] == payment.amount_paise` or `currency == payment.currency`. In `order.paid`, `f"pay_{order_id}"` can overwrite an existing `razorpay_payment_id` if `payment_entity` is empty.
  - **Status monotonicity:** `payment.failed` rejects downgrading `captured`/`partially_refunded`/`refunded`; `payment.captured` allows `failed -> captured` (same-order retry). Note: if a `confirmed` booking receives a reschedule-balance capture (`webhooks.py:214`), it falls through to `payment.captured_late_terminal` logging.
- **5-Second Webhook Budget Risk:** Inside `WebhookService.handle_razorpay_webhook` (`webhooks.py:295-330`), before `db.commit()`, it runs synchronous WeasyPrint PDF rendering (`invoice_service.issue_for_payment`), S3 upload + re-download (`get_invoice_pdf_bytes`), and two inline `notification_service.dispatch_event` calls (`PAYMENT_RECEIVED`, `INVOICE_READY` via SMTP/SendGrid/SMS/FCM). Under slow external SMTP/SMS/cold WeasyPrint, this can approach or exceed Razorpay's **5-second** webhook response limit. Per P3, we do **not** refactor `invoices/` or `workers/`, and will document this recommendation in the final report.
- **`verify_client_callback` (`service.py:297-358`):** Does not lock the payment row (`for_update=True`), allows `signature == "mock_ok"` without asserting `APP_ENV == local`, does not guard `status == failed`, and updates `razorpay_payment_id` only when `status == created`.

### 3.3 SSE Propagation (`webhooks.py` -> Staff Console)
- `webhooks.py:332-345` publishes `DomainEvent(name="booking.confirmed", ..., publish_realtime=True)` to Redis channel `sjb:staff_events` (`app/core/events.py`).
- `backend/app/modules/realtime/service.py` defines `CANONICAL_EVENTS["payment.captured"]` (`payments` scope) and subscribes all staff sessions to `sjb:staff_events`.
- In `apps/staff_console/lib/features/shell/data/http_staff_console_repository.dart:241-249`, `_mapRealtimeEventType("booking.confirmed")` matches `eventName.contains('booking')` -> `StaffRealtimeEventType.requestUpdated`, whereas `PaymentsTransactionsNotifier` (`payments_controller.dart:19-25`) only refreshes on `paymentCaptured` or `requestDecided`.
- **Fix inside fence (P6):** Publish `DomainEvent(name="payment.captured", ..., publish_realtime=True)` in `webhooks.py` alongside `booking.confirmed` (and optionally subscribe `PaymentsDepositsNotifier` / `PaymentsInvoicesNotifier` in `payments_controller.dart` to `paymentCaptured`).

### 3.4 `reconcile.py` & `reconcile_pending_payments_job`
- `reconcile_pending_payments_job` (`backend/app/workers/jobs/payments.py:17-36`) calls `reconcile_date` (`backend/app/modules/payments/reconcile.py:65-134`), which is strictly read-only (compares & logs counts; does not mutate `created`/`authorized` rows) and is not registered in `WorkerSettings.cron_jobs`.
- `fetch_provider_payment` (`reconcile.py:32-53`) only calls `client.payment.fetch` when `payment.razorpay_payment_id` is present; for `created` payments without `razorpay_payment_id`, it falls back to echoing `payment.status`.

### 3.5 Flutter Client (`venue_booking_app` & `staff_console`)
- **`Idempotency-Key` bug (`payments_service.dart:84-90`):** Sends `idempotency_key` in the JSON body; backend reads `Idempotency-Key` HTTP header. `SjbApiClient.paymentsOrdersCreate` (`packages/api_client/lib/src/generated/sjb_api_client.g.dart:1978-1987`) already accepts `idempotencyKey` and sends it as the `Idempotency-Key` header with `CreateOrderRequest(bookingId: ...)` — usable without modifying `packages/api_client/**` or adding `dio` to `venue_booking_app/pubspec.yaml`.
- **Stubbed Checkout (`payment_flow_page.dart:76-116`):** Non-mock provider shows a placeholder `AppDialog` sending `pay_rzp_${order.orderId}` / `sig_${order.orderId}`.
- **Web JS Interop & Mobile Plugin:** Dart `3.13.5` includes `dart:js_interop` / `dart:js_interop_unsafe` natively (no `package:web` dependency needed in `pubspec.yaml`). `razorpay_flutter` `1.4.7` is available on pub.dev; `venue_booking_app/android/app/build.gradle.kts` already sets `minSdk = 24`, `compileSdk = 36`, `targetSdk = 36`, and no release minification/ProGuard.
- **Staff Console `pending` Refund Visibility:** Backend maps pending refunds (`RefundStatus.PENDING`), while `PaymentsOverviewScreen` (`payments_overview_screen.dart`) should render a distinct `"Processing at gateway"` chip for pending refunds (P8.2).
