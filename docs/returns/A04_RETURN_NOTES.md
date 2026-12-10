# A04 Return Notes — Payments, Refunds, Deposits, Tax Invoices & Notifications

## 1. Status Summary
- **Complete:**
  - **Payments & Webhooks (`backend/app/modules/payments/`)**:
    - `POST /api/v1/payments/orders` (Redis `Idempotency-Key`, server price-snapshot enforcement including `reschedule_balance_due_paise`, approval conditions and deadline/hold expiry guards).
    - `POST /api/v1/payments/verify` (Razorpay HMAC signature verification returning `processing` / `captured` without prematurely marking paid; mock short-circuit supported).
    - `POST /api/v1/webhooks/razorpay` (HMAC-SHA256 verification on raw request bytes, PostgreSQL `idempotency_keys` durable claim + out-of-order event protection for `payment.captured`, `order.paid`, `payment.failed`, `payment.authorized`, `refund.processed`, `refund.failed`).
    - On capture: marks `Payment` `captured`, transitions `Booking` (`approved` / `payment_pending`) -> `confirmed`, mints HMAC `pass_token` (`SJB-PASS:...`) into `booking.event_details["pass_token"]`, commits `Addon.stock` once via `event_details["stock_committed"]`, creates `Deposit` (`held`), issues frozen GST invoice PDF, sends `payment_received` and `invoice_ready` (with PDF attached) notifications, and publishes realtime `DomainEvent`.
    - Local mock checkout (`GET /api/v1/dev/mock-checkout/{order_id}`, `POST /api/v1/dev/mock-checkout/{order_id}/complete`, `backend/app/templates/payments/mock_checkout.html.j2`) enabled strictly when `APP_ENV=local` and `PAYMENT_PROVIDER=mock`; signs and delivers authentic webhooks through `WebhookService.handle_razorpay_webhook`.
    - `GET /api/v1/me/payments`, `GET /api/v1/payments/{id}`, `GET /api/v1/staff/payments`, `GET /api/v1/staff/payments/reconciliation?date=`.
    - Refunds & deposits: `RefundService.issue` (remainder guard, credit-note generation, audit + timeline + notification), `issue_refund` bridge for `bookings`, `compute_cancellation_refund` tier engine, `POST /api/v1/staff/payments/{id}/refund`, `GET /api/v1/staff/deposits/due`, `POST /api/v1/staff/deposits/{id}/release` (full or itemised deductions), `POST /api/v1/staff/deposits/{id}/forfeit`.
  - **Invoices, GST Tax Engine & Template Designer (`backend/app/modules/invoices/`, `backend/app/templates/invoices/`)**:
    - Pure GST engine (`tax.py`): 15-char Indian GSTIN checksum validator, intra-state CGST+SGST vs inter-state IGST, exclusive/inclusive price-entry modes, HSN/SAC summary, `nearest_rupee_on_total` rounding, Indian-English amount in words (`Rupees ... Only`).
    - Template schema (`template_schema.py`): strict Pydantic v2 validation (`TEMPLATE_INVALID` 422), 15 toggleable/reorderable sections, XSS/script rejection, legacy A01 `blocks` template normalizer, SJBIT worked-example sample data.
    - Gap-free FY numbering (`numbering.py`): PostgreSQL `FOR UPDATE` row-locked counters for `tax_invoice` (`SJB/{FY}/{SEQ:5}`) and `credit_note` (`SJB/CN/{FY}/{SEQ:5}`), verified under 100-parallel concurrent sessions.
    - WeasyPrint PDF + Pillow Page-1 PNG preview renderer (`renderer.py`), offline QR verification code generation, SSRF-safe `data:` URI fetcher, frozen snapshot storage in `private-docs`.
    - Endpoints: `GET /api/v1/bookings/{id}/invoice`, `GET /api/v1/staff/invoices`, `GET /api/v1/staff/invoices/{id}`, `GET /api/v1/staff/invoices/{id}/pdf`, `POST /api/v1/staff/invoices/{id}/reissue`, public `GET /api/v1/invoices/verify/{token}`, and `/api/v1/admin/invoice-templates*` (`GET`, `/sample-data`, `POST /preview` in JSON/PDF/PNG, `POST` draft, `POST /{key}/versions/{version}/publish`, `POST /{key}/restore/{version}`).
    - Generated default sample PDF at `docs/demo/sample_invoice.pdf` (1 A4 page).
  - **Notifications, Email Assets & DLT Registry (`backend/app/modules/notifications/`, `backend/app/templates/email/`, `docs/DLT_TEMPLATES.md`)**:
    - Copied `header_navy.webp`, `header_navy@card.webp`, `footer_ivory.webp`, `footer_ivory@card.webp` into `backend/app/templates/email/assets/` without modifying or regenerating them.
    - Branded navy/brass/ivory `base.html.j2` HTML email layout embedding the header and footer artwork.
    - Seeded defaults for all 19 canonical `NotificationEvent` values x 4 channels (76 templates) + variable catalogue + placeholder DLT IDs documented in `docs/DLT_TEMPLATES.md`.
    - `SandboxedEnvironment` Jinja2 validation/rendering (`TEMPLATE_INVALID` on syntax/XSS errors), IST quiet hours (`22:00`–`07:00` default) & user preferences (`GET/PUT /api/v1/me/notification-preferences`), FCM device registration (`POST /api/v1/me/devices`, `DELETE /api/v1/me/devices/{token}`), renter & staff in-app notification endpoints, admin template editor/preview/test-send/logs endpoints, and `enqueue_notification` bridge for `bookings`.
  - **Background Jobs (`backend/app/workers/jobs/`)**:
    - Added `payments.py` (`reconcile_pending_payments_job`, `process_webhook_retry_job`), `invoices.py` (`generate_invoice_pdf_job`), and updated `notifications.py` (added branded HTML email rendering to `execute_notification_dispatch` and added `dispatch_event_notifications_job` while preserving all existing functions).
- **Partial / Blocked:**
  - None within A04's owned directories. Router mounting (`backend/app/main.py`) and worker registration (`backend/app/workers/worker.py`) belong to A01/integrator scope and are logged below; A04 API tests mount all A04 routers cleanly on `create_app()` in local test fixtures.

## 2. Contract Changes
- None. All enums, permissions (`payments.view`, `payments.refund`, `deposits.release`, `invoices.view`, `invoices.reissue`, `config.tax_invoice`, `notifications.edit`), settings keys, and error codes strictly match `docs/contracts/`.

## 3. Requests for Other Agents
- **Core / Integrator (`backend/app/main.py`, `backend/app/workers/worker.py`, `backend/app/core/seed.py`)**:
  1. Include A04 routers under `/api/v1` in `backend/app/main.py`:
     - `app.modules.payments.router`: `router`, `me_router`, `staff_payments_router`, `staff_deposits_router`, `webhooks_router`, `dev_router`
     - `app.modules.invoices.router`: `booking_router`, `staff_router`, `public_router`, `admin_router`
     - `app.modules.notifications.router`: `me_router`, `staff_router`, `admin_router`, `public_assets_router`
  2. Register A04 job functions in `WorkerSettings.functions` (`backend/app/workers/worker.py`): `reconcile_pending_payments_job`, `process_webhook_retry_job`, `generate_invoice_pdf_job`, `dispatch_notification_job`, `sweep_pending_notifications_job`, `dispatch_event_notifications_job`.
  3. Optionally update `seed_invoice_defaults` in `backend/app/core/seed.py` to seed `DEFAULT_INVOICE_TEMPLATE_DICT` and call `ensure_default_templates_orm`.
- **A05 (`backend/app/workers/jobs/metrics.py`)**:
  - Lines 23–57 use `await redis.incr(...)` / `await redis.hset(...)` which mypy flags with `Awaitable[int] | int` when running without `--follow-imports=silent`.

## 4. Decisions Differing from Prompts (with Reasons)
1. **FCM Device Tokens & Notification Preferences stored in `profiles.extra` JSONB**: The canonical 46-table schema (`0001_v1_initial_schema.py`) does not include a separate `user_devices` table, and `alembic/` / `core/models/` are outside A04 ownership. Storing `devices` and `notification_preferences` in `Profile.extra` supports `POST /me/devices`, `DELETE /me/devices/{token}`, and `GET/PUT /me/notification-preferences` cleanly without schema changes.
2. **Webhook Idempotency Claim in `idempotency_keys` Table**: Used PostgreSQL `idempotency_keys` inside a savepoint (`begin_nested`) for `webhook:razorpay:{event_id}` so duplicate webhook suppression is transactionally atomic with payment/booking mutations.
3. **Page-1 PNG Preview via WeasyPrint Layout Box Tree + Pillow**: `poppler`/`pdftoppm` and `pypdfium2` are not installed in `backend/Dockerfile` (A01-owned). Rasterizing `doc.pages[0]._page_box` onto a Pillow canvas generates authentic Page-1 PNG previews with zero external system dependencies.
4. **Reconciliation `fetch_provider_payment` Helper in `modules/payments/reconcile.py`**: `PaymentProviderAdapter` in `app/adapters/payment_provider.py` (A01-owned) omitted `fetch_payment`, so `reconcile.py` encapsulates provider fetch for `RazorpayPaymentProvider` and `MockPaymentProvider` without modifying `app/adapters/`.
5. **Email Header/Footer Data URIs + Public Asset Route**: `email/base.html.j2` embeds `header_navy.webp` and `footer_ivory.webp` as inline base64 `data:image/webp` URIs (so Mailpit and offline tests render images reliably without network dependencies) while also exposing `GET /api/v1/notifications/assets/{filename}`.

## 5. Verification Commands & Observed Results
All checks executed inside `sjb-venue-hub` Docker container `api` against isolated test database `sjb_venue_hub_a04_test` and Redis DB `/4`:
```bash
docker compose -f infra/docker-compose.yml exec -T api sh -c \
  "ruff check app/modules/payments app/modules/invoices app/modules/notifications app/workers/jobs/payments.py app/workers/jobs/invoices.py app/workers/jobs/notifications.py tests/unit/invoices tests/unit/payments tests/unit/notifications"
# -> All checks passed!

docker compose -f infra/docker-compose.yml exec -T api sh -c \
  "mypy --follow-imports=silent app/modules/payments app/modules/invoices app/modules/notifications app/workers/jobs/payments.py app/workers/jobs/invoices.py app/workers/jobs/notifications.py"
# -> Success: no issues found in 27 source files

docker compose -f infra/docker-compose.yml exec -T \
  -e TEST_DATABASE_URL="postgresql+asyncpg://sjb:sjb_dev_password@postgres:5432/sjb_venue_hub_a04_test" \
  -e REDIS_URL="redis://redis:6379/4" \
  api pytest -v --cov=app/modules/payments --cov=app/modules/invoices --cov=app/modules/notifications --cov-report=term-missing \
  tests/unit/invoices tests/unit/payments tests/unit/notifications
# -> 21 passed in 14.42s (21/21), 87% coverage across payments/invoices/notifications
```
Live Mailpit SMTP delivery of a branded HTML email with `docs/demo/sample_invoice.pdf` attached was also verified (`Mailpit messages: 2, latest subject: Tax invoice SJB/2026-27/00001 ready for VH-2026-0042`).
