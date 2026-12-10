# SJB Venue Hub — Final Project & Delivery Report

**Client / Institution:** SJB Institute of Technology (SJBIT), Kengeri, Bengaluru  
**Visual Design Concept:** *The Quiet Atrium* (Warm Ivory Stone `#FAF8F4`, Academic Deep Navy `#0F2238`, Burnished Brass `#B08D57`, Fraunces + Inter typography)

---

## 1. Delivered Scope

SJB Venue Hub is a full-stack multi-role venue customisation, instant/approval booking, GST invoicing, executive reporting, and governance platform wired end-to-end across backend APIs, shared packages, and both Flutter client apps:

1. **Backend Platform (`backend/`, FastAPI + PostgreSQL 16 + Redis + ARQ + MinIO + WeasyPrint):**
   - Modular REST API (`/api/v1/*`, 199 OpenAPI paths) covering Auth & Staff 2FA, Venues & Media pipeline, Dynamic Customiser & Event Ranking, Availability & Blackout Calendars, Idempotent Booking Lifecycle (`btree_gist` anti-double-booking), Worked Pricing & GST/SAC Engine, Two-Step Escalation & Custom Approval Policies, Razorpay-compatible Payments & Refunds, Versioned Tax Invoice Template Designer (server PDF + PNG preview), Notifications + Indian DLT templates, Audit Log, SSE realtime stream (`/staff/stream`), and 9 Staff/Executive Reports (PDF + XLSX export).
2. **Shared Dart Packages (`packages/`):**
   - `core` (enums incl. `DepositMode`, 36 canonical RBAC permissions, IST formatters, validators, `AppEnv`)
   - `design_system` (Quiet Atrium tokens, light/dark themes, 155 SVG icons, editorial cards, motion widgets, `check_tokens.dart`)
   - `auth`, `api_client` (`FakeApi` + 10 live Dio-backed `Http*Repository` implementations `HttpAuthRepository`, `HttpSettingsRepository`, `HttpVenuesRepository`, `HttpAvailabilityRepository`, `HttpPricingRepository`, `HttpBookingsRepository`, `HttpCustomiserRepository`, `HttpFormsRepository`, `HttpStaffRepository`, `HttpMediaRepository` switched automatically via `USE_FAKE_API=false`, plus `SjbApiClient` export), `dynamic_forms`, `media_kit`.
3. **Public & Renter App (`apps/venue_booking_app/`, A07 + A08 Integrated):**
   - Unified `GoRouter` (`renterRouterProvider` combining A07 discovery/auth/venue-detail with A08's `buildA08Routes()` covering `/explore`, `/venues/:slug`, `/venues/:slug/book`, `/customise`, `/bookings`, `/bookings/:ref`, `/profile`, `/notifications`, and `/help`), bundled assets, `renter.org@example.com` dev demo sign-in compatibility, Android release APK (`apps/venue_booking_app/build/app/outputs/flutter-apk/app-release.apk`, 86 MB).
4. **Staff Console (`apps/staff_console/`, A09 + A10 Integrated):**
   - Unified `GoRouter` (`staffRouterProvider`) + `StaffConsoleShell` connecting A09 workflows (`StaffLoginScreen`, `StaffDashboardScreen`, `RequestQueueScreen`, `RequestDecisionScreen`, `MasterCalendarScreen`, `MobileCompanionScreen`, `PaymentsOverviewScreen`, live SSE `HttpStaffConsoleRepository` when `USE_FAKE_API=false`) with all A10 feature modules:
     - **`lib/features/admin/`**: `AdminHubScreen` (9 sections), `VenuesAdminScreen` + `VenueBookingModePanel` (owner #1 **Instant Booking Toggle + Approval Flow Picker + 3-Step Flow Wizard**) + `VenueMediaManagerPanel`, `CatalogAdminScreen`, `PricingAdminScreen` + live GST calculator, `FormsAdminScreen`, `ContentAdminScreen`, `ContactAdminScreen`, `NotificationsAdminScreen`, `UsersAdminScreen`, `BrandingAdminScreen`.
     - **`lib/features/super_admin/`**: `SetupHubScreen` (10 governance sections), owner #2 **`TaxInvoiceScreen` + `InvoiceTemplateDesignerScreen`** (3-pane WYSIWYG preview), `EscalationRulesScreen` + live Rule Tester, `ApprovalPoliciesScreen`, `CancellationPolicyScreen`, `DepositPolicyScreen` (canonical `core.DepositMode`), `RolesPermissionsScreen`, `IntegrationsStatusScreen` (`_readyzUrl` origin probe), `AiFlagsScreen`, `AuditLogScreen`, and `SystemStatusScreen`.
     - **`lib/features/reports_executive/`**: `ReportsExecutiveScreen` (Principal **Executive Overview** 6 KPIs, calm charts, turnaround SLAs + **9 Operational Reports** w/ PDF & XLSX export) and `PriorityReservationScreen` (conflict impact preview + 30-second undo).
   - Bundled assets + Android release APK (`apps/staff_console/build/app/outputs/flutter-apk/app-release.apk`, 82 MB).
5. **CI/CD & Documentation:**
   - GitHub Actions CI & Deployment workflows (`infra/ci/ci.yml`, `infra/ci/deploy.yml`), Root `README.md`, `docs/ADMIN_GUIDE.md`, `docs/RUNBOOK.md`, `docs/demo/DEMO_GUIDE.md`, and QA reports + PNG renders in `docs/qa/`.

---

## 2. Verification Summary

- **Backend Automated Tests (`docker compose -f infra/docker-compose.yml exec -T api pytest -q`):** `171 passed` in `51.80s`.
- **Shared Packages Tests (`packages/{core,auth,api_client,design_system,design_system/gallery,dynamic_forms,media_kit}`):** `42 passed` (`9 + 4 + 9 + 14 + 1 + 3 + 2`).
- **Renter App (`apps/venue_booking_app`):** `flutter analyze --fatal-infos` -> `No issues found!`; `flutter test` -> `38 passed`.
- **Staff Console (`apps/staff_console`):** `flutter analyze --fatal-infos` -> `No issues found!`; `flutter test` -> `35 passed` (incl. all A09 & A10 feature, RBAC, 200% text-scale & screenshot tests).
- **Design Token & CI Validation:** `dart run packages/design_system/tool/check_tokens.dart` -> `0 violations`; CI YAML check -> `CI YAML OK`.
- **Live Stack & Concurrency:** Verified `/healthz`, `/readyz` (`database=ok`, `redis=ok`, `storage=ok`), live RBAC 401/403/200 boundaries across all 4 staff personas + renter, PDF/PNG invoice preview (`200 OK`), report PDF export (`16,004 bytes`), and 5x parallel slot submission locking (`1x 201`, `4x 409 SLOT_UNAVAILABLE`).
- **Android Release APKs Built for Physical Devices (`USE_FAKE_API=false`):**
  - `apps/venue_booking_app/build/app/outputs/flutter-apk/app-release.apk` (`86M`)
  - `apps/staff_console/build/app/outputs/flutter-apk/app-release.apk` (`82M`)

---

## 3. Handoff / Pre-Production Checklist

1. **Accounts Office GSTIN & Bank Details:** Enter official college GSTIN, bank account/IFSC, and publish GST Invoice Template v2 via **Setup -> Tax & invoices**.
2. **Production Env Switch:** Follow `docs/RUNBOOK.md` §4 (`AUTH_MODE=firebase`, `PAYMENT_PROVIDER=razorpay`, DLT SMS sender/templates, PostgreSQL backup schedule).
