# Razorpay Test-Mode Setup Guide

This guide walks you through switching SJB Venue Hub from `mock` checkout to **Razorpay Test Mode** locally or on staging—without changing any code.

> **Security rules:**
> - Never commit `.env` or paste real keys into git, screenshots, or chat logs.
> - Keep `RAZORPAY_KEY_SECRET` and `RAZORPAY_WEBHOOK_SECRET` on the backend only.
> - Never ship a secret via `--dart-define` or hardcode it in Flutter (`apps/venue_booking_app`, `apps/staff_console`).

---

## 1. Create / Fetch Razorpay Test Mode Credentials

1. Sign in to the [Razorpay Dashboard](https://dashboard.razorpay.com/) and toggle **Test Mode** ON (top header switch).
2. Go to **Account & Settings → API Keys**:
   - Generate a Test Key Pair (`Key Id` starting with `rzp_test_` and `Key Secret`).
3. Go to **Account & Settings → Webhooks → + Add New Webhook**:
   - **Webhook URL:** `<YOUR_PUBLIC_BACKEND_URL>/api/v1/webhooks/razorpay` (see §2 for local tunneling).
   - **Secret:** Generate a strong random string (>= 16 characters) that **differs from** `RAZORPAY_KEY_SECRET` (e.g. `openssl rand -hex 24`).
   - **Active Events to subscribe:**
     - `payment.authorized`
     - `payment.captured`
     - `order.paid`
     - `payment.failed`
     - `refund.processed`
     - `refund.failed`

---

## 2. Expose Local Backend for Webhooks (Ngrok / Cloudflared)

Razorpay servers must reach `POST /api/v1/webhooks/razorpay`:

- Using **ngrok**:
  ```bash
  ngrok http 8000
  ```
- Or using **cloudflared**:
  ```bash
  cloudflared tunnel --url http://localhost:8000
  ```

Copy the HTTPS forwarding URL (for example `https://<tunnel-host>`) and set `<YOUR_WEBHOOK_URL>` to `https://<tunnel-host>/api/v1/webhooks/razorpay` in the Razorpay Dashboard.

---

## 3. Configure Root `.env`

In the repository root `.env` (loaded automatically by `infra/docker-compose.yml` via `env_file: ../.env`), update these keys (see `.env.example` lines 35–42):

```dotenv
PAYMENT_PROVIDER=razorpay
RAZORPAY_KEY_ID=rzp_test_REPLACE_ME
RAZORPAY_KEY_SECRET=REPLACE_ME
RAZORPAY_WEBHOOK_SECRET=REPLACE_ME
# Optional for local/staging demos if the webhook tunnel goes down (must stay false in production):
RAZORPAY_DEMO_VERIFY_FALLBACK=false
```

Rules enforced by `backend/app/core/config.py` (`validate_razorpay_config`):
- `PAYMENT_PROVIDER=razorpay` rejects blank or placeholder keys (`REPLACE_ME`, `*_local_mock`).
- `RAZORPAY_KEY_ID` must match `^rzp_(test|live)_[A-Za-z0-9]+$`.
- `RAZORPAY_WEBHOOK_SECRET` must be at least 16 characters and must differ from `RAZORPAY_KEY_SECRET`.
- Live keys (`APP_ENV=local` or `APP_ENV=staging`) are rejected fail-closed at startup.
- `RAZORPAY_DEMO_VERIFY_FALLBACK=true` is rejected fail-closed when `APP_ENV=production` or with live keys.

Restart the Docker backend after editing `.env`:

```bash
docker compose --env-file .env -f infra/docker-compose.yml up -d --force-recreate api worker
```

---

## 4. Run Preflight Check

Verify your backend settings and live Razorpay Test API connectivity (makes one read-only `order.all(count=1)` call, zero payments created):

```bash
docker compose --env-file .env -f infra/docker-compose.yml exec -T api python scripts/payments/preflight.py --check-api
```

Expected output (masked `key_id`, never logs secrets):

```text
payments: provider=razorpay mode=TEST key=rzp_test_****<last4> webhook_secret=SET env=local
OK: Razorpay API credentials verified for mode=TEST.
```

---

## 5. Run the Flutter Apps Against the Real Backend

Run **Renter App** (`apps/venue_booking_app`) in Chrome:

```bash
cd apps/venue_booking_app
flutter run -d chrome --dart-define=USE_FAKE_API=false --dart-define=API_BASE_URL=http://localhost:8000
```

Run **Staff Console** (`apps/staff_console`) in Chrome:

```bash
cd apps/staff_console
flutter run -d chrome --dart-define=USE_FAKE_API=false --dart-define=API_BASE_URL=http://localhost:8000
```

Notes:
- On **Web**, `apps/venue_booking_app/lib/features/payments/data/gateway/razorpay_checkout_gateway_web.dart` dynamically loads `https://checkout.razorpay.com/v1/checkout.js` with a 15s load timeout.
- On **Android / iOS**, `razorpay_checkout_gateway_mobile.dart` drives the `razorpay_flutter` (`1.4.7`) native SDK (`minSdk = 24`, no extra key config required on client).
- When `USE_FAKE_API=false`, the renter app automatically shows a **"Razorpay Test Mode · No real money charged"** banner whenever the server order returns a `rzp_test_*` key, or renders `MockCheckoutSheet` untouched if the backend is in `PAYMENT_PROVIDER=mock`.

---

## 6. Switching Back to Mock Mode

Set in `.env` and recreate `api` and `worker`:

```dotenv
PAYMENT_PROVIDER=mock
RAZORPAY_DEMO_VERIFY_FALLBACK=false
```
