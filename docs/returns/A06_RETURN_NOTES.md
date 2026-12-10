# A06 — Flutter Foundation, Design System & Core Packages Return Notes

## 1. Completion Status

- **Complete**:
  - **Monorepo & Guardrails (`melos.yaml`, `pubspec.yaml`, `analysis_options.yaml`, `packages/design_system/tool/check_tokens.dart`)**:
    - Configured Melos workspace across all 9 Dart/Flutter packages (`core`, `design_system`, `design_system_gallery`, `auth`, `api_client`, `dynamic_forms`, `media_kit`, `venue_booking_app`, `staff_console`) with `very_good_analysis` + strict type/info enforcement (`--fatal-infos`).
    - Enforced design-system purity via `packages/design_system/tool/check_tokens.dart`, blocking hardcoded `Color(0x...)`, `Colors.*`, hex color strings, or runtime font fetches outside `packages/design_system`.
  - **Curated & Generated Assets (`packages/design_system/assets/`, `packages/design_system/tool/`)**:
    - Bundled all 48 `.webp` assets from `_packs/A06_flutter_design_system/assets/` into `packages/design_system/assets/` (`38` under `decor/{surfaces,patterns,overlays}` and `10` under `brand/`), plus `splash/splash_preview.webp` (`49` `.webp` files total), `6` local fonts (`Fraunces-Variable.ttf`, `Inter-{Regular,Medium,SemiBold,Bold,Italic}.ttf`), `155` custom Lucide SVGs in `icons/`, `5` brand SVGs in `brand/` (including `logo_mark_staff.svg`), and `splash/{splash_landscape.mp4,splash_portrait.mp4,splash_preview.webp}` alongside `make_splash.sh`, `generate_icons.py`, and `generate_native_branding.py`.
  - **Design System (`packages/design_system/`)**:
    - Implemented light/dark theme tokens (`AppColors`, `AppTypography`, `AppSpacing`, `AppRadii`, `AppElevation`, `AppMotion`, `MotionPreferences`), `BrandMark` (incl. `BrandMarkVariant.staff` rendering `assets/brand/logo_mark_staff.svg`), `BrandWordmark`, and `AppIcons` + `AppIcon` (`155` icons).
    - Built adaptive layouts (`AdaptiveScaffold`, `ResponsiveGrid`, `MasterDetail`) and full component library (`buttons.dart`, `chips.dart`, `inputs.dart`, `cards.dart` incl. `ArchClipper` & `ArchFrame`, `domain_cards.dart` incl. `KpiTile` with `CountUp` `numericValue` & `BookingPassQrCard`, `month_calendar.dart`, `day_timeline_slot_picker.dart`, `data_gauges.dart` incl. `AppChartTheme`, `navigation.dart`, `rating_avatar_price.dart`, `staff_widgets.dart`, `feedback_overlays.dart`, `states_skeletons.dart`, `steppers.dart`).
    - Hardened dark-mode contrast, `KpiTile` border rendering, `MonthCalendar` header/grid responsiveness at `1.5×` text scale, and `MotionPreferences.disableLoops` gating on repeating animation controllers (`ken_burns.dart`, `shimmer.dart`, `timeline_progress.dart`, `pull_to_refresh_indicator.dart` via `AppPullToRefreshIndicator`).
  - **Interactive Gallery & Documentation (`packages/design_system/gallery/`, `docs/design/`)**:
    - Delivered the 8-section gallery (`Tokens & Materials`, `Brand & 155 Icons`, `Buttons & Chips`, `Inputs & Rules`, `Calendar & Timeline`, `Cards & States`, `Staff & Layouts`, `Motion & Splash`) with Light/Dark, `1.0×`/`1.5×` text scale, Motion Full/Reduced, and LTR/RTL toggles, regenerated 4 golden screenshots (`docs/design/gallery/{light,dark}_{expanded,compact}.png`), and published `docs/design/copy_deck.md` and `docs/design/motion_performance.md`.
  - **Core Packages & App Bootstraps (`packages/{core,auth,api_client,dynamic_forms,media_kit}/`, `apps/{venue_booking_app,staff_console}/lib/bootstrap/`)**:
    - `packages/core`: `Result`, `AppFailure`, INR paise/words formatting, IST date/duration helpers, validation, and constants.
    - `packages/auth`: `AuthState`, `AuthController`, `AuthRefreshInterceptor`, and `AuthRouteGuards` (`go_router` role/permission route guards).
    - `packages/api_client`: `FakeApi` (with `_idempotentBookings` deduplication on booking creation and canonical RBAC permission grants in `verifyStaffTwoFactor`), Dio client setup, and compatibility alongside A05's generated `SjbApiClient` (`packages/api_client/lib/src/generated/`).
    - `packages/dynamic_forms`: schema parser (`FormSchemaEngine`), `visible_if` rule evaluator, stateful `DynamicFormRenderer`, and `DynamicFormBuilder`.
    - `packages/media_kit`: `BlurHashDecoder`, `BlurHashPlaceholder`, resolution variant selector, `PresignedUploadService`, and `MediaUploadPicker`.
    - App bootstraps: wired `dioProvider` with `AuthRefreshInterceptor`, `AppAsyncView<T>` / `listenFailureToast` (`apps/venue_booking_app/lib/bootstrap/app_bootstrap.dart`), and `StaffAsyncView<T>` / `listenStaffFailureToast` (`apps/staff_console/lib/bootstrap/app_bootstrap.dart`).
- **Partial**: None within A06-owned paths.
- **Blocked**: None.

## 2. Contract Changes

No changes were made to `docs/contracts/enums.md`, `docs/contracts/permissions.md`, `docs/contracts/settings_keys.md`, or `docs/contracts/error_codes.md`. All `FakeApi` RBAC permissions, error codes, and status enums align with A01's contracts.

## 3. Requests for Other Agents

- **A07–A10 (Flutter Apps)**:
  1. Keep all app UI strictly token-driven via `context.colors`, `context.text`, `context.space`, `context.radii`, and `DesignSystem` components; run `dart run packages/design_system/tool/check_tokens.dart` (via `melos run analyze`) after UI changes.
  2. When building screens with async Riverpod state, prefer `AppAsyncView<T>` / `listenFailureToast` (renter) and `StaffAsyncView<T>` / `listenStaffFailureToast` (staff) exported by the respective `lib/bootstrap/app_bootstrap.dart`.
  3. Notice `packages/design_system/gallery` emits a non-fatal `flutter build web` warning about missing `MaterialIcons` font family when building without `uses-material-design: true`; our app icon system uses `AppIcons` + `AppIcon`, while `apps/*/pubspec.yaml` can keep `uses-material-design: true` if Flutter's built-in Material pickers/tooltips need standard Material glyphs.

## 4. Verification Commands Run

Executed inside `sjb-venue-hub/` after all code and test edits:

```sh
dart run melos run analyze
# Result:
# - flutter analyze --fatal-infos -> No issues found! (SUCCESS across all 9 packages:
#   api_client, auth, core, design_system, design_system_gallery,
#   dynamic_forms, media_kit, staff_console, venue_booking_app)
# - dart run packages/design_system/tool/check_tokens.dart ->
#   Token check passed: 0 violations outside design_system.

dart run melos run test
# Result: SUCCESS across all 9 packages (38 tests passed, 0 failed):
# - api_client: 4 passed
# - auth: 4 passed
# - core: 9 passed
# - design_system: 13 passed (including gallery golden captures into docs/design/gallery/)
# - design_system_gallery: 1 passed (Light/Dark, Text 1.5×, Motion Reduced, all 8 sections)
# - dynamic_forms: 3 passed
# - media_kit: 2 passed
# - staff_console: 1 passed
# - venue_booking_app: 1 passed

(cd packages/design_system/gallery && flutter build web --no-pub)
# Result: ✓ Built build/web (33.3s, Wasm dry run succeeded), all 6 font TTFs and decor WebPs verified in build/web/assets/packages/design_system/assets/.
```

## 5. Notes on Fixes & Design Alignment

1. **Dark-mode & `KpiTile` fixes**: Updated `AppPrimaryButton(inverted: true)`, `AddonRow`, calendar/timeline accents, and `StaffDataTable` icons for crisp contrast on `#0B1522` / `#132234` dark surfaces, and replaced `KpiTile`'s non-uniform border + `borderRadius` combination with a uniform border + clipped top brass rule (`Clip.antiAlias`) so dark and light renders never throw Flutter's uniform-border assertion.
2. **Large-text & reduced-motion accessibility**: Made `MonthCalendar`'s month header row and 7-column day grid adapt to `MediaQuery.textScalerOf(context)` (`Expanded` title + scaled `childAspectRatio` + `LayoutBuilder`/`FittedBox` circles) so `1.5×` text scaling renders with zero `RenderFlex` overflows across all 8 gallery sections; gated `KenBurns`, `Shimmer`, `TimelineProgress`, and `AppPullToRefreshIndicator` loop controllers on `MotionPreferences.disableLoops`; and updated `packages/design_system/gallery/test/widget_test.dart` to pump bounded frames across sections with continuous `CircularProgressIndicator` loading spinners.
3. **Bootstrap & FakeApi alignment**: Wired `AuthRefreshInterceptor` into both app bootstraps via `dioProvider` overrides, preserved controller state across rebuilds in `DynamicFormRenderer`/`DynamicFormBuilder`, and added `_idempotentBookings` caching plus canonical role permission grants (`super_admin`, `administration`, `principal`, `finance`, `venue_coordinator`) in `FakeApi`.
