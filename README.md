# SJB Venue Hub

Campus venue discovery, instant & approval-based booking, GST tax invoicing, and executive operations platform for **SJB Institute of Technology (SJBIT), Kengeri, Bengaluru**.

---

## Repository Layout

```text
sjb-venue-hub/
├── apps/
│   ├── venue_booking_app/   # App A — Public Discovery, Event Customiser, Renter Booking & Payments (Flutter)
│   └── staff_console/       # App B — Staff Queue, Principal Executive Reports, Admin & Super Admin Panels (Flutter)
├── backend/                 # FastAPI + PostgreSQL 16 (btree_gist) + Redis + ARQ Worker + WeasyPrint PDF + MinIO
├── packages/                # Shared Flutter workspace packages (core, design_system, auth, api_client, dynamic_forms, media_kit)
├── infra/                   # Docker Compose local/prod stacks & GitHub Actions CI/CD workflows (infra/ci/)
└── docs/                    # Architecture contracts, Admin Guide, Ops Runbook, Demo Guide, QA Reports & Screen Captures
```

---

## Quick Start (Local Stack)

```bash
# 1. Start PostgreSQL, Redis, MinIO, Mailpit, FastAPI API & ARQ Worker
make up

# 2. Apply migrations and seed realistic venues, pricing, policies & staff accounts
make migrate
make seed

# 3. Verify readiness
curl -s http://localhost:8000/readyz
```

Local service endpoints:
- **FastAPI & Swagger Docs:** `http://localhost:8000/docs`
- **Mailpit Email Inbox (OTPs, decisions, invoice emails):** `http://localhost:8025`
- **MinIO Storage Console:** `http://localhost:9001`

### Seeded Staff Accounts (`AUTH_MODE=dev`, 2FA Code: `000000`)

| Role | Email | Password |
|---|---|---|
| Super Admin | `super@sjbit.local` | `SjbSuper@2026!` |
| College Administration | `admin@sjbit.local` | `SjbAdmin@2026!` |
| Principal | `principal@sjbit.local` | `SjbPrincipal@2026!` |
| Finance Office | `finance@sjbit.local` | `SjbFinance@2026!` |
| Renter (External Org) | `renter.org@example.com` | `SjbRenter@2026!` |

---

## Documentation Index

- **[Admin & Super Admin User Guide](file:///Users/falcon/Downloads/sjb-venue/sjb-venue-hub/docs/ADMIN_GUIDE.md):** Venue Instant Booking toggle, approval policy wizard, GST Invoice Template Designer, escalation rules, priority reservations, and reports.
- **[End-to-End 5-Act Demo Guide](file:///Users/falcon/Downloads/sjb-venue/sjb-venue-hub/docs/demo/DEMO_GUIDE.md):** Walkthrough of discovery, worked GST pricing, two-step Principal approval, QR pass, and Super Admin governance ([sample_invoice.pdf](file:///Users/falcon/Downloads/sjb-venue/sjb-venue-hub/docs/demo/sample_invoice.pdf)).
- **[Operations & Cutover Runbook](file:///Users/falcon/Downloads/sjb-venue/sjb-venue-hub/docs/RUNBOOK.md):** Docker Compose, Makefile targets, backups, production Firebase/Razorpay/SMTP cutover.
- **[QA Results](file:///Users/falcon/Downloads/sjb-venue/sjb-venue-hub/docs/qa/RESULTS.md) · [Security Matrix](file:///Users/falcon/Downloads/sjb-venue/sjb-venue-hub/docs/qa/SECURITY_MATRIX.md) · [Accessibility & Performance](file:///Users/falcon/Downloads/sjb-venue/sjb-venue-hub/docs/qa/ACCESSIBILITY_AND_PERFORMANCE.md) · [Final Report](file:///Users/falcon/Downloads/sjb-venue/sjb-venue-hub/docs/FINAL_REPORT.md)**

---

## Running Live Android APKs & Automated Checks

### Install & Run Live-API Release APKs over USB (`USE_FAKE_API=false`)

Prebuilt release APKs wired to live HTTP + SSE endpoints (`API_BASE_URL=http://localhost:8000/api/v1`, `ENV=local`, `AUTH_MODE=dev`):
- `apps/venue_booking_app/build/app/outputs/flutter-apk/app-release.apk`
- `apps/staff_console/build/app/outputs/flutter-apk/app-release.apk`

```bash
# Start & seed backend containers, forward USB ports, and install on device
make up && make seed
adb reverse tcp:8000 tcp:8000
adb reverse tcp:9000 tcp:9000
adb install -r apps/venue_booking_app/build/app/outputs/flutter-apk/app-release.apk
adb install -r apps/staff_console/build/app/outputs/flutter-apk/app-release.apk
```

### Verification Suites

```bash
# Backend unit & integration tests (171 passed)
docker compose -f infra/docker-compose.yml exec -T api pytest -q

# Design token linter (0 violations)
dart run packages/design_system/tool/check_tokens.dart

# Shared packages tests (42 passed across core, auth, api_client, design_system, gallery, dynamic_forms, media_kit)
for p in packages/core packages/auth packages/api_client packages/design_system packages/design_system/gallery packages/dynamic_forms packages/media_kit; do
  (cd "$p" && flutter test --no-pub)
done

# Renter App (38 passed) & Staff Console (35 passed)
(cd apps/venue_booking_app && flutter analyze --fatal-infos && flutter test)
(cd apps/staff_console && flutter analyze --fatal-infos && flutter test)
```
