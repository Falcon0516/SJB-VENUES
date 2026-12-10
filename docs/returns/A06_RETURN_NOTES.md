# A06 — Flutter Foundation, Design System & Core Packages Return Notes

## 1. Completion Status

- **Complete**:
  - **Monorepo & Guardrails (`melos.yaml`, `pubspec.yaml`, `analysis_options.yaml`, `packages/design_system/tool/check_tokens.dart`)**:
    - Configured Melos workspace across all 9 Dart/Flutter packages (`core`, `design_system`, `design_system_gallery`, `auth`, `api_client`, `dynamic_forms`, `media_kit`, `venue_booking_app`, `staff_console`) with `very_good_analysis` + `--fatal-infos` and `check_tokens.dart` enforcing zero hardcoded colors or runtime font fetches outside `design_system`.
  - **Curated & Generated Assets (`packages/design_system/assets/`, `packages/design_system/tool/`)**:
    - Bundled all `48` `.webp` assets from `_packs/A06_flutter_design_system/assets/` into `packages/design_system/assets/` (`38` under `decor/{surfaces,patterns,overlays}` and `10` under `brand/`), plus `splash/splash_preview.webp` (`49` `.webp` files total), `6` local fonts (`Fraunces-Variable.ttf`, `Inter-{Regular,Medium,SemiBold,Bold,Italic}.ttf`), `155` custom Lucide SVGs in `icons/`, `5` brand SVGs in `brand/` (`logo_mark_staff.svg`), and `splash/{splash_landscape.mp4,splash_portrait.mp4,splash_preview.webp}`.
  - **Core Package (`packages/core/`)**:
    - Implemented `Result`, `AppFailure`, INR paise/words formatting, IST date/duration helpers, validators, `AppEnv`, and canonical contract enums including `DepositMode` (`fixed('fixed')`, `percentOfRental('percent_of_rental')`, `perVenue('per_venue')`) in `packages/core/lib/src/enums.dart`.
  - **Design System & Gallery (`packages/design_system/`, `packages/design_system/gallery/`, `docs/design/`)**:
    - Implemented light/dark tokens (`AppColors`, `AppTypography`, `AppSpacing`, `AppRadii`, `AppElevation`, `AppMotion`, `MotionPreferences`), `BrandMark` (incl. `BrandMarkVariant.staff`), `BrandWordmark`, `AppIcons` + `AppIcon` (`155` icons), `AdaptiveScaffold`, `ResponsiveGrid`, `MasterDetail`, full component suite (`ArchClipper`, `ArchFrame`, `KpiTile` with `CountUp` `numericValue`, `BookingPassQrCard`, `AppChartTheme`, `MonthCalendar`), and `MotionPreferences.disableLoops` gating.
    - Resolved A07/A10 Phase 3 overflow requests: wrapped `StatusPill`'s `Text(label)` (`chips.dart`) in `Flexible`; added `textScale`-responsive overflow protection in `_RenterDesktopTopBar` (`adaptive_scaffold.dart`) and `StickyPriceBar` (`navigation.dart`) while preserving `1.0×` goldens pixel-for-pixel; and converted `ApprovalCardSkeleton`'s action skeleton row (`states_skeletons.dart`) to `Wrap`.
    - Delivered the 8-section interactive gallery, 4 golden captures (`docs/design/gallery/{light,dark}_{expanded,compact}.png`), `docs/design/copy_deck.md`, and `docs/design/motion_performance.md`.
  - **Live HTTP Repositories, FakeApi & Core Packages (`packages/{auth,api_client,dynamic_forms,media_kit}/`, `apps/*/lib/bootstrap/`)**:
    - Implemented all 10 live `Dio`-backed HTTP repositories matching FastAPI `/api/v1` schemas (`HttpAuthRepository` in `packages/api_client/lib/src/http/http_auth_repository.dart`, plus `HttpSettingsRepository`, `HttpVenuesRepository`, `HttpAvailabilityRepository`, `HttpPricingRepository`, `HttpBookingsRepository`, `HttpCustomiserRepository`, `HttpFormsRepository`, `HttpStaffRepository`, `HttpMediaRepository` in `packages/api_client/lib/src/http/http_repositories.dart` and shared mappers/`resolveV1Path` in `http_common.dart`).
    - `HttpAuthRepository` uses an isolated `_authDio` (plus lazy `readAppDio` fallback) and never watches `dioProvider` synchronously, preventing circular Riverpod dependencies with `app_bootstrap.dart`'s `AuthRefreshInterceptor`. `signInWithDevProvider` exchanges `/auth/dev/firebase-token` -> `/auth/firebase`; `loginStaff` posts `/staff/auth/login`; `verifyStaffTwoFactor` posts `/staff/auth/2fa/verify` and caches `_lastAccessToken` so immediate `fetchStaffMe` (`GET /staff/me`) attaches `Authorization: Bearer <token>`.
    - Added `_V1PathDeduplicationInterceptor` in `DioFactory.create` (`packages/api_client/lib/src/config/api_config.dart`) so `/api/v1/...` paths work cleanly both with default `API_BASE_URL=http://localhost:8000/api/v1` and root URLs (`http://localhost:8000`) as well as `/healthz` & `/readyz`.
    - Wired all 10 repository providers in `packages/api_client/lib/src/providers/api_providers.dart` to return `fakeApiProvider` when `apiConfigProvider.useFakeApi` is `true` and live `Http*Repository` instances when `false`.
    - Updated `FakeApi.signInWithDevProvider` (`packages/api_client/lib/src/fake/fake_api.dart`) to support `renter.org@example.com` across `google`/`firebase_google`/`email` provider values, and exported `SjbApiClient` (`hide KpiTile`, avoiding collision with `design_system`'s `KpiTile` widget) + HTTP repository classes from `packages/api_client/lib/api_client.dart`.
    - Completed stateful `DynamicFormRenderer`/`DynamicFormBuilder`, `BlurHashDecoder`/`PresignedUploadService`, and `AuthRefreshInterceptor` + `AppAsyncView`/`StaffAsyncView` app bootstraps.
- **Partial**: None within A06-owned paths.
- **Blocked**: None.

## 2. Contract Changes

No changes were made to `docs/contracts/*.md`. Added canonical `DepositMode` (`fixed`, `percent_of_rental`, `per_venue`) to `packages/core/lib/src/enums.dart` matching `docs/contracts/enums.md` §4 verbatim.

## 3. Requests for Other Agents

- **A10 / Integrator (`apps/staff_console/lib/features/super_admin/domain/super_admin_models.dart`)**:
  - Remove the duplicate local `enum DepositMode` definition (lines `5–17`) now that canonical `DepositMode` is exported by `packages/core/lib/src/enums.dart`. Until removed, `apps/staff_console` fails `flutter analyze` with 11 `ambiguous_import` errors in `super_admin_repository.dart` and `deposit_policy_screen.dart`.
- **A05 (`packages/api_client/lib/src/generated/models.g.dart`)**:
  - OpenAPI `StrEnum` `$ref` fields (`Map<String, dynamic>` -> `String`) requested by A10 remain outside `Http*Repository` changes (our handwritten mappers in `http_common.dart` already deserialize backend enums safely regardless).

## 4. Verification Commands Run

Executed inside `sjb-venue-hub/` after the final code edit:

```sh
dart run melos exec -c 1 --ignore="venue_booking_app" --ignore="staff_console" -- "flutter analyze --fatal-infos && flutter test"
# Result: SUCCESS across all 7 workspace packages (42 tests passed, 0 failed, 0 analyzer issues):
# - api_client: No issues found! 9 passed (4 FakeApi + 5 live HTTP adapter / provider / path tests)
# - auth: No issues found! 4 passed
# - core: No issues found! 9 passed
# - design_system: No issues found! 14 passed (incl. 4 gallery goldens & 2.0x text-scale overflow tests)
# - design_system_gallery: No issues found! 1 passed
# - dynamic_forms: No issues found! 3 passed
# - media_kit: No issues found! 2 passed

dart run packages/design_system/tool/check_tokens.dart
# Result: Token check passed: 0 violations outside design_system.

(cd apps/venue_booking_app && flutter analyze --fatal-infos lib && flutter test)
# Result: No issues found! (lib); 38 passed, 0 failed (incl. all 5 A07 goldens and A08 E2E/widget tests).

(cd apps/staff_console && flutter analyze lib)
# Result: 11 issues found, exclusively DepositMode ambiguous_import between core/enums.dart and A10's super_admin_models.dart.
```

Earlier web bundle check (gallery):
```sh
(cd packages/design_system/gallery && flutter build web --no-pub)
# Result: ✓ Built build/web (all 6 font TTFs and decor WebPs bundled).
```
