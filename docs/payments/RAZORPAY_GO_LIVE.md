# Going Live with Razorpay (Test Mode → Live Mode)

Switching SJB Venue Hub from Razorpay Test Mode to **Live Mode** requires **zero code changes**—only environment configuration and Razorpay Dashboard activation.

---

## 1. Pre-Launch Checklist

- [ ] **Razorpay KYC & Activation:** Complete business KYC and enable Live Mode in the Razorpay Dashboard.
- [ ] **TLS / Public Webhook Endpoint:** Ensure your production API is reachable over HTTPS at `https://<your-api-domain>/api/v1/webhooks/razorpay`.
- [ ] **Production Backend Environment (`APP_ENV=production`):**
  - `DEBUG=false`
  - `SECRET_KEY` is a strong 32+ character secret (not the local dev default)
  - `AUTH_MODE=firebase`
  - `SMS_PROVIDER`, `EMAIL_PROVIDER`, `STORAGE_PROVIDER`, and `PUSH_PROVIDER` configured for production providers (not `console`, `mailpit`, `minio`, `log`)
- [ ] **Separate Live Credentials:**
  - Generate Live API Key Pair in Razorpay Dashboard (Switch to **Live Mode → Account & Settings → API Keys**).
  - Configure the Live Webhook in **Live Mode → Account & Settings → Webhooks** using a brand-new >= 16 char `RAZORPAY_WEBHOOK_SECRET` (never reuse test secrets or `RAZORPAY_KEY_SECRET`).
  - Subscribe to all 6 webhook events:
    1. `payment.authorized`
    2. `payment.captured`
    3. `order.paid`
    4. `payment.failed`
    5. `refund.processed`
    6. `refund.failed`

---

## 2. Exact Environment Variable Diff

Update the production environment / secrets manager (never commit real secrets to git):

```diff
- APP_ENV=staging
+ APP_ENV=production
  PAYMENT_PROVIDER=razorpay
- RAZORPAY_KEY_ID=rzp_test_<your_test_key>
- RAZORPAY_KEY_SECRET=<your_test_secret>
- RAZORPAY_WEBHOOK_SECRET=<your_test_webhook_secret>
+ RAZORPAY_KEY_ID=<your_live_key_id>          # Must start with live Razorpay prefix
+ RAZORPAY_KEY_SECRET=<your_live_key_secret>
+ RAZORPAY_WEBHOOK_SECRET=<your_live_webhook_secret>
- RAZORPAY_DEMO_VERIFY_FALLBACK=true
+ RAZORPAY_DEMO_VERIFY_FALLBACK=false          # Hard-blocked in production / live mode
```

Verify fail-closed startup guards before routing live traffic:

```bash
python backend/scripts/payments/preflight.py --check-api
```

Expected output:

```text
payments: provider=razorpay mode=LIVE key=<masked_live_key> webhook_secret=SET env=production
OK: Razorpay API credentials verified for mode=LIVE.
```

---

## 3. Operational Hardening Notes for Live Traffic

1. **Public Test-Mode Demo vs Live Deployment:**
   - Startup allows `APP_ENV=production` with `rzp_test_*` keys (emitting a `STARTUP WARNING`) if you host a public demo environment, provided `RAZORPAY_DEMO_VERIFY_FALLBACK=false`.
2. **Client App Behavior:**
   - The **"Razorpay Test Mode · No real money charged"** banner in `apps/venue_booking_app/lib/features/payments/presentation/payment_flow_page.dart` checks `keyId.startsWith('rzp_test_')` and automatically disappears in Live Mode without rebuilding the client apps.
3. **5-Second Webhook Budget (Known Architecture Caveat):**
   - Currently `WebhookService.handle_razorpay_webhook` (`backend/app/modules/payments/webhooks.py`) generates the invoice PDF (WeasyPrint), uploads/downloads via storage adapter, and dispatches notification events before returning HTTP `200`. Under heavy live load or slow email/SMS gateways, consider moving invoice PDF rendering + notification fan-out to an async background worker job (`workers/`) so `/webhooks/razorpay` always responds within Razorpay's 5-second SLA.
4. **Out-of-Scope Backlog Items Identified During Recon:**
   - `IntegrationsStatus` (`/readyz` in `backend/app/core/health.py` & `apps/staff_console/lib/features/super_admin/data/super_admin_repository.dart`) still reports hardcoded static strings rather than live payment mode from backend config.
   - Automatic cancellation refund bridge (`backend/app/modules/bookings/pricing_bridge.py:787`) does not truncate long refund reasons to `<= 256` chars at the caller before `create_refund`; the hardened adapter now safely truncates inside `_sanitize_notes`.
   - `StaffPaymentRecord` (`apps/staff_console/lib/features/shell/domain/staff_console_models.dart`) does not yet model per-refund records from `/staff/payments`; P8 tracks in-session gateway-pending refunds and surfaces `"Processing at gateway"` until SSE/refresh transitions the payment status.
