import 'dart:convert';
import 'dart:io';

import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';
import 'package:venue_booking_app/features/payments/payments.dart';

class _DirectHttpOverrides extends HttpOverrides {}

BookingDetailDto _sampleBooking({
  String id = 'bk-test-1',
  BookingStatus status = BookingStatus.approved,
}) {
  final now = DateTime.now().toUtc();
  return BookingDetailDto(
    summary: BookingSummaryDto(
      id: id,
      referenceCode: 'VH-2026-9001',
      venueId: 'ven-1',
      venueName: 'Main Auditorium',
      eventName: 'Annual Tech Symposium',
      renterName: 'Renter Org',
      organisationName: 'SJB Org',
      startsAtUtc: now.add(const Duration(days: 7)),
      endsAtUtc: now.add(const Duration(days: 7, hours: 4)),
      attendees: 300,
      totalPayablePaise: 500000,
      status: status,
      needsPrincipal: false,
      createdAtUtc: now,
    ),
    purpose: 'Symposium',
    quote: const PriceQuoteDto(
      lines: <PriceQuoteLineDto>[],
      taxableSubtotalPaise: 400000,
      gstPaise: 0,
      depositPaise: 100000,
      totalPayablePaise: 500000,
      taxSummaryNote: 'No GST',
    ),
    checks: const <ApprovalCheckDto>[],
    events: const <BookingEventDto>[],
  );
}

void main() {
  group('P4 Idempotency-Key & Crash Recovery', () {
    test('PendingPaymentRecord backward-compatible JSON parse', () {
      const legacyJson = '''
      {
        "booking_id": "bk-1",
        "payment_id": "pay-1",
        "order_id": "order_1",
        "provider": "razorpay",
        "created_at_iso": "2026-12-12T10:00:00Z"
      }
      ''';
      final parsedLegacy = PendingPaymentRecord.tryDecode(legacyJson);
      expect(parsedLegacy, isNotNull);
      expect(parsedLegacy!.bookingId, 'bk-1');
      expect(parsedLegacy.orderId, 'order_1');
      expect(parsedLegacy.provider, CheckoutProviderKind.razorpay);
      expect(parsedLegacy.idempotencyKey, isNull);

      const current = PendingPaymentRecord(
        bookingId: 'bk-1',
        paymentId: 'pay-1',
        orderId: 'order_1',
        provider: CheckoutProviderKind.razorpay,
        createdAtIso: '2026-12-12T10:00:00Z',
        idempotencyKey: 'idem-abc-123',
      );
      final roundtrip = PendingPaymentRecord.tryDecode(current.encode());
      expect(roundtrip, isNotNull);
      expect(roundtrip!.idempotencyKey, 'idem-abc-123');
    });

    test(
        'createPaymentOrder sends Idempotency-Key in HTTP header and omits it from JSON body',
        () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);

      String? capturedHeader;
      Map<String, dynamic>? capturedBody;

      server.listen((HttpRequest req) async {
        capturedHeader = req.headers.value('Idempotency-Key');
        final rawBody = await utf8.decoder.bind(req).join();
        capturedBody =
            (jsonDecode(rawBody) as Map).cast<String, dynamic>();
        req.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.json
          ..write(
            jsonEncode({
              'payment_id': 'pay-live-1',
              'booking_id': 'bk-test-1',
              'status': 'created',
              'checkout': {
                'provider': 'razorpay',
                'order_id': 'order_rzp_live_1',
                'key_id': 'rzp_test_live123',
                'amount_paise': 500000,
                'currency': 'INR',
                'receipt': 'VH-2026-9001',
                'prefill': {
                  'name': 'Renter Org',
                  'email': 'renter@example.com',
                  'contact': '+919845012345',
                },
              },
            }),
          );
        await req.response.close();
      });

      final container = ProviderContainer(
        overrides: [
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

      final res = await HttpOverrides.runZoned(
        () => container.read(paymentsServiceProvider).createPaymentOrder(
              booking: _sampleBooking(),
              idempotencyKey: 'idem-header-uuid-42',
            ),
        createHttpClient: (SecurityContext? ctx) =>
            _DirectHttpOverrides().createHttpClient(ctx),
      );

      expect(res.isOk, isTrue);
      expect(capturedHeader, 'idem-header-uuid-42');
      expect(capturedBody, isNotNull);
      expect(capturedBody!['booking_id'], 'bk-test-1');
      expect(capturedBody!.containsKey('idempotency_key'), isFalse);
      expect(res.getOrNull!.provider, CheckoutProviderKind.razorpay);
      expect(res.getOrNull!.orderId, 'order_rzp_live_1');
    });

    test(
        'PaymentController reuses Idempotency-Key on retry and clears it on confirmation',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          apiConfigProvider.overrideWithValue(
            const ApiConfig(
              baseUrl: 'http://localhost:8080/api/v1',
              enableDebugLogs: false,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final ctrl = container.read(paymentControllerProvider.notifier);
      await ctrl.initialize('bk-004');
      final firstOrder = await ctrl.createOrder();
      expect(firstOrder, isNotNull);

      final stored1 = ctrl.readInterruptedPayment();
      expect(stored1, isNotNull);
      expect(stored1!.idempotencyKey, isNotNull);
      final firstKey = stored1.idempotencyKey!;

      // Simulate decline -> pending record and key must stay intact for retry.
      await ctrl.handleMockOutcome(MockCheckoutOutcome.failure);
      final storedAfterFail = ctrl.readInterruptedPayment();
      expect(storedAfterFail, isNotNull);
      expect(storedAfterFail!.idempotencyKey, firstKey);

      // Retry creates order reusing the exact same Idempotency-Key.
      ctrl.retryPayment();
      final secondOrder = await ctrl.createOrder();
      expect(secondOrder, isNotNull);
      final storedAfterRetry = ctrl.readInterruptedPayment();
      expect(storedAfterRetry!.idempotencyKey, firstKey);

      // Completing payment clears pending record.
      await ctrl.handleMockOutcome(MockCheckoutOutcome.upiSuccess);
      expect(ctrl.readInterruptedPayment(), isNull);
    });

    test(
        'Crash recovery checks GET /bookings/{id} and GET /payments/{payment_id}, resumes & clears when confirmed',
        () async {
      SharedPreferences.setMockInitialValues({
        kPendingPaymentKey: const PendingPaymentRecord(
          bookingId: 'bk-rec-1',
          paymentId: 'pay-rec-1',
          orderId: 'order_rec_1',
          provider: CheckoutProviderKind.razorpay,
          createdAtIso: '2026-12-12T10:00:00Z',
          idempotencyKey: 'idem-rec-1',
        ).encode(),
      });
      final prefs = await SharedPreferences.getInstance();

      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);

      var bookingPollCount = 0;
      var paymentStatusCalled = false;

      server.listen((HttpRequest req) async {
        if (req.uri.path == '/api/v1/bookings/bk-rec-1') {
          bookingPollCount += 1;
          final statusStr =
              bookingPollCount >= 2 ? 'confirmed' : 'payment_pending';
          req.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..write(
              jsonEncode({
                'id': 'bk-rec-1',
                'reference': 'VH-2026-9002',
                'venue_id': 'ven-1',
                'venue_name': 'Main Auditorium',
                'event_title': 'Recovery Event',
                'starts_at': '2026-12-20T04:00:00Z',
                'ends_at': '2026-12-20T08:00:00Z',
                'expected_attendees': 150,
                'status': statusStr,
                'total_paise': 500000,
                'created_at': '2026-12-12T10:00:00Z',
                'purpose': 'Symposium',
                'price_snapshot': {
                  'taxable_subtotal_paise': 400000,
                  'gst_paise': 0,
                  'deposit_paise': 100000,
                  'total_paise': 500000,
                },
              }),
            );
          await req.response.close();
          return;
        }
        if (req.uri.path == '/api/v1/payments/pay-rec-1') {
          paymentStatusCalled = true;
          req.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..write(
              jsonEncode({
                'id': 'pay-rec-1',
                'booking_id': 'bk-rec-1',
                'provider': 'razorpay',
                'razorpay_order_id': 'order_rec_1',
                'razorpay_payment_id': 'pay_rzp_rec_1',
                'amount_paise': 500000,
                'currency': 'INR',
                'status': 'captured',
                'method': 'upi',
                'receipt': 'VH-2026-9002',
                'captured_at': '2026-12-12T10:01:00Z',
                'created_at': '2026-12-12T10:00:00Z',
                'refunds': <Object>[],
              }),
            );
          await req.response.close();
          return;
        }
        req.response.statusCode = HttpStatus.notFound;
        await req.response.close();
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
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

      final ctrl = container.read(paymentControllerProvider.notifier);
      await HttpOverrides.runZoned(
        () => ctrl.initialize('bk-rec-1'),
        createHttpClient: (SecurityContext? ctx) =>
            _DirectHttpOverrides().createHttpClient(ctx),
      );

      expect(paymentStatusCalled, isTrue);
      expect(bookingPollCount, greaterThanOrEqualTo(2));
      expect(
        container.read(paymentControllerProvider).phase,
        PaymentFlowPhase.succeeded,
      );
      expect(ctrl.readInterruptedPayment(), isNull);
    });
  });
}
