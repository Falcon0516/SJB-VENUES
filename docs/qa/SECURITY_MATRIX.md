# SJB Venue Hub — Security & RBAC Matrix

**Owner:** Agent A10 (QA & Security Verification)  
**Scope:** Backend FastAPI RBAC & auth enforcement (`http://localhost:8000/api/v1`) and Staff Console UI gating (`AdminPermissionGate`).

## 1. Seeded Accounts & Authentication Model

| Persona | Account / Email | Auth Flow | Role Key | Verified Live Login |
|---|---|---|---|---|
| Super Admin | `super@sjbit.local` | Password + TOTP 2FA (`000000` dev) | `super_admin` | HTTP 200 (JWT issued) |
| College Administration | `admin@sjbit.local` | Password + TOTP 2FA (`000000` dev) | `administration` | HTTP 200 (JWT issued) |
| Principal | `principal@sjbit.local` | Password + TOTP 2FA (`000000` dev) | `principal` | HTTP 200 (JWT issued) |
| Finance Office | `finance@sjbit.local` | Password + TOTP 2FA (`000000` dev) | `finance` | HTTP 200 (JWT issued) |
| External Renter (Org) | `renter.org@example.com` | Password / Email OTP / Phone OTP | `renter` | HTTP 200 (JWT issued) |

## 2. Live API RBAC & Auth Matrix (Observed Against Running Docker Stack)

| Probe Description | Method & Endpoint | Expected | Observed HTTP & Behaviour |
|---|---|---|---|
| Unauthenticated -> Staff settings | `GET /api/v1/admin/settings` | 401 | **401 UNAUTHENTICATED** (`Authentication credentials were not provided.`) |
| Renter JWT -> Staff settings | `GET /api/v1/admin/settings` | 403 | **403 FORBIDDEN** (`Staff account required.`) |
| Super Admin -> Staff settings | `GET /api/v1/admin/settings` | 200 | **200 OK** (returns registered setting records) |
| Administration -> Tax config write | `PUT /api/v1/admin/settings/tax.config` | 403 | **403 FORBIDDEN** (`Missing required permission 'config.tax_invoice'`) |
| Administration -> Roles & Permissions | `GET /api/v1/admin/roles` | 403 | **403 FORBIDDEN** (`Missing required permission: roles.manage.`) |
| Super Admin -> Roles & Permissions | `GET /api/v1/admin/roles` | 200 | **200 OK** (returns seeded role list) |
| Principal -> Executive overview | `GET /api/v1/staff/reports/executive_summary` | 200 | **200 OK** (returns aggregated metrics JSON) |
| Finance -> Executive overview | `GET /api/v1/staff/reports/executive_summary` | 403 | **403 FORBIDDEN** (`Executive reports require reports.executive permission.`) |
| Finance -> Revenue report JSON | `GET /api/v1/staff/reports/revenue` | 200 | **200 OK** |
| Finance -> Revenue report PDF export | `GET /api/v1/staff/reports/revenue/export?format=pdf` | 200 | **200 OK** (`application/pdf`, `16004` bytes) |
| Administration -> Background jobs | `GET /api/v1/admin/jobs` | 403 | **403 FORBIDDEN** (`Missing required permission: config.integrations.`) |
| Super Admin -> Background jobs | `GET /api/v1/admin/jobs` | 200 | **200 OK** (`total_run`, cron schedules & dead-letter metrics) |
| Super Admin -> Live Invoice Template Preview | `POST /api/v1/admin/invoice-templates/preview?format=json` | 200 | **200 OK** (`pages=1`, `has_pdf=True`, `has_png=True`) |

## 3. Concurrency, Idempotency & Security Headers (Observed Live)

- **PostgreSQL Overlap Exclusion Check:** 5 concurrent `POST /api/v1/bookings` submissions (distinct `Idempotency-Key` UUIDs) for the exact same open slot (`Main Auditorium`, `2026-12-22T04:30:00Z` to `08:30:00Z`) produced **exactly 1 `HTTP 201 Created` (`VH-2026-0014`)** and **4 `HTTP 409 SLOT_UNAVAILABLE`** responses returning alternative slot suggestions (`details.alternatives`), cleanly cancelled post-test.
- **HTTP Response Security Headers (`GET /api/v1/venues`):** Verified `x-content-type-options: nosniff`, `x-frame-options: DENY`, and `x-request-id` correlation header present.
- **Staff 2FA Enforcement:** `POST /api/v1/staff/auth/login` returns a `temp_token` challenge requiring `POST /api/v1/staff/auth/2fa/verify` before an access token is issued.

## 4. Staff Console UI Permission Matrix (Verified via Widget Tests)

Verified in `apps/staff_console/test/features/qa/permissions_accessibility_screenshots_test.dart` using `AdminPermissionGate`:

| Screen / Feature | `super_admin` | `administration` | `principal` | `finance` | `venue_coordinator` |
|---|---|---|---|---|---|
| `VenuesAdminScreen` | Allowed (Edit) | Allowed (Edit) | Denied / Read-only (no `venues.edit`) | Denied | View only |
| `TaxInvoiceScreen` & Template Designer | Allowed (Edit) | `ForbiddenStateView` | `ForbiddenStateView` | Denied | Denied |
| `EscalationRulesScreen` | Allowed (Edit) | Denied | Denied | Denied | `ForbiddenStateView` |
| `RolesPermissionsScreen` | Allowed (Edit) | Denied | `ForbiddenStateView` | Denied | Denied |
| `ReportsExecutiveScreen` (`Executive overview` tab) | Allowed | Hidden (ops only) | Allowed (`reports.executive`) | Hidden (`Operational reports` only) | Hidden |
| `PriorityReservationScreen` | Allowed | `ForbiddenStateView` | Allowed (`priority.reserve`) | Denied | Denied |
| Phone / Compact Viewports (`< 600px`) | Read-only notice banner (`Open on a computer to edit configuration`) | Read-only notice banner | View / read-only notice | Read-only notice | Read-only notice |
