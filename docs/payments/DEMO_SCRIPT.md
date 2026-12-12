# Razorpay Test-Mode End-to-End Demo Script

Use this runbook to demonstrate the full booking → Razorpay Test Mode checkout → webhook confirmation → Staff Console live refresh → refund flow end-to-end.

---

## Preconditions

1. Backend stack running (`postgres`, `redis`, `minio`, `api`, `worker`) with `.env` set to `PAYMENT_PROVIDER=razorpay` and valid Razorpay Test keys (`rzp_test_*`).
2. Webhook tunnel active (`ngrok http 8000` or `cloudflared tunnel --url http://localhost:8000`) pointing to `https://<tunnel-host>/api/v1/webhooks/razorpay` in Razorpay Dashboard (or `RAZORPAY_DEMO_VERIFY_FALLBACK=true` enabled in non-prod `.env` if demonstrating offline resilience).
3. Preflight passed:
   ```bash
   docker compose --env-file .env -f infra/docker-compose.yml exec -T api python scripts/payments/preflight.py --check-api
   ```
4. Both Flutter web apps running with `--dart-define=USE_FAKE_API=false --dart-define=API_BASE_URL=http://localhost:8000`:
   - Window 1: **Staff Console** (`apps/staff_console`), logged in as Finance/Admin staff on **Payments Overview**.
   - Window 2: **Renter App** (`apps/venue_booking_app`), logged in as an approved renter with a booking in `payment_pending` state.

---

## Walkthrough Steps

### Step 1 — Create Authoritative Payment Order (`POST /api/v1/payments/orders`)
1. In the **Renter App**, open the approved `payment_pending` booking and click **Pay now**.
2. Point out the **"Razorpay Test Mode · No real money charged"** banner (`payment_flow_page.dart`).
3. Confirm the network call sends `Idempotency-Key: <uuid>` in headers (and NOT in the JSON body). Server computes the exact INR total from `booking.price_snapshot`, calls Razorpay `order.create` with `payment_capture=1` and non-PII `notes` (`booking_id`, `booking_ref`, `env`), and returns `key_id`, `order_id`, and `amount_paise`.

### Step 2 — Checkout Cancel / Dismiss Resilience
1. When Razorpay Checkout opens, close/dismiss the modal (`X`).
2. Observe the renter screen transitions cleanly to the **Checkout dismissed** state without creating a duplicate order or falsely marking the booking failed.
3. Click **Try payment again** and observe the **same** `Idempotency-Key` / `razorpay_order_id` is reused cleanly.

### Step 3 — Razorpay Test Payment Capture + Webhook Source of Truth
1. Complete payment using Razorpay Test UPI (`success@razorpay`) or Test Card.
2. Client receives `(razorpay_order_id, razorpay_payment_id, razorpay_signature)` and sends `POST /api/v1/payments/verify`.
   - Backend verifies the HMAC-SHA256 signature and keeps webhook as authoritative source of truth (or pull-verifies when `RAZORPAY_DEMO_VERIFY_FALLBACK=true` in non-prod).
3. Renter polls `/bookings/{id}` + `/payments/{payment_id}` with bounded backoff (~45s budget) until `payment.captured` / `order.paid` webhook confirms the booking:
   - Status flips to **Booking confirmed**, invoice number renders, and download receipt works.

### Step 4 — Live Staff Console Refresh (SSE)
1. Switch to **Window 1 (Staff Console → Payments Overview)** without reloading the browser.
2. Show that `payment.captured` SSE (`webhooks.py` → Redis pub/sub → `payments_controller.dart`) automatically refreshed **Transactions**, **Deposits Due**, **Invoices**, and **Daily Reconciliation**.
3. Open the new row to verify the gateway order ID (`order_...`), INR amount, and GST breakdown match the renter invoice.

### Step 5 — Refund Initiation & Pending Gateway State
1. Click **Refund** on the captured transaction, enter a valid amount and reason, and click **Confirm refund**.
2. Observe:
   - Toast confirms **"Refund of ₹... submitted — processing at gateway."**
   - Transaction status pill switches to **`Processing at gateway`** (`StatusTone.warning`) until Razorpay fires the `refund.processed` webhook, at which point it transitions to `Refunded` / `Partial refund`.
