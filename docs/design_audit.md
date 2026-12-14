# SJB Venue Hub & Staff Console — Saffron Atrium + Midnight Navy Design Audit (`feat/ui-ux-update`)

## 1. Executive Summary & Midnight Navy Override
This audit verifies the end-to-end **Saffron Atrium** institutional UI/UX, motion, Heritage Banner, print template, native/web splash continuity, system-state matrix, and Kannada typography upgrade across:
- `packages/design_system`
- `apps/venue_booking_app` (SJB Venue Hub)
- `apps/staff_console` (SJB Staff Console)
- `backend/app/templates/` & `backend/app/modules/invoices/`

**Critical Palette Override Applied:** All cool/indigo blues (`#0C1054`, `#1A1F8C`, `#1D1736`) specified in draft notes were replaced strictly with the existing **Midnight Navy** institutional family (`#0F2238` / `#1B3A5C` / `#0A1827` light; `#09111E` / `#0F1A2B` / `#132136` / `#1B2D47` / `#26486E` / `#6D9BC9` dark) paired with Warm Cream canvases (`#FFF8F0`, `#FDEBD7`), Kesari Saffron accents (`#FF9A3D`, `#FFB067`, `#E8590C`, `#C84A0A`, `#A63A06`), gold-yellow warning semantics (`#C99A06`/`#7A4A06`/`#FFF4CC` light; `#E3B93A`/`#F5D77A`/`#2C2410` dark), and `sacredRed` (`#A31621` / `#FF8A8F`).

---

## 2. Anti-Template & Motion Charter Verification (§10 & §5.7)

| Check / Banned Pattern | Automated / Manual Result | Evidence |
| --- | --- | --- |
| Raw `#0C1054` / `#1A1F8C` / `#1D1736` indigo overrides | **0 matches** across `packages/design_system/lib`, `apps/venue_booking_app/lib`, `apps/staff_console/lib` | AST/regex code scan + `packages/design_system/test/saffron_atrium_uiux_test.dart` |
| Banned `Curves.bounce*` / `Curves.elastic*` | **0 matches** across all Dart packages & apps | AST/regex scan + `curveEmphasizedDecel` / `curveEmphasizedAccel` / `springSettle` |
| Emoji characters in production UI strings | **0 matches** across `lib/**` | Regex scan across `[\U0001F300-\U0001FAFF\u2600-\u27BF]` |
| `BackdropFilter` outside sticky collapsing header | **0 violations** (strictly limited to `heritage_header_delegate.dart:94` and `explore_page.dart:788`, gated by `!disableBlur`/`disableHeaderScale`) | Audit removed extra search-pill `BackdropFilter` in `explore_page.dart` |
| Heritage Banner LTR slot order (`heritage_1 -> heritage_2 -> heritage_3 -> college_emblem`) | **Pass** even under `TextDirection.rtl` | `packages/design_system/test/saffron_atrium_uiux_test.dart` |
| No Swamiji portraits on Forbidden, Error, Maintenance, NotFound, Avatar, Destructive, or Loader surfaces | **Pass** (`college_emblem` or `diya` only) | `ForbiddenStateView`, `MaintenanceStateView`, `NotFoundStateView`, `SessionExpiredDialog`, `StampSeal`, `rbac_forbidden_principal_setup_compact_light.png` |
| Kannada typography (`NotoSansKannada` / `NotoSerifKannada`, `letterSpacing: 0`, `height * 1.15`, `1.5x` text scale overflow) | **Pass** (no clipping/overflow at `1.5x` and `2.0x` scale assertions) | `saffron_atrium_uiux_test.dart` + `apps/staff_console` `permissions_accessibility_screenshots_test.dart` |
| Rollback safety valve (`BRAND_THEME=saffron|quiet`) | **Implemented** | `packages/design_system/lib/tokens/colors.dart` |

---

## 3. Screen-by-Screen & Visual Inspection Matrix

| Screen / Artifact | Viewport / Theme | Visual & Functional Fixes Made During Audit | Status |
| --- | --- | --- | --- |
| Design System Gallery (`docs/design/gallery/{light,dark}_{compact,expanded}.png`) | Compact & Expanded, Light & Dark | Re-verified Midnight Navy `PlasterCard`, `gradKesariCTA`, gold warning pills, Saffron sparklines, M10 stepper thread fill | **Pass** |
| Splash & Native Launch (`SplashPage`, Android/iOS/Web splash) | Compact & Expanded Dark `#0F2238` | Procedural Midnight Navy + Saffron sunrise reveal (`SplashSequence`), native background `#0F2238` + `launch_mark.png`, web `index.html` & `manifest.json` updated | **Pass** |
| Login & Auth (`LoginPage`, `SaffronAuthShell`, `StaffLoginScreen`, `ProfileOnboardingPage`) | 390x844 & Expanded Desktop | Disabled perpetual 14s idle ring loop inside standalone `SaffronAuthShell` (`MotionPreferences(lowPowerMode: true)`) so `pumpAndSettle` settles deterministically; preserved GSTIN validation + Demo Fill flows | **Pass** |
| Venue Hub Explore (`apps/venue_booking_app/test/goldens/explore_*.png`) | Compact & Expanded, Light & Dark | Removed duplicate desktop top-bar `HeritageBanner` from `app_router.dart` (handled once by `AdaptiveScaffold` on the left); removed extra `BackdropFilter` inside search pill; preserved Live Category Cover Thumbnails | **Pass** |
| Venue Detail (`apps/venue_booking_app/test/goldens/venue_detail_compact.png`) | Compact 390x844 & Expanded | Wrapped `_StickyTabsDelegate.build` in `SizedBox.expand` fixing `SliverGeometry` `layoutExtent (52) > paintExtent (47)` assertion; preserved 360° viewer & gallery/video controls | **Pass** |
| Bookings Detail & Payment Success (`BookingDetailPage`, `PaymentResultViews`, `InvoicePreviewDialog`) | 390x844 & Expanded | Fixed `HeritageVariant.print` responsive layout (`width < 460` places 4 print medallions cleanly above full-width center text, resolving `24 px` overflow); scoped QR print strip with `Theme(data: AppTheme.light())` + `#FFF8F0` for Dark Mode; guarded `nav.canPop()` in `InvoicePreviewDialog` | **Pass** |
| Customise & Match Gauge (`apps/venue_booking_app/test/goldens/customise_dark.png`) | Dark 390x844 | Verified dark Midnight Navy canvas, Fraunces display heading contrast (`#6D9BC9`), diamond `DrawRule`, and Saffron CTA | **Pass** |
| Staff Dashboard & Decision (`apps/staff_console/test/features/goldens/dashboard_principal.png`, `screenshots/decision_expanded.png`) | Expanded & Compact, 200% Scale | Preserved calm Midnight Navy `Approve` buttons (`StaffCalmApproveButton`), monochrome emblem inside `StampSeal`, Principal `@sjbit.edu.in` login, Demo Fill chooser, and 5s `_StaffAutoRefreshHost` | **Pass** |
| Staff Admin & Super Admin (`docs/qa/screens/*.png`) | Compact Dark & Expanded Light/Dark | Preserved `+ Add new venue` workflow (`VenuesAdminScreen`), added P11 Heritage Preview + AA contrast checker (`BrandingAdminScreen`), Print-variant strip in Invoice Designer, M10 timeline in Audit Log, and emblem-only Forbidden screen | **Pass** |
| Backend Print PDF & Email (`backend/app/templates/{invoices,email}/`) | A4 Print PDF & HTML Email | Added `#FFFFFF` / `#0F2238` / `#C84A0A` print-safe `.heritage-print-strip` (`|| Jai Sri Gurudev ||`, trust attribution, campus address), verified 1-page A4 output and zero external network fetches | **Pass** |

---

## 4. Verification Command Summary (After Final Code Edits)

- **`tools/regrade_assets.py`** (via `sjb-venue-hub-api-1`): Remapped `#0C1054` banner & plaster backgrounds cleanly to Midnight Navy `#0F2238` across `banner/*`, `G04_navy_plaster_tile_1024.webp`, `heritage.json`, and 56 existing `.webp` brand/decor assets.
- **`tools/verify_heritage.py`** (via `sjb-venue-hub-api-1`):
  - Default mode: **Exit 0** — all 8 banner artwork variants (`2880x560` desktop, `1170x450` mobile) verified with exact `(2,2)=(255, 248, 240)` light and `(15, 34, 56)` dark edges.
  - Release gate (`--require-final`): **Exit 1** (`NOT RELEASE READY`) while medallions in `packages/design_system/assets/heritage/provisional/` await finals in `final/` and slots `heritage_1..3` await administration confirmation in `heritage.json`. Wired into `.github/workflows/deploy.yml` (`build-web` and `build-apks` run `verify_heritage.py`, enforcing `--require-final` on `refs/tags/v*`).
- **Workspace Static Analysis:** `flutter analyze packages/core packages/auth packages/api_client packages/design_system apps/venue_booking_app apps/staff_console` -> **No issues found!**
- **Flutter Test Suites:**
  - `packages/core`: **10 passed** (`core_test.dart`)
  - `packages/auth`: **8 passed** (`auth_test.dart`)
  - `packages/api_client`: **13 passed** (`fake_api_test.dart`, `http_repositories_test.dart`)
  - `packages/design_system`: **31 passed** (`components_accessibility_test.dart`, `currency_field_test.dart`, `gallery_goldens_test.dart`, `saffron_atrium_uiux_test.dart`, `wave1a_visual_and_controls_test.dart`)
  - `apps/venue_booking_app`: **88 passed** (full suite including E2E flows, live category covers, Demo Fill, 360° viewer, Kannada & Saffron Atrium widget tests, updated `explore_*.png` and `venue_detail_compact.png` goldens)
  - `apps/staff_console`: **63 passed** (full suite including Principal `@sjbit.edu.in`, Add New Venue, RBAC, 200% text scaling QA screenshots, Request Decision, Executive Reports, and 11-tab Setup Hub)
- **Backend `pytest`** (`docker exec -e PAYMENT_PROVIDER=mock -e RAZORPAY_DEMO_VERIFY_FALLBACK=false -e GOOGLE_OAUTH_CLIENT_ID= sjb-venue-hub-api-1 pytest -q --tb=short`): **240 passed, 1 failed, 1 skipped** (earlier run before UTC midnight rollover on Dec 13 passed **241 passed, 1 skipped**). Isolated invoice/PDF/customiser check (`pytest tests/test_customiser_ask.py tests/unit/invoices/test_template_numbering_and_pdf.py -q --tb=short`): all 7 invoice/PDF/print-strip tests in `test_template_numbering_and_pdf.py` passed; the single failure was pre-existing date-sensitive `tests/test_customiser_ask.py::test_ask_occupancy_and_budget_returns_formatted_response_with_prefill` (`datetime.now(UTC) + timedelta(days=6)` landing on Sunday Dec 20 UTC after UTC midnight).
