# SJB Venue Hub — QA & Verification Results

**Verification Run Date:** 2026-12-10  
**Verifier:** Agent A10 (`staff_console` Admin, Super Admin, Principal Executive/Reports, CI & Cross-Stack QA)

---

## 1. Summary Dashboard

| Verification Suite | Scope | Command | Result | Details |
|---|---|---|---|---|
| **Backend Pytest Suite** | Full FastAPI modules (unit + integration against Postgres/Redis/MinIO) | `docker compose -f infra/docker-compose.yml exec -T api pytest -q` | **PASS (`171 passed` in 51.80s)** | Covers booking concurrency, escalation, GST invoices, RBAC matrix, reports, media, notifications, auth/2FA |
| **Staff Console Analyzer (`--fatal-infos`)** | `admin`, `super_admin`, `reports_executive` + A10 test files | `flutter analyze --fatal-infos lib/features/{admin,super_admin,reports_executive} test/features/{admin,super_admin,reports_executive,qa}` | **PASS (`0 issues`)** | Strictly typed under `very_good_analysis` |
| **Staff Console Widget, Permission, 200% Text-Scale & Screenshot Tests** | A10 deliverables + RBAC gating + visual captures | `flutter test test/features/{admin,super_admin,reports_executive,qa}` | **PASS (`13 passed`, 0 failures)** | Captures 8 Light/Dark Compact/Expanded PNG screenshots in `docs/qa/screens/` |
| **Design Token Linter** | Workspace Flutter/Dart code | `dart run packages/design_system/tool/check_tokens.dart` | **PASS (`0 violations`)** | Enforces Quiet Atrium token purity |
| **CI Workflow YAML Validation** | `infra/ci/ci.yml`, `infra/ci/deploy.yml` | `python3 -c "import yaml; ..."` | **PASS (`CI YAML OK`)** | Valid GitHub Actions workflow schemas |
| **Live Docker Stack Health & Readiness** | 6 containers (`api`, `worker`, `postgres`, `redis`, `minio`, `mailpit`) | `GET /healthz`, `GET /readyz` | **PASS (`200 OK`)** | Database, Redis, and MinIO all report `ok` |
| **Live RBAC & Auth Probe Matrix** | 4 staff roles (`super_admin`, `administration`, `principal`, `finance`) + renter + anon | Live HTTP suite vs `http://localhost:8000/api/v1` | **PASS (13/13 checks)** | Exact 401/403/200 enforcement observed |
| **Live Concurrency Overlap Test** | 5 concurrent `POST /bookings` for identical `Main Auditorium` slot | 5 parallel threads w/ distinct `Idempotency-Key` | **PASS (`1x 201`, `4x 409 SLOT_UNAVAILABLE`)** | PostgreSQL `btree_gist` prevents double-booking |
| **WCAG Contrast Audit** | All `AppColors.light` & `AppColors.dark` semantic text/surface pairs | Relative luminance calculation | **PASS w/ 2 advisory notes** | All body & dark tokens `>= 4.74:1`; `light.success` (`4.35:1`) & `light.warning` (`3.16:1`) noted in `ACCESSIBILITY_AND_PERFORMANCE.md` |

---

## 2. Detailed A10 Automated Test Coverage (`apps/staff_console/test/features/`)

1. **`test/features/admin/admin_panel_test.dart`**
   - Toggles **Main Auditorium** booking mode (`Request` <-> `Instant`) -> verifies consequence `ConfirmationSheet` ("This affects new bookings only...") -> confirms flow switch -> opens **"Create a new flow"** 3-step approval policy wizard.
   - Navigates **Pricing -> Price calculator** -> verifies worked GST/deposit calculation rendering.
   - Navigates all **9 tabs** in `AdminHubScreen` (`Venues & modes`, `Catalogue`, `Pricing & rules`, `Forms`, `Content`, `Contact`, `Notifications`, `Users`, `Branding`) cleanly.
2. **`test/features/super_admin/super_admin_panel_test.dart`**
   - Renders `TaxInvoiceScreen` & `InvoiceTemplateDesignerScreen` -> opens **Reset to default** and **Publish template** consequence confirmation dialogs.
   - Verifies `EscalationRulesScreen` rule priority list and runs **Test escalation outcome** rule tester (`Needs Principal`).
   - Verifies `CancellationPolicyScreen` & `DepositPolicyScreen` live example calculations (`₹5,000`).
   - Verifies `RolesPermissionsScreen` plain-language permissions & `AiFlagsScreen` normalized weights.
   - Navigates all **10 tabs** in `SetupHubScreen` (`Tax & invoices`, `Escalation rules`, `Approval flows`, `Cancellation`, `Deposit`, `Roles`, `Integrations`, `AI & flags`, `Audit log`, `System`) cleanly.
3. **`test/features/reports_executive/reports_executive_test.dart`**
   - Renders `ReportsExecutiveScreen` as `principal` -> verifies 6 executive KPIs, switches to **Operational reports -> Revenue & GST**, triggers PDF export.
   - Renders `PriorityReservationScreen` as `principal` -> confirms priority reservation -> verifies confirmation card & 30-second Undo banner.
4. **`test/features/qa/permissions_accessibility_screenshots_test.dart`**
   - Enforces RBAC `ForbiddenStateView` & tab visibility across `super_admin`, `administration`, `principal`, `finance`, and `venue_coordinator`.
   - Verifies **0 layout overflows** at **200% text scaling (`TextScaler.linear(2.0)`)** on Compact (`390x844`) and Expanded (`1280x960`) across key screens.
   - Generates 8 verified PNG screenshots in [docs/qa/screens/](file:///Users/falcon/Downloads/sjb-venue/sjb-venue-hub/docs/qa/screens/).

---

## 3. Defects Found & Fixed During QA

1. **Infinite Riverpod `.family` rebuild loop (`ReportsExecutiveScreen`):** Caching `_anchorUtc = DateTime.now().toUtc()` in State eliminated a rebuild timeout caused by evaluating `DateTime.now()` on every `build()`.
2. **`MasterDetail` unbounded vertical layout (`CatalogAdminScreen`):** Replaced outer `ListView` with `Column` + `Expanded` and wrapped `master` and `detail` panes in `SingleChildScrollView` so facility and add-on lists never overflow.
3. **200% text-scale layout hardening (`InvoiceTemplateDesignerScreen`, `ReportsExecutiveScreen`, `VenueBookingModePanel`):** Added automatic stacked responsive breakpoints at text scales `>= 1.5x`, wrapped header banner rows and QR labels with `Expanded`/`Wrap`, shortened confirmation button labels to fit 460px dialogs cleanly, and swapped `ApprovalCardSkeleton` for `KpiTileSkeleton` on compact screens.

---

## 4. Known Cross-Agent Integration Items Logged in `docs/PROGRESS.md`

- **Router Wiring (`A09`):** `apps/staff_console/lib/router/app_router.dart` should replace placeholder route builders for `/admin/*`, `/setup/*`, `/reports`, and `/priority` with `AdminHubScreen`, `SetupHubScreen`, `ReportsExecutiveScreen`, and `PriorityReservationScreen`.
- **Shared Core / API Client / Tokens (`A06` / `A03`):** Export `DepositMode` in `packages/core/lib/src/enums.dart`, fix OpenAPI StrEnum `$ref` mapping in `packages/api_client/lib/src/generated/models.g.dart`, and consider tightening `ApprovalCardSkeleton` + `light.success` / `light.warning` contrast in `packages/design_system/`.
- **Optional Backend Admin Users CRUD (`A01`/backend):** Only `/admin/users/{id}/revoke-sessions` currently exists; user listing/invite/block endpoints are stubbed cleanly behind the repository interface for future wiring.
