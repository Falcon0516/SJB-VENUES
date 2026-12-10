# A07 Return Notes — Renter App (Part 1 + Final Integration & APK Readiness)

## Status Summary
- **Agent**: A07 (`renter_app_part1`)
- **Status**: Complete — A07 part-1 features, pubspec asset & `video_player` wiring, full A08 route integration (`buildA08Routes()`), canonical seeded demo account wiring, Android manifest/Gradle APK readiness, full package static analysis, full 38-test suite (A07 + A08), and Android release APK build all pass.

## What Is Complete
1. **Bundled Assets & `pubspec.yaml` (`apps/venue_booking_app/assets/`, `apps/venue_booking_app/pubspec.yaml`)**
   - Copied all 35 A07 media assets verbatim into `assets/hero/` (8), `assets/categories/` (12), `assets/decor/onboarding/` (6), and `assets/videos/` (9).
   - Added `video_player: ^2.9.2` (resolved cleanly to workspace-pinned `2.14.1`) and declared all 7 A07 & A08 asset folders under `flutter.assets:`:
     - `assets/hero/`, `assets/categories/`, `assets/decor/onboarding/`, `assets/decor/banners/`, `assets/decor/events/`, `assets/decor/objects/`, `assets/videos/`.
   - `AppBundledImage` resolves the newly declared bundled WebP hero/category/onboarding artwork directly via `AssetManifest`.
2. **Unified App Shell & A08 Route Wiring (`apps/venue_booking_app/lib/app.dart`, `lib/router/app_router.dart`)**
   - `VenueBookingApp` wired to `AppTheme.light/dark`, `AppLocalizations`, `MotionPreferencesScope`, and `renterRouterProvider` (`initialLocation: '/splash'`).
   - Replaced all temporary A07 handoff placeholders (`_BookingHandoffPage`, `_SectionHandoffPage`, `_ProfileHandoffPage`) in `lib/router/app_router.dart` with `...buildA08Routes()` from `package:venue_booking_app/features/booking_flow/booking_flow.dart`.
   - Protected `/bookings`, `/payments`, `/profile`, and `/notifications` via `AuthRouteGuards.requiresAuth`, preserved `sanitizeAuthReturnRoute`, and kept compact `FloatingNavPill` hidden on `/venues/`, `/payments/`, `/notifications`, `/profile/`, and `/help` via `ListenableBuilder` tracking `currentConfiguration.last.matchedLocation`.
   - Synced `unreadNotificationCountProvider` in `lib/features/explore/presentation/explore_providers.dart` with A08's `notificationsControllerProvider` when signed in so both the desktop top bar bell and `_ExploreNavyHeader` bell stay live.
3. **Splash, Intro, Auth & Policies (`lib/features/{splash,intro,auth}/`)**
   - `SplashPage` (`SplashSequence` Method A keyframe sequence, 0.8 s `Skip` reveal, reduce-motion bypass, `SharedPreferences` flags), `IntroPage` (`01 Explore`, `02 Customise`, `03 Book` with `KenBurns` and `StaggeredList`), and all auth routes (`/login`, `/login/phone`, `/login/email`, `/otp`, `/set-password`, `/onboarding/profile`, `/policies/:key`).
   - Updated `RenterAuthController.signInDemoAccount()` in `lib/features/auth/data/renter_auth_repository.dart` to use the canonical seeded renter account (`'renter.org@example.com'`, matching `AuthController.signInWithGoogle` default) so local demo sign-in aligns across both `FakeApi` and Postgres-seeded backend.
4. **Explore & Venue Detail (`lib/features/{explore,venues}/`)**
   - Explore navy greeting header (`exploreClockProvider` injectable `AppClock` for deterministic greeting tests), debounced search + recent searches, `CategoryChip` bar, dismissible CMS banner, `UpcomingEventCard`, `PhotoBleedCard` hero, `ResponsiveGrid` with `ParallaxImage`, optimistic favourites, compact bottom sheet / expanded drawer filters, URL query param sync, offline `SharedPreferences` cache, and loading/empty/error states.
   - Venue Detail compact arch-reveal hero (`ArchFrame`), overlapping sheet, `_StickyTabsDelegate` docked cleanly below the collapsed top bar, 5 tabs (`Overview`, `Facilities`, `Add-ons`, `Rules`, `Reviews`), live `StickyPriceBar`, expanded 62/38 split (`HeroGallery`, `MonthCalendar`, `DayTimelineSlotPicker`, `PriceBreakdown`), `AddonRow` (`QuantityFlipStepper`), `FullScreenGalleryViewer`, and offline detail fallback.
5. **Android Manifest & Release APK Build (`apps/venue_booking_app/android/`)**
   - Updated `android/app/src/main/AndroidManifest.xml` with `<uses-permission android:name="android.permission.INTERNET"/>`, `android:label="SJB Venue Hub"`, and `android:usesCleartextTraffic="true"` on `<application>` so a physical Android phone can reach `http://localhost:8000/api/v1` and `http://localhost:9000` over `adb reverse`.
   - Updated `android/build.gradle.kts` (`LibraryAndroidComponentsExtension.finalizeDsl` forcing library subproject `compileSdk >= 36`) so `file_picker` (`compileSdk 34` upstream) passes `:file_picker:checkReleaseAarMetadata` cleanly against `flutter_plugin_android_lifecycle` (`compileSdk 36`).
6. **Tests & Goldens (`apps/venue_booking_app/test/`)**
   - `flutter_test_config.dart` loads bundled `Fraunces` & `Inter` fonts from `packages/design_system/assets/fonts/`.
   - Updated `test/explore_test.dart` golden scenarios to pin `exploreClockProvider` with `FixedAppClock(DateTime.utc(2026, 12, 10, 5, 30))` so time-of-day greeting stays deterministic in any timezone/hour.
   - Updated `test/integration_flow_test.dart` step 7 to assert the live A08 `BookingFlowPage` handoff (`'Book Main Auditorium'`, `'Step 1 of 4'` -> `'Step 2 of 4'` with prefilled `'Extra banquet chairs'` qty `1`).

## Notes & Decisions
- `SplashPage` continues to use Method A (`SplashSequence` keyframe sequence) even with `video_player: ^2.9.2` added to `pubspec.yaml` and `assets/videos/` bundled, ensuring zero `MissingPluginException` flakiness on headless widget tests while keeping all MP4 splash/ambient assets packaged in the APK.
- `android/build.gradle.kts` enforces `compileSdk >= 36` on `com.android.library` subprojects because Flutter 3.47.7's `flutter_plugin_android_lifecycle` requires `compileSdk 36` whereas `file_picker` 8.3.7 defaults to `34`.
- Per orchestrator instruction, `docs/PROGRESS.md` was left untouched during this final integration pass so concurrent agents do not race.

## Contract Changes
- None.

## Verification Commands & Observed Results
Run after final code, test, manifest, Gradle, and pubspec edits:

```sh
# 1. Design-system token check across workspace
cd sjb-venue-hub && dart run packages/design_system/tool/check_tokens.dart
# Observed: Token check passed: 0 violations outside design_system.

# 2. Full package static analysis
cd sjb-venue-hub/apps/venue_booking_app && flutter analyze --fatal-infos
# Observed: Analyzing venue_booking_app... No issues found! (ran in 2.7s)

# 3. Full unified app test suite (A07 + A08 unit, widget, golden, and integration tests)
cd sjb-venue-hub/apps/venue_booking_app && flutter test --no-pub -j 1
# Observed: 00:32 +38: All tests passed!

# 4. Android release APK build pointed at local backend via adb reverse
cd sjb-venue-hub/apps/venue_booking_app && \
flutter build apk --release --no-pub \
  --dart-define=USE_FAKE_API=false \
  --dart-define=API_BASE_URL=http://localhost:8000/api/v1 \
  --dart-define=ENV=local \
  --dart-define=AUTH_MODE=dev
# Observed: Built build/app/outputs/flutter-apk/app-release.apk (90.0MB; ls -lh: 86M)
```
