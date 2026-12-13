# SJB Venue Hub — Shared VPS & App Build Context

This document captures the live shared development server configuration for the team, CI/CD, and any AI coding agent building the Flutter Web apps or Android APKs.

---

## 1. Live Server URLs

| Surface | URL |
| :--- | :--- |
| **Renter Web App (`apps/venue_booking_app`)** | `https://sjb.187.127.150.33.sslip.io/` |
| **Staff Console Web (`apps/staff_console`)** | `https://sjb.187.127.150.33.sslip.io/staff/` |
| **Backend API Base URL** | `https://sjb.187.127.150.33.sslip.io/api/v1` |
| **Swagger / OpenAPI Docs** | `https://sjb.187.127.150.33.sslip.io/docs` |
| **Healthcheck** | `https://sjb.187.127.150.33.sslip.io/healthz` |
| **APK Downloads Portal** | `https://sjb.187.127.150.33.sslip.io/downloads/` |

- **Host IP:** `187.127.150.33`
- **Server Directory:** `/opt/sjb-venue-hub`
- **Compose Project:** `sjb-venue-hub-vps`

---

## 2. Required `--dart-define` Flags for Flutter Apps (Web & APK)

Both Flutter apps (`apps/venue_booking_app` and `apps/staff_console`) read `packages/core/lib/src/env.dart` at **compile time**.

> **CRITICAL:** `USE_FAKE_API` defaults to `true` and `API_BASE_URL` defaults to `http://localhost:8000/api/v1` if omitted. Always pass `USE_FAKE_API=false` and the HTTPS `/api/v1` URL below.

### Build Android APKs (for real phones)

```bash
# Renter App APK
cd apps/venue_booking_app
flutter build apk --release \
  --dart-define=API_BASE_URL=https://sjb.187.127.150.33.sslip.io/api/v1 \
  --dart-define=USE_FAKE_API=false \
  --dart-define=ENV=local \
  --dart-define=AUTH_MODE=dev

# Staff Console APK
cd ../staff_console
flutter build apk --release \
  --dart-define=API_BASE_URL=https://sjb.187.127.150.33.sslip.io/api/v1 \
  --dart-define=USE_FAKE_API=false \
  --dart-define=ENV=local \
  --dart-define=AUTH_MODE=dev
```

*(Or open **`https://sjb.187.127.150.33.sslip.io/downloads/`** and click **Build Latest APKs** with the Team Build PIN to compile both ARM64 and ARM32 APKs on GitHub Actions and publish them directly to `/downloads/`.)*

### Build Flutter Web (automated on `main` merge)

```bash
# Renter Web (/)
cd apps/venue_booking_app
flutter build web --release --base-href / \
  --dart-define=API_BASE_URL=https://sjb.187.127.150.33.sslip.io/api/v1 \
  --dart-define=USE_FAKE_API=false \
  --dart-define=ENV=local \
  --dart-define=AUTH_MODE=dev

# Staff Console Web (/staff/)
cd ../staff_console
flutter build web --release --base-href /staff/ \
  --dart-define=API_BASE_URL=https://sjb.187.127.150.33.sslip.io/api/v1 \
  --dart-define=USE_FAKE_API=false \
  --dart-define=ENV=local \
  --dart-define=AUTH_MODE=dev
```

---

## 3. Demo Auth & Payments Behavior on Shared Server

- `APP_ENV=local` is active on the VPS so demo OTP (`123456` for seeded renter phones `+919900000001` / `+919900000002`) and staff 2FA bypass (`000000`) continue working while no SMS/DLT service is connected.
- To enable real Razorpay keys later without disabling demo OTP/2FA, SSH into the VPS and update `/opt/sjb-venue-hub/.env`:
  ```env
  PAYMENT_PROVIDER=razorpay
  RAZORPAY_KEY_ID=rzp_test_...
  RAZORPAY_KEY_SECRET=...
  RAZORPAY_WEBHOOK_SECRET=...
  ```

---

## 4. Editing Server `.env` & Viewing Logs (SSH)

`.env` lives only on the server at `/opt/sjb-venue-hub/.env` and is not overwritten by CI/CD deploys.

```bash
ssh root@187.127.150.33
nano /opt/sjb-venue-hub/.env
cd /opt/sjb-venue-hub
docker compose --env-file .env -f infra/docker-compose.yml -f infra/docker-compose.vps.yml up -d --force-recreate api worker
```

View live backend logs:
```bash
cd /opt/sjb-venue-hub
docker compose --env-file .env -f infra/docker-compose.yml -f infra/docker-compose.vps.yml logs -f api worker
```

---

## 5. Clean Removal from VPS (When Migrating Off Later)

```bash
cd /opt/sjb-actions-runner && sudo ./svc.sh stop && sudo ./svc.sh uninstall
sudo rm -rf /opt/sjb-actions-runner

cd /opt/sjb-venue-hub
docker compose --env-file .env -f infra/docker-compose.yml -f infra/docker-compose.vps.yml down -v --rmi local
cd /opt && sudo rm -rf /opt/sjb-venue-hub
```
