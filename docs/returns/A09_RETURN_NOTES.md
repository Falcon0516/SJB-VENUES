# A09 Return Notes — Staff Console (App B) Core & Final Integration

## Completed Scope
All deliverables for A09 (`_packs/A09_staff_console_core/00_START_HERE.md`, `prompts/13_APP_B_STAFF_CONSOLE_CORE.md`, and final Staff Console integration & Android APK readiness) are complete in `sjb-venue-hub/apps/staff_console/`:

1. **Bundled Assets & Package Config (`apps/staff_console/pubspec.yaml`)**
   - Copied all 7 A09 assets verbatim from `_packs/A09_staff_console_core/assets/`:
     - `assets/decor/banners/principal_overview.webp` & `principal_overview@card.webp`
     - `assets/decor/banners/staff_home_desk.webp` & `staff_home_desk@card.webp`
     - `assets/decor/banners/staff_home_stone.webp` & `staff_home_stone@card.webp`
     - `assets/videos/staff_login_loop_landscape.mp4`
   - Declared `dio: ^5.7.0` under `dependencies:`, set `uses-material-design: true`, and declared `assets/decor/banners/` and `assets/videos/` under `flutter.assets:`.

2. **Live HTTP + SSE Repository Switching (`lib/features/shell/data/`)**
   - `http_staff_console_repository.dart`: Implemented `HttpStaffConsoleRepository(Ref)` backed by `dioProvider` (`packages/api_client`) matching the backend endpoints in `docs/api/openapi.json`:
     - Dashboard & analytics (`GET /staff/dashboard`, `/staff/bookings`, `/staff/reports/{executive_summary,utilisation,revenue}`)
     - Booking queue, detail & decisions (`GET /staff/bookings`, `GET /staff/bookings/{id}`, `POST /staff/bookings/{id}/review`, `POST /staff/bookings/{id}/decision`, `POST /staff/bookings/{id}/decision/undo`, `POST /staff/bookings/bulk-decision`, `/notes`, `/call-log`, `/override` with action normalization `approve -> force_approve`, `cancel -> force_cancel`, `reject -> force_reject`, and saved views `/staff/saved-views`)
     - Master calendar & priority reservations (`GET /staff/calendar`, `POST/DELETE /staff/blocks`, `POST /staff/bookings/internal`, `POST /staff/priority-reservations`, `/undo`, `GET /pass/verify/{token}`)
     - Finance ledgers & notifications (`GET /staff/payments`, `/staff/deposits/due`, `/staff/invoices`, `/staff/payments/reconciliation`, `GET /staff/notifications`, `/read`, `/read-all`, `POST /me/devices`)
     - Auth 2FA/TOTP/reset (`/staff/auth/2fa/request-email-code`, `/password-reset/{request,confirm}`, `/totp/{enroll,confirm}`)
     - Live SSE (`POST /staff/stream/token` + `GET /staff/stream` with `last_event_id` resume and automatic reconnect).
   - `staff_console_repository.dart`: Added `dispose()` to `StaffConsoleRepository` and updated `staffConsoleRepositoryProvider` to return `FakeStaffConsoleRepository` when `apiConfigProvider.useFakeApi == true` and `HttpStaffConsoleRepository(ref)` when `useFakeApi == false`.

3. **Full Router & RBAC Integration (`lib/router/app_router.dart`)**
   - Replaced all placeholder views in `staffRouterProvider` with `StaffConsoleShell`, `StaffLoginScreen`, `StaffDashboardScreen`, `RequestQueueScreen`, `RequestDecisionScreen`, `MasterCalendarScreen`, `PaymentsOverviewScreen`, and `MobileCompanionScreen` (`/mobile`), plus A10's `AdminHubScreen` (`/venues`, `/content`, `/pricing`, `/users`, `/notifications`, `/admin`), `SetupHubScreen` (`/roles`, `/audit`, `/setup`), `ReportsExecutiveScreen` (`/reports`), and `PriorityReservationScreen` (`/priority`, guarded on `PermissionCode.priorityReserve`).
   - Preserved `AuthRouteGuards` redirects to `/login` (with post-auth `from` redirect) and `/forbidden` (`ForbiddenStateView`).

4. **Android Manifest & Release Gradle Build (`apps/staff_console/android/`)**
   - `android/app/src/main/AndroidManifest.xml`: Added `<uses-permission android:name="android.permission.INTERNET"/>`, `android:usesCleartextTraffic="true"`, and `android:label="SJB Staff Console"`.
   - `android/build.gradle.kts`: Configured library subprojects with `compileSdk < 36` (e.g., `file_picker`) to compile against Android API 36 so `flutter_plugin_android_lifecycle` AAR metadata checks pass cleanly.

5. **Staff Console Core Screens, Goldens & Dashboard Adjustments**
   - `lib/features/dashboard/presentation/staff_dashboard_screen.dart` & `widgets/dashboard_analytics_row.dart`: Kept `'Needs your decision'` heading, added responsive `'Home · <DATE>'` overline wrap, and marked historical `Recent activity` `TimelineProgress` steps as `TimelineStepStatus.completed` so default-motion widget tests settle cleanly.
   - `test/features/http_and_router_integration_test.dart`: Added tests verifying `useFakeApi` provider switching, live `HttpStaffConsoleRepository` OpenAPI mapping against a stubbed Dio `HttpClientAdapter`, and `StaffConsoleApp` end-to-end GoRouter + RBAC routing across A09 & A10 screens.

## Partial / Blocked Items
- None. (`docs/PROGRESS.md` was intentionally left untouched per orchestrator instruction to avoid concurrent edits.)

## Contract Changes
- None. All endpoints, permissions, error codes, enums, and status strings align verbatim with `docs/contracts/` and `docs/api/openapi.json`.

## Verification & Observed Results (after final edits)
1. **Design Token Discipline (`sjb-venue-hub`)**
   - Command: `dart run packages/design_system/tool/check_tokens.dart`
   - Result: `Token check passed: 0 violations outside design_system.`
2. **Static Analyzer (`apps/staff_console`)**
   - Command: `flutter analyze --fatal-infos --no-pub`
   - Result: `No issues found! (ran in 4.5s)`
3. **Full Test Suite (`apps/staff_console`)**
   - Command: `flutter test --no-pub -j 1`
   - Result: `00:34 +35: All tests passed!` (35 passed, 0 failed across A06 `widget_test.dart`, all A09 core/HTTP/router tests, and all A10 admin/super-admin/reports/QA tests).
4. **Release Android APK (`apps/staff_console`)**
   - Command: `flutter build apk --release --dart-define=USE_FAKE_API=false --dart-define=API_BASE_URL=http://localhost:8000/api/v1 --dart-define=ENV=local --dart-define=AUTH_MODE=dev`
   - Result: `✓ Built build/app/outputs/flutter-apk/app-release.apk (86.4MB)` (`82M` on disk at `apps/staff_console/build/app/outputs/flutter-apk/app-release.apk`).
