import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:venue_booking_app/features/bookings/data/booking_local_overlay.dart';
import 'package:venue_booking_app/features/payments/models/payment_models.dart';

final paymentsServiceProvider = Provider<PaymentsService>((ref) {
  return PaymentsService(ref);
});

/// Provider-aware payment checkout, condition acknowledgement, and webhook polling service.
class PaymentsService {
  PaymentsService(this._ref);

  final Ref _ref;

  bool get _useFake => _ref.read(apiConfigProvider).useFakeApi;

  Future<Result<BookingDetailDto, AppFailure>> loadBooking(String bookingId) async {
    final res = await _ref.read(bookingsRepositoryProvider).getBookingDetail(bookingId);
    final overlay = _ref.read(bookingLocalOverlayProvider.notifier);
    return res.fold(
      ok: (detail) => Result.ok(overlay.resolveDetail(detail, bookingId) ?? detail),
      err: (failure) {
        final cached = overlay.resolveDetail(null, bookingId);
        if (cached != null) return Result.ok(cached);
        return Result.err(failure);
      },
    );
  }

  Future<Result<BookingDetailDto, AppFailure>> acknowledgeConditions(
    String bookingId,
  ) async {
    final overlay = _ref.read(bookingLocalOverlayProvider.notifier)
      ..markConditionsAcknowledged(bookingId);
    if (_useFake) {
      return loadBooking(bookingId);
    }
    try {
      final dio = _ref.read(dioProvider);
      await dio.post<Map<String, dynamic>>(
        '/bookings/$bookingId/acknowledge-conditions',
      );
      return await loadBooking(bookingId);
    } on AppFailure catch (failure) {
      return Result.err(failure);
    } catch (_) {
      final cached = overlay.resolveDetail(null, bookingId);
      if (cached != null) return Result.ok(cached);
      return const Result.err(NetworkFailure());
    }
  }

  Future<Result<PaymentOrderInfo, AppFailure>> createPaymentOrder({
    required BookingDetailDto booking,
    required String idempotencyKey,
  }) async {
    if (_useFake) {
      final user = _ref.read(authControllerProvider).user;
      final now = DateTime.now().toUtc();
      return Result.ok(
        PaymentOrderInfo(
          paymentId: 'pay-${now.millisecondsSinceEpoch}',
          bookingId: booking.summary.id,
          provider: CheckoutProviderKind.mock,
          orderId: 'order_mock_${booking.summary.referenceCode}_${now.millisecondsSinceEpoch}',
          keyId: 'rzp_test_mock_sjb',
          amountPaise: booking.summary.totalPayablePaise,
          currency: 'INR',
          receipt: booking.summary.referenceCode,
          checkoutUrl: 'http://localhost:8000/api/v1/dev/mock-checkout/order_mock',
          prefillName: user?.name ?? booking.summary.renterName,
          prefillEmail: user?.email ?? 'renter@sjbit.local',
          prefillPhone: user?.phone ?? '+919845012345',
        ),
      );
    }

    try {
      final api = SjbApiClient(_ref.read(dioProvider));
      final orderResp = await api.paymentsOrdersCreate(
        body: CreateOrderRequest(bookingId: booking.summary.id),
        idempotencyKey: idempotencyKey,
      );
      final prefill = orderResp.checkout.prefill;
      return Result.ok(
        PaymentOrderInfo(
          paymentId: orderResp.paymentId,
          bookingId: orderResp.bookingId,
          provider: CheckoutProviderKind.fromWire(orderResp.checkout.provider),
          orderId: orderResp.checkout.orderId,
          keyId: orderResp.checkout.keyId,
          amountPaise: orderResp.checkout.amountPaise,
          currency: orderResp.checkout.currency,
          receipt: orderResp.checkout.receipt,
          checkoutUrl: orderResp.checkout.checkoutUrl,
          prefillName: prefill?['name'] as String?,
          prefillEmail: prefill?['email'] as String?,
          prefillPhone: prefill?['phone'] as String?,
        ),
      );
    } on AppFailure catch (failure) {
      return Result.err(failure);
    } catch (_) {
      return const Result.err(NetworkFailure());
    }
  }

  Future<Result<String?, AppFailure>> loadPaymentStatus(String paymentId) async {
    if (_useFake || paymentId.trim().isEmpty) {
      return const Result.ok(null);
    }
    try {
      final api = SjbApiClient(_ref.read(dioProvider));
      final detail = await api.paymentsPaymentIdGet(paymentId: paymentId);
      return Result.ok(detail.status);
    } on AppFailure catch (failure) {
      return Result.err(failure);
    } catch (_) {
      return const Result.err(NetworkFailure());
    }
  }

  Future<Result<bool, AppFailure>> completeMockCheckout({
    required PaymentOrderInfo order,
    required BookingDetailDto booking,
    required MockCheckoutOutcome outcome,
  }) async {
    if (_useFake) {
      if (outcome == MockCheckoutOutcome.failure) {
        return const Result.err(
          PaymentFailure(
            message:
                'Payment declined by the issuer (simulated mock failure). You can retry or switch payment method.',
          ),
        );
      }
      if (outcome == MockCheckoutOutcome.pendingThenSuccess) {
        await Future<void>.delayed(AppMotion.standard.hero);
      }
      _ref
          .read(bookingLocalOverlayProvider.notifier)
          .markConfirmedAfterPayment(booking);
      return const Result.ok(true);
    }

    try {
      final dio = _ref.read(dioProvider);
      final resp = await dio.post<Map<String, dynamic>>(
        '/dev/mock-checkout/${order.orderId}/complete',
        data: {'action': outcome.wireValue},
      );
      final data = resp.data ?? const <String, dynamic>{};
      final paymentStatus = (data['payment_status'] as String?) ?? '';
      if (paymentStatus == 'failed') {
        return const Result.err(
          PaymentFailure(
            message: 'Mock payment declined. Choose another method or try again.',
          ),
        );
      }
      return const Result.ok(true);
    } on AppFailure catch (failure) {
      return Result.err(failure);
    } catch (_) {
      return const Result.err(
        PaymentFailure(message: 'Unable to complete mock checkout.'),
      );
    }
  }

  Future<Result<bool, AppFailure>> verifyRazorpayCallback({
    required String orderId,
    required String paymentId,
    required String signature,
    required BookingDetailDto booking,
  }) async {
    if (_useFake) {
      _ref
          .read(bookingLocalOverlayProvider.notifier)
          .markConfirmedAfterPayment(booking);
      return const Result.ok(true);
    }
    try {
      final dio = _ref.read(dioProvider);
      final resp = await dio.post<Map<String, dynamic>>(
        '/payments/verify',
        data: {
          'razorpay_order_id': orderId,
          'razorpay_payment_id': paymentId,
          'razorpay_signature': signature,
        },
      );
      final data = resp.data ?? const <String, dynamic>{};
      final verified = (data['signature_verified'] as bool?) ?? false;
      if (!verified) {
        return const Result.err(
          PaymentFailure(
            code: ErrorCode.paymentSignatureInvalid,
            message: 'Payment signature could not be verified.',
          ),
        );
      }
      return const Result.ok(true);
    } on AppFailure catch (failure) {
      return Result.err(failure);
    } catch (_) {
      return const Result.err(NetworkFailure());
    }
  }

  /// Polls authoritative booking status until webhook moves booking to `confirmed`.
  Future<Result<BookingDetailDto, AppFailure>> pollUntilConfirmed(
    String bookingId, {
    int maxAttempts = 8,
  }) async {
    for (var i = 0; i < maxAttempts; i++) {
      final res = await loadBooking(bookingId);
      final detail = res.getOrNull;
      if (detail != null && detail.summary.status == BookingStatus.confirmed) {
        return Result.ok(detail);
      }
      if (i < maxAttempts - 1) {
        await Future<void>.delayed(AppMotion.standard.hero);
      }
    }
    return const Result.err(
      PaymentFailure(
        message:
            'Your payment confirmation is taking longer than expected. Refresh your booking in a moment.',
      ),
    );
  }
}
