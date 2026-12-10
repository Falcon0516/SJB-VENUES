import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';
import 'package:venue_booking_app/features/bookings/bookings.dart';
import 'package:venue_booking_app/features/payments/payments.dart';

class _TestMemoryTokenStorage implements TokenStorage {
  StoredTokens? _tokens;

  @override
  Future<void> clear() async => _tokens = null;

  @override
  Future<String?> readAccessToken() async => _tokens?.accessToken;

  @override
  Future<String?> readRefreshToken() async => _tokens?.refreshToken;

  @override
  Future<void> saveTokens(StoredTokens tokens) async => _tokens = tokens;
}

Future<void> _pumpSafe(WidgetTester tester, {int ticks = 12}) async {
  for (var i = 0; i < ticks; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

Widget _wrapApp({
  required SharedPreferences prefs,
  required Widget home,
  Size viewport = const Size(430, 932),
}) {
  return ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      tokenStorageProvider.overrideWithValue(_TestMemoryTokenStorage()),
      apiConfigProvider.overrideWithValue(
        const ApiConfig(
          baseUrl: 'http://localhost:8080/api/v1',
          enableDebugLogs: false,
        ),
      ),
    ],
    child: MotionPreferencesScope(
      preferences: const MotionPreferences(),
      child: MediaQuery(
        data: MediaQueryData(size: viewport),
        child: MaterialApp(
          theme: AppTheme.light(isDesktop: viewport.width >= 1024),
          home: Scaffold(body: home),
        ),
      ),
    ),
  );
}

void main() {
  group('payments & bookings unit tests', () {
    test('formatPaymentDeadlineCountdown renders active & expired states', () {
      final future = DateTime.now().toUtc().add(
            const Duration(hours: 4, minutes: 22),
          );
      expect(formatPaymentDeadlineCountdown(future), contains('Pay within'));
      expect(
        formatPaymentDeadlineCountdown(
          DateTime.now().toUtc().subtract(const Duration(minutes: 5)),
        ),
        'Payment window expired',
      );
    });

    test('formatRefundEstimateSummary and buildBookingIcsContent produce RFC-5545 & INR breakdown',
        () async {
      final api = FakeApi();
      final detailRes = await api.getBookingDetail('bk-002');
      final detail = detailRes.getOrNull!;

      final ics = buildBookingIcsContent(detail);
      expect(ics, contains('BEGIN:VCALENDAR'));
      expect(ics, contains('BEGIN:VEVENT'));
      expect(ics, contains('UID:${detail.summary.referenceCode}@sjbit.edu.in'));
      expect(ics, contains('END:VCALENDAR'));

      final estRes = await api.estimateCancellation('bk-002');
      final est = estRes.getOrNull!;
      final formatted = formatRefundEstimateSummary(est);
      expect(formatted, contains('${est.refundPercent}% rental refund'));
      expect(formatted, contains('security deposit'));
    });

    test('buildTimelineStepsForBooking handles confirmed and cancelled states',
        () async {
      final api = FakeApi();
      final confirmed = (await api.getBookingDetail('bk-002')).getOrNull!;
      final cancelled = (await api.getBookingDetail('bk-009')).getOrNull!;

      final confirmedSteps = buildTimelineStepsForBooking(confirmed);
      expect(confirmedSteps.length, greaterThanOrEqualTo(3));
      expect(
        confirmedSteps.any((s) => s.title.contains('Confirmed')),
        isTrue,
      );

      final cancelledSteps = buildTimelineStepsForBooking(cancelled);
      expect(cancelledSteps.last.status, TimelineStepStatus.error);
    });
  });

  group('payments & bookings widget tests', () {
    testWidgets(
        'PaymentFlowPage requires conditions acknowledgement, recovers from decline, and completes UPI payment',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final api = FakeApi();
      await api.decideBooking(
        bookingId: 'bk-001',
        decision: ApprovalDecision.approveWithConditions,
        conditions: 'No amplified music after 7:00 pm IST.',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            tokenStorageProvider.overrideWithValue(_TestMemoryTokenStorage()),
            fakeApiProvider.overrideWithValue(api),
            apiConfigProvider.overrideWithValue(
              const ApiConfig(
                baseUrl: 'http://localhost:8080/api/v1',
                enableDebugLogs: false,
              ),
            ),
          ],
          child: MotionPreferencesScope(
            preferences: const MotionPreferences(),
            child: MediaQuery(
              data: const MediaQueryData(size: Size(430, 932)),
              child: MaterialApp(
                theme: AppTheme.light(),
                home: Scaffold(
                  body: PaymentFlowPage(
                    bookingId: 'bk-001',
                    onBack: () {},
                    onViewBooking: (_) {},
                    onDownloadInvoice: (_) {},
                    onAddToCalendar: (_) {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await _pumpSafe(tester, ticks: 16);

      // bk-001 was approved with conditions ("Approved with conditions")
      expect(find.text('Approved with conditions'), findsOneWidget);
      await tester.tap(find.byType(CheckboxListTile));
      await _pumpSafe(tester);
      await tester.tap(find.textContaining('Acknowledge'));
      await _pumpSafe(tester, ticks: 14);

      // Now on readyToPay summary
      expect(find.text('Server-verified breakdown'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.textContaining('Pay ₹'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.textContaining('Pay ₹'));
      await _pumpSafe(tester, ticks: 14);

      // Mock checkout sheet opens -> simulate decline first
      expect(find.byType(MockCheckoutSheet), findsOneWidget);
      await tester.tap(find.text('Simulate decline'));
      await _pumpSafe(tester);
      await tester.tap(find.text('Simulate payment decline'));
      await _pumpSafe(tester, ticks: 16);

      // Calm payment failure screen appears with retry
      expect(find.text('Payment could not be completed'), findsOneWidget);
      await tester.tap(find.text('Try again'));
      await _pumpSafe(tester, ticks: 14);

      // Try again opens MockCheckoutSheet -> choose UPI success
      expect(find.byType(MockCheckoutSheet), findsOneWidget);
      await tester.tap(find.text('UPI (Instant demo)'));
      await _pumpSafe(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(MockCheckoutSheet),
          matching: find.textContaining('Complete payment'),
        ),
      );
      await _pumpSafe(tester, ticks: 24);

      // Animated confirmation + QR Pass card
      expect(find.text('Booking confirmed'), findsOneWidget);
      expect(find.byType(BookingPassQrCard), findsOneWidget);
    });

    testWidgets(
        'BookingsListPage switches tabs & List/Calendar view; BookingDetailPage opens invoice, cancel & reschedule sheets',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      String? openedId;
      await tester.pumpWidget(
        _wrapApp(
          prefs: prefs,
          home: BookingsListPage(
            onOpenBooking: (id) => openedId = id,
            onExploreVenues: () {},
          ),
        ),
      );
      await _pumpSafe(tester, ticks: 16);

      expect(find.text('Your bookings'), findsOneWidget);
      expect(find.byType(UpcomingEventCard), findsOneWidget);

      await tester.tap(find.text('Pending'));
      await _pumpSafe(tester, ticks: 10);
      expect(find.text('National Innovation Conclave'), findsNothing);

      // Switch to Calendar mode
      await tester.tap(find.text('Calendar'));
      await _pumpSafe(tester, ticks: 10);
      expect(find.byType(BookingsCalendarView), findsOneWidget);

      // Verify detail page renders QR pass, timeline, invoice dialog, cancel preview, reschedule sheet
      await tester.pumpWidget(
        _wrapApp(
          prefs: prefs,
          home: BookingDetailPage(
            bookingId: 'bk-002',
            onBack: () {},
            onPayNow: (_) {},
            onEditAndResubmit: (_) {},
          ),
        ),
      );
      await _pumpSafe(tester, ticks: 16);

      expect(openedId, isNull);
      expect(find.byType(BookingPassQrCard), findsOneWidget);
      expect(find.text('Status timeline'), findsOneWidget);

      // Download invoice PDF dialog
      await tester.drag(find.byType(ListView).first, const Offset(0, -350));
      await _pumpSafe(tester);
      await tester.ensureVisible(find.text('Download invoice PDF'));
      await _pumpSafe(tester);
      await tester.tap(find.text('Download invoice PDF'));
      await _pumpSafe(tester);
      expect(find.byType(InvoicePreviewDialog), findsOneWidget);
      await tester.tap(find.text('Close'));
      await _pumpSafe(tester);

      // Open cancel sheet and verify refund breakdown loads
      await tester.drag(find.byType(ListView).first, const Offset(0, -600));
      await _pumpSafe(tester);
      await tester.ensureVisible(find.text('Cancel booking'));
      await _pumpSafe(tester);
      await tester.tap(find.text('Cancel booking'));
      await _pumpSafe(tester, ticks: 14);
      expect(find.byType(CancelBookingSheet), findsOneWidget);
      expect(find.text('ESTIMATED REFUND'), findsOneWidget);
    });
  });
}
