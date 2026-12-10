# SJB Venue Hub — Operations Runbook

## 1. Architecture & Services (`infra/docker-compose.yml`)

| Service | Container Name | Port(s) | Purpose |
|---|---|---|---|
| `api` | `sjb-venue-hub-api-1` | `8000` | FastAPI backend (`/api/v1/*`, `/healthz`, `/readyz`) |
| `worker` | `sjb-venue-hub-worker-1` | internal | ARQ background worker (notifications, holds expiry, exports, deposit reminders) |
| `postgres` | `sjb-venue-hub-postgres-1` | `5432` | PostgreSQL 16 + `btree_gist` exclusion constraints |
| `redis` | `sjb-venue-hub-redis-1` | `6379` | Rate limits, locks, ARQ broker, report/dashboard caches |
| `minio` | `sjb-venue-hub-minio-1` | `9000`, `9001` | S3-compatible object storage (venue media, PDFs, exports) |
| `mailpit` | `sjb-venue-hub-mailpit-1` | `1025`, `8025` | Local SMTP capture & inbox preview UI (`http://localhost:8025`) |

---

## 2. Common Operational Commands (`Makefile`)

```bash
# Start full local backend stack & wait for /healthz
make up

# Run Alembic database migrations
make migrate

# Seed realistic venues, rates, rules, staff accounts, & sample data
make seed

# Tail API & ARQ worker structured logs
make logs

# Open PostgreSQL psql prompt
make psql

# Run backend pytest suite with coverage
make test

# Run Ruff linter + Mypy type check
make lint

# Stop stack (add `-v` manually only if wiping local DB volumes)
make down
```

---

## 3. Health Checks & Monitoring

- **Liveness:** `GET http://localhost:8000/healthz` -> `{"status":"ok","env":"local"}`
- **Readiness:** `GET http://localhost:8000/readyz` -> checks `postgres`, `redis`, and `minio` (`{"status":"ready","checks":{"database":"ok","redis":"ok","storage":"ok"}}`).
- **Background Worker & Dead-Letter Queue:** `GET http://localhost:8000/api/v1/admin/jobs` (requires Super Admin `config.integrations`), or open **Setup -> System** in Staff Console to inspect queued/succeeded/failed counts, cron schedules, and retryable dead letters.
- **Email Delivery Verification (Local):** Visit `http://localhost:8025` (Mailpit) to inspect OTP codes, booking decisions, tax invoice emails, and Staff -> Notifications test sends.

---

## 4. Production Cutover Checklist (Dev -> Real Firebase / Razorpay / SMTP)

Before deploying `infra/docker-compose.prod.yml` (or switching `.env` to production):

1. **Secrets & Environment Keys:**
   - Replace `JWT_SECRET`, `DEV_TOKEN_SIGNING_SECRET`, `POSTGRES_PASSWORD`, and `MINIO_ROOT_PASSWORD` with strong generated secrets.
   - Set `ENV=production`, `AUTH_MODE=firebase`, `FIREBASE_PROJECT_ID`, and mount Firebase Admin credentials JSON.
   - Set `PAYMENT_PROVIDER=razorpay`, `RAZORPAY_KEY_ID`, `RAZORPAY_KEY_SECRET`, and `RAZORPAY_WEBHOOK_SECRET`.
   - Set `SMTP_HOST`, `SMTP_PORT`, `SMTP_USER`, `SMTP_PASSWORD`, and `SMS_PROVIDER=msg91` (or `kaleyra`) + DLT Sender ID & approved templates.
2. **Accounts Office Confirmation Before Issuing Real Invoices:**
   - Sign in as `super@sjbit.local` -> **Setup -> Tax & invoices -> GST & numbering rules**.
   - Enter the official 15-character **College GSTIN** (`29...`), confirm **SAC codes** (`997212` / `997319` / `998533`), verify Bank Account & IFSC inside the **Invoice template designer**, and publish template v2.
3. **Database Backup & Restore Procedure:**
   - **Pre-deploy backup:**
     ```bash
     docker compose -f infra/docker-compose.yml exec -T postgres \
       pg_dump -U "${POSTGRES_USER:-sjb}" -d "${POSTGRES_DB:-sjb_venue_hub}" -Fc > backup_$(date +%Y%m%d_%H%M%S).dump
     ```
   - **Verify restore dry-run** on staging before applying production Alembic upgrades (`alembic upgrade head`).
   - Run backups on a daily cron schedule and verify object storage (`minio` / S3) versioning + cross-region replication.

---

## 5. Incident Response Quick Playbook

- **Razorpay webhook missed / delayed:** Inspect Razorpay Dashboard webhook logs; verify `RAZORPAY_WEBHOOK_SECRET`; call `/api/v1/payments/verify` idempotently or trigger reconciliation from Finance console.
- **Double-booking reported:** Impossible at DB layer when exclusion constraint `btree_gist` is active (`409 SLOT_UNAVAILABLE`). Check `GET /api/v1/venues/{id}/availability` and confirm venue `booking_mode` and active blocks (`Priority` / `Exam` / `Holiday`).
- **Locked/compromised staff account:** Open **Admin -> Users -> [Staff Member]** and click **Revoke all sessions** (`POST /api/v1/admin/users/{id}/revoke-sessions`), then reset 2FA TOTP enrollment if needed.
