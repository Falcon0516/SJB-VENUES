# A08 — Return Notes (Renter App Part 2)

## Scope & Ownership
Agent **A08** implemented the second half of App A (`apps/venue_booking_app`) strictly within its owned directories:
- `apps/venue_booking_app/lib/features/booking_flow/`
- `apps/venue_booking_app/lib/features/payments/`
- `apps/venue_booking_app/lib/features/bookings/`
- `apps/venue_booking_app/lib/features/customise/`
- `apps/venue_booking_app/lib/features/profile/`
- `apps/venue_booking_app/lib/features/notifications/`
- `apps/venue_booking_app/test/features/` (`booking_flow_test.dart`, `payments_bookings_test.dart`, `customise_profile_notifications_test.dart`, `a08_integration_and_goldens_test.dart`, plus PNG snapshot captures under `test/goldens/`)
- `apps/venue_booking_app/assets/` (all 49 A08 decor WebPs and portrait confirmation video copied verbatim from `_packs/A08_renter_app_part2/assets/`)

No files under `docs/contracts/`, `packages/`, `apps/staff_console/`, A07's `features/*`, `apps/venue_booking_app/pubspec.yaml`, or `apps/venue_booking_app/lib/router/app_router.dart` were modified.

## Implemented Features
1. **Booking Flow (`features/booking_flow/`)**
   - 4-step guided flow (`Slot`, `Add-ons`, `Details`, `Review`) with responsive 62/38 split layout on expanded widths and sticky compact footer bar.
   - `BookingDraft` persisted to `SharedPreferences` (`sjb.booking_draft.v1`) with IST-to-UTC conversion, 30-day window boundary checks (`disabledDateReason`), query/object prefill (`parseBookingFlowQueryPrefill`), and `needs_changes` edit/resubmit hydration (`loadForEdit`).
   - Step 1: `SlotStepView` with Hourly/Daily toggle, `SlotCalendarPicker`, sliding `DayTimelineSlotPicker`, debounced live `CountUp` INR quotes, and instant 15-minute slot hold countdown.
   - Step 2: `AddonsStepView` with 4 seating layouts (`Theatre`, `Classroom`, `Banquet`, `Boardroom`) adjusting usable seating guidance and stock-enforced `AddonRow` steppers.
   - Step 3: `DetailsStepView` with event metadata, private supporting-document upload slots with progress ring & thumbnail preview, MOD-36 GSTIN validation + billing state selector, Talk-to-Administration meeting slot reservations & callback requests, and mandatory policy acknowledgements.
   - Step 4: `ReviewStepView` with intra-state `CGST (9%) + SGST (9%)` vs inter-state `IGST (18%)` breakdown, untaxed refundable security deposit row, non-refundable tiers explanation, `SLOT_UNAVAILABLE` alternative slots & `PRICE_CHANGED` acknowledgement, idempotent UUID `Idempotency-Key` submission, and `BookingSubmittedPage` (`envelope_seal`, `DrawRule`, animated timeline).
2. **Payments (`features/payments/`)**
   - Server-verified `PaymentFlowPage` with approval-conditions acknowledgement gate, pending interrupted-payment resume (`sjb.pending_payment.v1`), `mock` / `razorpay` checkout adapters, `MockCheckoutSheet` outcomes (`upi_success`, `card_success`, `pending_then_success`, `failure`), webhook confirmation polling, animated `PaymentSuccessView` (`AnimatedCheck`, `CountUp`, rising `BookingPassQrCard`), and calm `PaymentFailureView` preserving hold deadlines.
3. **Bookings & Offline Pass (`features/bookings/`)**
   - `BookingsListPage` with `UpcomingEventCard`, 4 canonical tabs (`Upcoming`, `Pending`, `Past`, `Cancelled`), `List`/`Calendar` toggle (`BookingsCalendarView`), pagination, pull-to-refresh, and per-tab empty states.
   - `BookingDetailPage` backed by `BookingLocalOverlayNotifier` (`SharedPreferences` offline QR pass & detail cache) and reactive `ref.listen` controller updates (`BookingsListController`, `BookingDetailController`), offering animated vertical `TimelineProgress`, GST invoice preview (`InvoicePreviewDialog`), `.ics` calendar export (`buildBookingIcsContent`), `CancelBookingSheet` with live refund tiers preview, `RescheduleBookingSheet` with price-difference preview & 48h rule, post-event ratings/reviews, and `needs_changes` Edit & Resubmit handoff.
4. **Customise (`features/customise/`)**
   - `CustomisePage` & `CustomiserService` with shared `dynamicFormSchemaFromDto`, 5-section Guided dynamic form (`DynamicFormRenderer`) cached offline, Describe natural-language planner with 60 ms staggered editable `AppInputChip`s, ranked `CustomiseResultsView` featuring a navy `PlasterCard` `Best match` card + `MatchGauge`, missing-preference prompts, and direct `View and book` prefill handoff.
5. **Profile & Notifications (`features/profile/`, `features/notifications/`)**
   - `ProfilePage` with banner/avatar upload, live theme mode & reduce-motion toggles, dynamic `/forms/profile` extra fields, `ProfileEditSheet` with GSTIN validation, `Delete my account` consequence confirmation, `DocumentsVaultPage`, `PaymentsHistoryPage`, and `HelpAndPoliciesPage`.
   - `NotificationsPage` grouped by IST calendar days (`Today`, `Yesterday`, date), unread filter & `Mark all read`, deep links into bookings/payments, and `NotificationPreferencesPage` with channel toggles, IST quiet hours, and `/me/devices` registration.

## Verification Results
All verification checks ran inside `sjb-venue-hub` after the final edit:
- `cd apps/venue_booking_app && flutter analyze --fatal-infos`: **No issues found! (ran in 2.3s)**
- `cd apps/venue_booking_app && flutter test -r expanded`: **+38: All tests passed!** (`0 failed`, including all 21 A06/A07 tests and all 17 A08 unit/widget/E2E integration/snapshot tests across `booking_flow_test.dart`, `payments_bookings_test.dart`, `customise_profile_notifications_test.dart`, and `a08_integration_and_goldens_test.dart`, plus Light & Dark visual captures in `test/goldens/`).
- `dart run packages/design_system/tool/check_tokens.dart`: **Token check passed: 0 violations outside design_system.**

## Cross-Agent Integration Requests Logged in `docs/PROGRESS.md`
1. **Pubspec Assets (`apps/venue_booking_app/pubspec.yaml`)**: Add `assets/decor/banners/`, `assets/decor/events/`, `assets/decor/objects/`, and `assets/videos/confirmation_backdrop_portrait.mp4` under `flutter.assets:`.
2. **Router Wiring (`apps/venue_booking_app/lib/router/app_router.dart`)**: Replace A07's handoff placeholder widgets with A08 screens (`buildA08Routes()` exported from `package:venue_booking_app/features/booking_flow/booking_flow.dart`), and connect `unreadNotificationCountProvider` to `notificationsControllerProvider` unread state.
3. **Optional Backend Profile Endpoints**: Optional `GET/PATCH /me/profile` and renter private-document vault storage endpoints when replacing `SharedPreferences` local profile persistence in live mode.
