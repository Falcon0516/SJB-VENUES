import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';
import 'package:venue_booking_app/features/booking_flow/booking_flow.dart';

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

Future<void> _pumpSettleSafe(WidgetTester tester, {int ticks = 12}) async {
  for (var i = 0; i < ticks; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

Future<ProviderContainer> _createBookingContainer(
  SharedPreferences prefs,
) async {
  final container = ProviderContainer(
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
  );
  await container.read(authControllerProvider.notifier).signInWithGoogle();
  return container;
}

Widget _wrapBookingApp({
  required SharedPreferences prefs,
  required Widget home,
  Size viewport = const Size(412, 915),
  double textScale = 1,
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
        data: MediaQueryData(
          size: viewport,
          textScaler: TextScaler.linear(textScale),
        ),
        child: MaterialApp(
          theme: AppTheme.light(isDesktop: viewport.width >= 1024),
          home: home,
        ),
      ),
    ),
  );
}

void main() {
  group('booking_flow unit tests', () {
    test('worked quote GST split uses CGST 9% + SGST 9% for Karnataka and IGST 18% inter-state',
        () async {
      final api = FakeApi();
      // Worked example date: Saturday 14 Feb 2026, 09:00-15:00 IST -> 03:30-09:30 UTC
      final res = await api.quote(
        PriceQuoteRequestDto(
          venueId: 'ven-main-auditorium',
          renterCategory: RenterCategory.externalOrganisation,
          startsAtUtc: DateTime.utc(2026, 2, 14, 3, 30),
          endsAtUtc: DateTime.utc(2026, 2, 14, 9, 30),
          addonQuantities: const {'addon-chairs': 25},
        ),
      );

      final quote = res.getOrNull!;
      expect(quote.taxableSubtotalPaise, 3712500);
      expect(quote.gstPaise, 668300);
      expect(quote.depositPaise, 500000);
      expect(quote.totalPayablePaise, 4880800);

      final intraLines = buildPriceBreakdownLines(quote, isIntraState: true);
      expect(
        intraLines.where((l) => l.label == 'CGST (9%)').single.amountPaise,
        334150,
      );
      expect(
        intraLines.where((l) => l.label == 'SGST (9%)').single.amountPaise,
        334150,
      );

      final interLines = buildPriceBreakdownLines(quote, isIntraState: false);
      expect(
        interLines.where((l) => l.label == 'IGST (18%)').single.amountPaise,
        668300,
      );
    });

    test('BookingDraft serializes and persists across ProviderContainer restarts',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final c1 = await _createBookingContainer(prefs);
      final ctrl1 = c1.read(bookingDraftControllerProvider.notifier);
      await ctrl1.initializeForSlug('main-auditorium');
      ctrl1
        ..setLayout(SeatingLayout.classroom)
        ..setAddonQuantity('addon-chairs', 25)
        ..updateDetails(
          eventName: 'Annual Symposium 2026',
          attendees: 320,
          purpose: 'Inter-collegiate academic conference with keynote speakers.',
          billingGstin: '29ABCDE1234F1Z5',
          billingStateCode: '29',
          acceptedTerms: true,
          acceptedCancellationPolicy: true,
        );

      final userId = c1.read(authControllerProvider).user?.id;
      await Future<void>.delayed(const Duration(milliseconds: 50));
      c1.dispose();

      final restoredRaw = prefs.getString(bookingDraftStorageKeyForUser(userId));
      expect(restoredRaw, isNotNull);
      final decoded = BookingDraft.tryDecode(restoredRaw);
      expect(decoded, isNotNull);
      expect(decoded!.venueSlug, 'main-auditorium');
      expect(decoded.layout, SeatingLayout.classroom);
      expect(decoded.addonQuantities['addon-chairs'], 25);
      expect(decoded.billingGstin, '29ABCDE1234F1Z5');
      expect(decoded.acceptedTerms, isTrue);
    });

    test('parseBookingFlowQueryPrefill and disabledDateReason obey 30-day window',
        () async {
      final prefill = parseBookingFlowQueryPrefill(
        slug: 'department-seminar-hall',
        date: '2026-06-12',
        startHour: '10',
        endHour: '14',
        addons: 'addon-chairs:20,addon-wireless-mic:2',
      );
      expect(prefill, isNotNull);
      expect(toIstWallClock(prefill!.startsAtUtc!).hour, 10);
      expect(toIstWallClock(prefill.endsAtUtc!).hour, 14);
      expect(prefill.addonQuantities['addon-chairs'], 20);
      expect(prefill.addonQuantities['addon-wireless-mic'], 2);

      final container = await _createBookingContainer(
        await SharedPreferences.getInstance(),
      );
      addTearDown(container.dispose);
      final ctrl = container.read(bookingDraftControllerProvider.notifier);
      await ctrl.initializeForSlug('main-auditorium');

      final nowIst = toIstWallClock(DateTime.now().toUtc());
      final past = nowIst.subtract(const Duration(days: 2));
      final beyond30 = nowIst.add(const Duration(days: 36));
      expect(ctrl.disabledDateReason(past), contains('Past dates'));
      expect(
        ctrl.disabledDateReason(beyond30),
        contains('Beyond the 30-day booking window'),
      );
    });
  });

  group('booking_flow widget tests', () {
    testWidgets(
        '4-step request booking flow completes cleanly and lands on confirmation screen',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _wrapBookingApp(
          prefs: prefs,
          viewport: const Size(430, 932),
          home: Builder(
            builder: (context) {
              return BookingFlowPage(
                venueSlug: 'main-auditorium',
                onBack: () {},
                onOpenPayment: (_) {},
                onViewBooking: (_) {},
                onBackToExplore: () {},
              );
            },
          ),
        ),
      );
      await _pumpSettleSafe(tester, ticks: 16);

      final element = tester.element(find.byType(BookingFlowPage));
      final container = ProviderScope.containerOf(element);
      await container.read(authControllerProvider.notifier).signInWithGoogle();
      await _pumpSettleSafe(tester);

      // Step 1 visible: Slot step + Hourly/Daily segmented control
      expect(find.text('Choose date and slot'), findsOneWidget);
      expect(find.byType(SlotCalendarPicker), findsOneWidget);

      // Next -> Step 2 (Add-ons & Seating layout)
      await tester.tap(find.text('Continue'));
      await _pumpSettleSafe(tester);
      expect(find.text('Seating layout'), findsOneWidget);
      expect(find.text('Classroom'), findsOneWidget);
      await tester.tap(find.text('Classroom'));
      await _pumpSettleSafe(tester);

      // Next -> Step 3 (Event details, documents, GST billing, Talk to admin, policies)
      await tester.tap(find.text('Continue'));
      await _pumpSettleSafe(tester);
      expect(find.text('Event details'), findsOneWidget);
      expect(find.text('Talk to administration (optional)'), findsOneWidget);

      await tester.enterText(
        find.descendant(
          of: find.widgetWithText(AppTextField, 'Event title'),
          matching: find.byType(TextField),
        ),
        'SJB Annual Architecture Symposium',
      );
      await tester.enterText(
        find.descendant(
          of: find.widgetWithText(
            AppTextArea,
            'Purpose and programme summary',
          ),
          matching: find.byType(TextField),
        ),
        'Inter-departmental symposium with keynote speakers and student demos.',
      );
      await tester.scrollUntilVisible(
        find.widgetWithText(AppTextField, 'Billing / organisation name'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(
        find.descendant(
          of: find.widgetWithText(
            AppTextField,
            'Billing / organisation name',
          ),
          matching: find.byType(TextField),
        ),
        'Rotary Club of Kengeri',
      );
      await _pumpSettleSafe(tester);

      // Scroll down to accept policies & continue to Step 4
      await tester.scrollUntilVisible(
        find.textContaining('venue rules and campus quiet hours'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.textContaining('venue rules and campus quiet hours'));
      await _pumpSettleSafe(tester);
      await tester.scrollUntilVisible(
        find.textContaining('cancellation refund tiers'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.textContaining('cancellation refund tiers'));
      await _pumpSettleSafe(tester);

      await tester.tap(find.text('Continue'));
      await _pumpSettleSafe(tester, ticks: 16);

      // Step 4: Review price breakdown + GST split + deposit + Submit request
      expect(find.text('Price breakdown'), findsOneWidget);
      expect(find.text('CGST (9%)'), findsOneWidget);
      expect(find.text('SGST (9%)'), findsOneWidget);
      expect(find.text('Submit request'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Submit request'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Submit request'));
      await _pumpSettleSafe(tester, ticks: 18);

      // Lands cleanly on BookingSubmittedPage
      expect(
        find.text('Your request has been sent to the administration office'),
        findsOneWidget,
      );
    });

    testWidgets(
        'renders cleanly on expanded 1280x900 layout and 2.0x text scale without overflow',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _wrapBookingApp(
          prefs: prefs,
          viewport: const Size(1280, 900),
          textScale: 2,
          home: BookingFlowPage(
            venueSlug: 'department-seminar-hall',
            onBack: () {},
            onOpenPayment: (_) {},
            onViewBooking: (_) {},
            onBackToExplore: () {},
          ),
        ),
      );
      await _pumpSettleSafe(tester, ticks: 16);

      expect(find.text('Choose date and slot'), findsOneWidget);
      expect(find.text('Hold slot'), findsOneWidget);
    });
  });
}
