import 'dart:convert';
import 'dart:io';

import 'package:api_client/api_client.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';
import 'package:venue_booking_app/features/payments/payments.dart';

class _DirectHttpOverrides extends HttpOverrides {}

class _FakeRazorpayGateway implements RazorpayCheckoutGateway {
  _FakeRazorpayGateway(this.handler);

  final Future<RazorpayCheckoutResult> Function(RazorpayCheckoutRequest req)
      handler;
  final List<RazorpayCheckoutRequest> capturedRequests =
      <RazorpayCheckoutRequest>[];

  @override
  Future<RazorpayCheckoutResult> openCheckout(
    RazorpayCheckoutRequest request,
  ) async {
    capturedRequests.add(request);
    return handler(request);
  }
}

Map<String, dynamic> _bookingPayload(String status) => {
      'id': 'bk-gw-1',
      'reference': 'VH-2026-9100',
      'venue_id': 'ven-1',
      'venue_name': 'Main Auditorium',
      'event_title': 'Razorpay Gateway Test Event',
      'starts_at': '2026-12-22T04:00:00Z',
      'ends_at': '2026-12-22T08:00:00Z',
      'expected_attendees': 200,
      'status': status,
      'total_paise': 750000,
      'created_at': '2026-12-12T10:00:00Z',
      'purpose': 'Conference',
      'price_snapshot': {
        'taxable_subtotal_paise': 600000,
        'gst_paise': 50000,
        'deposit_paise': 100000,
        'total_paise': 750000,
      },
    };

Future<void> _pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  int maxTries = 40,
}) async {
  for (var i = 0; i < maxTries; i++) {
    await tester.pump(const Duration(microseconds: 30000));
    if (finder.evaluate().isNotEmpty) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(microseconds: 20000)),
    );
  }
  await tester.pump();
}

void main() {
  group('P5 Real Razorpay Checkout Gateway & State Machine', () {
    testWidgets(
        'success flow: opens gateway with server key/amount, verifies callback, polls, and shows Booking confirmed',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final server = (await tester.runAsync(
        () => HttpServer.bind(InternetAddress.loopbackIPv4, 0),
      ))!;

      var verifiedCalled = false;
      var bookingConfirmed = false;

      server.listen((HttpRequest req) async {
        req.response.persistentConnection = false;
        if (req.uri.path == '/api/v1/bookings/bk-gw-1') {
          req.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..write(
              jsonEncode(
                _bookingPayload(
                  bookingConfirmed ? 'confirmed' : 'payment_pending',
                ),
              ),
            );
          await req.response.close();
          return;
        }
        if (req.uri.path == '/api/v1/payments/orders') {
          req.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..write(
              jsonEncode({
                'payment_id': 'pay-gw-1',
                'booking_id': 'bk-gw-1',
                'status': 'created',
                'checkout': {
                  'provider': 'razorpay',
                  'order_id': 'order_rzp_gw_1',
                  'key_id': 'rzp_test_demo1234',
                  'amount_paise': 750000,
                  'currency': 'INR',
                  'receipt': 'VH-2026-9100',
                  'prefill': {
                    'name': 'Renter Org',
                    'email': 'renter@example.com',
                    'contact': '+919845012345',
                  },
                },
              }),
            );
          await req.response.close();
          return;
        }
        if (req.uri.path == '/api/v1/payments/verify') {
          verifiedCalled = true;
          bookingConfirmed = true;
          req.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..write(
              jsonEncode({
                'payment_id': 'pay-gw-1',
                'booking_id': 'bk-gw-1',
                'status': 'processing',
                'booking_status': 'payment_pending',
                'signature_verified': true,
              }),
            );
          await req.response.close();
          return;
        }
        req.response.statusCode = HttpStatus.notFound;
        await req.response.close();
      });

      final fakeGateway = _FakeRazorpayGateway(
        (req) async => RazorpayCheckoutSuccess(
          paymentId: 'pay_rzp_success_1',
          orderId: req.orderId,
          signature: 'sig_hmac_1',
        ),
      );

      try {
        await HttpOverrides.runZoned(
          () async {
            await tester.binding.setSurfaceSize(const Size(430, 932));
            addTearDown(() => tester.binding.setSurfaceSize(null));

            await tester.pumpWidget(
              ProviderScope(
                overrides: [
                  sharedPreferencesProvider.overrideWithValue(prefs),
                  razorpayCheckoutGatewayProvider.overrideWithValue(fakeGateway),
                  paymentPollingDelaysProvider
                      .overrideWithValue(const <Duration>[Duration.zero]),
                  apiConfigProvider.overrideWithValue(
                    ApiConfig(
                      baseUrl: 'http://127.0.0.1:${server.port}/api/v1',
                      useFakeApi: false,
                      enableDebugLogs: false,
                      maxRetries: 0,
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
                          bookingId: 'bk-gw-1',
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
            await _pumpUntilFound(tester, find.textContaining('Pay ₹'));

            await tester.scrollUntilVisible(
              find.textContaining('Pay ₹'),
              200,
              scrollable: find.byType(Scrollable).first,
            );
            await tester.tap(find.textContaining('Pay ₹'));
            await _pumpUntilFound(tester, find.text('Booking confirmed'));

            expect(fakeGateway.capturedRequests.length, 1);
            final req = fakeGateway.capturedRequests.single;
            expect(req.keyId, 'rzp_test_demo1234');
            expect(req.orderId, 'order_rzp_gw_1');
            expect(req.amountPaise, 750000);
            expect(req.themeColorHex, '#0F2238');
            expect(verifiedCalled, isTrue);
            expect(find.text('Booking confirmed'), findsOneWidget);
          },
          createHttpClient: (SecurityContext? ctx) =>
              _DirectHttpOverrides().createHttpClient(ctx),
        );
      } finally {
        await tester.runAsync(() => server.close(force: true));
        await tester.pump(const Duration(seconds: 4));
      }
    });

    testWidgets(
        'dismissed checkout preserves pending record, shows Test Mode + dismissed banner, and allows retry',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final server = (await tester.runAsync(
        () => HttpServer.bind(InternetAddress.loopbackIPv4, 0),
      ))!;

      // ignore: cascade_invocations
      server.listen((HttpRequest req) async {
        req.response.persistentConnection = false;
        if (req.uri.path == '/api/v1/bookings/bk-gw-1') {
          req.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..write(jsonEncode(_bookingPayload('payment_pending')));
          await req.response.close();
          return;
        }
        if (req.uri.path == '/api/v1/payments/orders') {
          req.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..write(
              jsonEncode({
                'payment_id': 'pay-gw-1',
                'booking_id': 'bk-gw-1',
                'status': 'created',
                'checkout': {
                  'provider': 'razorpay',
                  'order_id': 'order_rzp_gw_1',
                  'key_id': 'rzp_test_demo1234',
                  'amount_paise': 750000,
                  'currency': 'INR',
                  'receipt': 'VH-2026-9100',
                },
              }),
            );
          await req.response.close();
          return;
        }
        req.response.statusCode = HttpStatus.notFound;
        await req.response.close();
      });

      final fakeGateway = _FakeRazorpayGateway(
        (_) async => const RazorpayCheckoutDismissed(),
      );

      try {
        await HttpOverrides.runZoned(
          () async {
            await tester.binding.setSurfaceSize(const Size(430, 932));
            addTearDown(() => tester.binding.setSurfaceSize(null));

            await tester.pumpWidget(
              ProviderScope(
                overrides: [
                  sharedPreferencesProvider.overrideWithValue(prefs),
                  razorpayCheckoutGatewayProvider.overrideWithValue(fakeGateway),
                  apiConfigProvider.overrideWithValue(
                    ApiConfig(
                      baseUrl: 'http://127.0.0.1:${server.port}/api/v1',
                      useFakeApi: false,
                      enableDebugLogs: false,
                      maxRetries: 0,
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
                          bookingId: 'bk-gw-1',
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
            await _pumpUntilFound(tester, find.textContaining('Pay ₹'));

            await tester.scrollUntilVisible(
              find.textContaining('Pay ₹'),
              200,
              scrollable: find.byType(Scrollable).first,
            );
            await tester.tap(find.textContaining('Pay ₹'));
            await _pumpUntilFound(
              tester,
              find.text('Test Mode · No real money is charged'),
            );

            expect(
              find.text('Test Mode · No real money is charged'),
              findsOneWidget,
            );
            expect(
              find.textContaining('Checkout was closed before payment completed'),
              findsOneWidget,
            );
            expect(prefs.getString(kPendingPaymentKey), isNotNull);
          },
          createHttpClient: (SecurityContext? ctx) =>
              _DirectHttpOverrides().createHttpClient(ctx),
        );
      } finally {
        await tester.runAsync(() => server.close(force: true));
        await tester.pump(const Duration(seconds: 4));
      }
    });

    testWidgets(
        'failure + polling timeout -> pendingConfirmation (never shows failed when payment may have succeeded)',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final server = (await tester.runAsync(
        () => HttpServer.bind(InternetAddress.loopbackIPv4, 0),
      ))!;

      // ignore: cascade_invocations
      server.listen((HttpRequest req) async {
        req.response.persistentConnection = false;
        if (req.uri.path == '/api/v1/bookings/bk-gw-1') {
          req.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..write(jsonEncode(_bookingPayload('payment_pending')));
          await req.response.close();
          return;
        }
        if (req.uri.path == '/api/v1/payments/orders') {
          req.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..write(
              jsonEncode({
                'payment_id': 'pay-gw-1',
                'booking_id': 'bk-gw-1',
                'status': 'created',
                'checkout': {
                  'provider': 'razorpay',
                  'order_id': 'order_rzp_gw_1',
                  'key_id': 'rzp_' 'live_placeholder',
                  'amount_paise': 750000,
                  'currency': 'INR',
                  'receipt': 'VH-2026-9100',
                },
              }),
            );
          await req.response.close();
          return;
        }
        if (req.uri.path == '/api/v1/payments/verify') {
          req.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..write(
              jsonEncode({
                'payment_id': 'pay-gw-1',
                'booking_id': 'bk-gw-1',
                'status': 'processing',
                'booking_status': 'payment_pending',
                'signature_verified': true,
              }),
            );
          await req.response.close();
          return;
        }
        req.response.statusCode = HttpStatus.notFound;
        await req.response.close();
      });

      var attempt = 0;
      final fakeGateway = _FakeRazorpayGateway((req) async {
        attempt += 1;
        if (attempt == 1) {
          return const RazorpayCheckoutFailure(
            code: 1,
            userMessage: 'Card declined by issuer',
          );
        }
        return RazorpayCheckoutSuccess(
          paymentId: 'pay_rzp_ok_2',
          orderId: req.orderId,
          signature: 'sig_hmac_2',
        );
      });

      try {
        await HttpOverrides.runZoned(
          () async {
            await tester.binding.setSurfaceSize(const Size(430, 932));
            addTearDown(() => tester.binding.setSurfaceSize(null));

            await tester.pumpWidget(
              ProviderScope(
                overrides: [
                  sharedPreferencesProvider.overrideWithValue(prefs),
                  razorpayCheckoutGatewayProvider.overrideWithValue(fakeGateway),
                  paymentPollingDelaysProvider.overrideWithValue(
                    const <Duration>[Duration.zero, Duration.zero],
                  ),
                  apiConfigProvider.overrideWithValue(
                    ApiConfig(
                      baseUrl: 'http://127.0.0.1:${server.port}/api/v1',
                      useFakeApi: false,
                      enableDebugLogs: false,
                      maxRetries: 0,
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
                          bookingId: 'bk-gw-1',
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
            await _pumpUntilFound(tester, find.textContaining('Pay ₹'));

            await tester.scrollUntilVisible(
              find.textContaining('Pay ₹'),
              200,
              scrollable: find.byType(Scrollable).first,
            );
            await tester.tap(find.textContaining('Pay ₹'));
            await _pumpUntilFound(tester, find.text('Card declined by issuer'));

            expect(find.text('Card declined by issuer'), findsOneWidget);
            expect(prefs.getString(kPendingPaymentKey), isNotNull);

            await tester.tap(find.text('Try again'));
            await _pumpUntilFound(tester, find.text('Confirmation in progress'));

            expect(find.text('Confirmation in progress'), findsOneWidget);
            expect(
              find.text(
                "Payment received. We're confirming your booking. You'll be notified.",
              ),
              findsOneWidget,
            );
            expect(
              find.text('Test Mode · No real money is charged'),
              findsNothing,
            );
            expect(prefs.getString(kPendingPaymentKey), isNotNull);
          },
          createHttpClient: (SecurityContext? ctx) =>
              _DirectHttpOverrides().createHttpClient(ctx),
        );
      } finally {
        await tester.runAsync(() => server.close(force: true));
        await tester.pump(const Duration(seconds: 4));
      }
    });

    test('pollConfirmationWithBackoff uses injected delays and stops on confirm',
        () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);

      var hits = 0;
      server.listen((HttpRequest req) async {
        hits += 1;
        req.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.json
          ..write(
            jsonEncode(
              _bookingPayload(hits >= 3 ? 'confirmed' : 'payment_pending'),
            ),
          );
        await req.response.close();
      });

      final container = ProviderContainer(
        overrides: [
          paymentPollingDelaysProvider.overrideWithValue(
            const <Duration>[
              Duration(microseconds: 5000),
              Duration(microseconds: 5000),
              Duration(microseconds: 5000),
            ],
          ),
          apiConfigProvider.overrideWithValue(
            ApiConfig(
              baseUrl: 'http://127.0.0.1:${server.port}/api/v1',
              useFakeApi: false,
              enableDebugLogs: false,
              maxRetries: 0,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final outcome = await HttpOverrides.runZoned(
        () => container
            .read(paymentsServiceProvider)
            .pollConfirmationWithBackoff('bk-gw-1'),
        createHttpClient: (SecurityContext? ctx) =>
            _DirectHttpOverrides().createHttpClient(ctx),
      );

      expect(outcome, isA<PollConfirmedBooking>());
      expect(hits, 3);
    });
  });
}
