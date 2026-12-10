import 'dart:io';
import 'dart:ui' as ui;

import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';
import 'package:venue_booking_app/features/booking_flow/booking_flow.dart';
import 'package:venue_booking_app/features/customise/customise.dart';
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

Future<void> _pumpSafe(WidgetTester tester, {int ticks = 14}) async {
  for (var i = 0; i < ticks; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

GoRouter _buildTestRouter({required String initialLocation}) {
  return GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(
        path: '/explore',
        builder: (_, __) => const Scaffold(body: Text('Explore stub')),
      ),
      GoRoute(
        path: '/venues/:slug',
        builder: (_, state) => Scaffold(
          body: Text('Venue ${state.pathParameters['slug']}'),
        ),
      ),
      ...buildA08Routes(),
    ],
  );
}

Widget _wrapRouterApp({
  required SharedPreferences prefs,
  required GoRouter router,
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
        child: MaterialApp.router(
          theme: AppTheme.light(isDesktop: viewport.width >= 1024),
          routerConfig: router,
        ),
      ),
    ),
  );
}

Future<void> _fillAndSubmitFourSteps(
  WidgetTester tester, {
  required String eventTitle,
  required bool isInstant,
}) async {
  await _pumpSafe(tester, ticks: 16);
  expect(find.text('Choose date and slot'), findsOneWidget);

  // Step 1 -> Step 2
  await tester.tap(find.text('Continue'));
  await _pumpSafe(tester);
  expect(find.text('Seating layout'), findsOneWidget);

  // Step 2 -> Step 3
  await tester.tap(find.text('Continue'));
  await _pumpSafe(tester);
  expect(find.text('Event details'), findsOneWidget);

  await tester.enterText(
    find.descendant(
      of: find.widgetWithText(AppTextField, 'Event title'),
      matching: find.byType(TextField),
    ),
    eventTitle,
  );
  await tester.enterText(
    find.descendant(
      of: find.widgetWithText(AppTextArea, 'Purpose and programme summary'),
      matching: find.byType(TextField),
    ),
    'Departmental seminar and academic workshop for students and faculty.',
  );
  await tester.scrollUntilVisible(
    find.widgetWithText(AppTextField, 'Billing / organisation name'),
    220,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.enterText(
    find.descendant(
      of: find.widgetWithText(AppTextField, 'Billing / organisation name'),
      matching: find.byType(TextField),
    ),
    'Rotary Club of Kengeri',
  );
  await _pumpSafe(tester);

  await tester.scrollUntilVisible(
    find.textContaining('venue rules and campus quiet hours'),
    220,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.tap(find.textContaining('venue rules and campus quiet hours'));
  await _pumpSafe(tester);
  await tester.scrollUntilVisible(
    find.textContaining('cancellation refund tiers'),
    220,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.tap(find.textContaining('cancellation refund tiers'));
  await _pumpSafe(tester);

  // Step 3 -> Step 4
  await tester.tap(find.text('Continue'));
  await _pumpSafe(tester, ticks: 16);

  final submitLabel = isInstant ? 'Pay now' : 'Submit request';
  await tester.scrollUntilVisible(
    find.text(submitLabel),
    220,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.tap(find.text(submitLabel));
  await _pumpSafe(tester, ticks: 18);
}

void main() {
  testWidgets(
      'E2E 1: request venue -> 4 steps -> confirmation -> visible as Pending in My Bookings',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.binding.setSurfaceSize(const Size(430, 932));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final router = _buildTestRouter(
      initialLocation: '/venues/main-auditorium/book',
    );
    await tester.pumpWidget(_wrapRouterApp(prefs: prefs, router: router));
    await _pumpSafe(tester);

    final ctx = tester.element(find.byType(BookingFlowPage));
    await ProviderScope.containerOf(ctx)
        .read(authControllerProvider.notifier)
        .signInWithGoogle();
    await _pumpSafe(tester);

    await _fillAndSubmitFourSteps(
      tester,
      eventTitle: 'E2E Request Symposium',
      isInstant: false,
    );

    expect(
      find.text('Your request has been sent to the administration office'),
      findsOneWidget,
    );

    // Navigate via CTA -> booking detail -> bookings list
    await tester.scrollUntilVisible(
      find.text('View booking'),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('View booking'));
    await _pumpSafe(tester, ticks: 16);
    expect(find.text('E2E Request Symposium'), findsWidgets);

    router.go(A08Routes.bookings);
    await _pumpSafe(tester, ticks: 16);
    await tester.tap(find.text('Pending'));
    await _pumpSafe(tester, ticks: 10);
    expect(find.text('E2E Request Symposium'), findsWidgets);
  });

  testWidgets(
      'E2E 2: instant venue -> 4 steps -> Pay now -> mock UPI checkout -> confirmed QR pass -> Bookings detail',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.binding.setSurfaceSize(const Size(430, 932));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final router = _buildTestRouter(
      initialLocation: '/venues/department-seminar-hall/book',
    );
    await tester.pumpWidget(_wrapRouterApp(prefs: prefs, router: router));
    await _pumpSafe(tester);

    final ctx = tester.element(find.byType(BookingFlowPage));
    await ProviderScope.containerOf(ctx)
        .read(authControllerProvider.notifier)
        .signInWithGoogle();
    await _pumpSafe(tester);

    await _fillAndSubmitFourSteps(
      tester,
      eventTitle: 'E2E Instant Tech Workshop',
      isInstant: true,
    );

    // Redirected cleanly to PaymentFlowPage
    expect(find.byType(PaymentFlowPage), findsOneWidget);
    await tester.scrollUntilVisible(
      find.textContaining('Pay ₹'),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.textContaining('Pay ₹'));
    await _pumpSafe(tester);

    // Complete UPI mock checkout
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

    // Confirmation + QR pass
    expect(find.text('Booking confirmed'), findsOneWidget);
    expect(find.byType(BookingPassQrCard), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('View booking details'),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('View booking details'));
    await _pumpSafe(tester, ticks: 16);

    expect(find.text('E2E Instant Tech Workshop'), findsWidgets);
    expect(find.byType(BookingPassQrCard), findsOneWidget);
  });

  testWidgets(
      'captures pixel-accurate Light & Dark PNG visual snapshots inside test/goldens/',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final key = GlobalKey();
    final goldenDir = Directory('test/goldens')..createSync(recursive: true);

    Future<void> capture({
      required String filename,
      required ThemeData theme,
      required Widget child,
    }) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(
        ProviderScope(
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
            preferences: const MotionPreferences(reduceMotion: true),
            child: MaterialApp(
              theme: theme,
              home: RepaintBoundary(
                key: key,
                child: Scaffold(body: child),
              ),
            ),
          ),
        ),
      );
      await _pumpSafe(tester, ticks: 20);

      await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        final file = File('${goldenDir.path}/$filename');
        await file.writeAsBytes(bytes!.buffer.asUint8List());
        expect(file.existsSync(), isTrue);
        expect(file.lengthSync(), greaterThan(3000));
      });
    }

    await capture(
      filename: 'payment_failure_light.png',
      theme: AppTheme.light(),
      child: PaymentFailureView(
        reason: 'Card issuer declined the transaction.',
        deadlineLabel: 'Pay within 23 h 45 min',
        onRetry: () {},
        onChooseAnotherMethod: () {},
      ),
    );

    await capture(
      filename: 'customise_dark.png',
      theme: AppTheme.dark(),
      child: CustomisePage(
        onOpenVenueBooking: (_, __) {},
      ),
    );

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
