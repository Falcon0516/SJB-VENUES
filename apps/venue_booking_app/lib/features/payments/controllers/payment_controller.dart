import 'dart:async';

import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';
import 'package:venue_booking_app/features/bookings/data/booking_local_overlay.dart';
import 'package:venue_booking_app/features/payments/data/payments_service.dart';
import 'package:venue_booking_app/features/payments/models/payment_models.dart';

const String kPendingPaymentKey = 'sjb.pending_payment.v1';

final paymentControllerProvider =
    NotifierProvider<PaymentController, PaymentFlowState>(
  PaymentController.new,
);

/// Manages provider-aware payment checkout, condition acknowledgement,
/// webhook confirmation polling, and mid-payment restart recovery.
class PaymentController extends Notifier<PaymentFlowState> {
  PaymentsService get _service => ref.read(paymentsServiceProvider);

  SharedPreferences? _tryPrefs() {
    try {
      return ref.read(sharedPreferencesProvider);
    } catch (_) {
      return null;
    }
  }

  @override
  PaymentFlowState build() => const PaymentFlowState();

  Future<void> _savePending(PendingPaymentRecord? record) async {
    final prefs = _tryPrefs();
    if (prefs == null) return;
    if (record == null) {
      await prefs.remove(kPendingPaymentKey);
    } else {
      await prefs.setString(kPendingPaymentKey, record.encode());
    }
  }

  PendingPaymentRecord? readInterruptedPayment() {
    final raw = _tryPrefs()?.getString(kPendingPaymentKey);
    return PendingPaymentRecord.tryDecode(raw);
  }

  Future<void> initialize(String bookingId) async {
    state = const PaymentFlowState();
    final res = await _service.loadBooking(bookingId);
    await res.fold(
      err: (failure) async {
        state = PaymentFlowState(
          phase: PaymentFlowPhase.failed,
          failureReason: failure.message,
          error: failure,
        );
      },
      ok: (booking) async {
        if (booking.summary.status == BookingStatus.confirmed) {
          await _savePending(null);
          state = PaymentFlowState(
            phase: PaymentFlowPhase.succeeded,
            booking: booking,
            conditionsAcknowledged: true,
          );
          return;
        }
        if (booking.summary.status == BookingStatus.cancelled ||
            booking.summary.status == BookingStatus.expired ||
            booking.summary.status == BookingStatus.rejected ||
            booking.summary.status == BookingStatus.completed) {
          await _savePending(null);
        }

        // Check if app was closed mid-payment for this booking.
        final pending = readInterruptedPayment();
        if (pending != null && pending.bookingId == bookingId) {
          state = PaymentFlowState(
            phase: PaymentFlowPhase.confirmingWebhook,
            booking: booking,
            resumedFromInterruptedPayment: true,
          );
          final paymentStatusRes = await _service.loadPaymentStatus(pending.paymentId);
          final paymentStatus = paymentStatusRes.getOrNull?.toLowerCase();
          if (paymentStatus == 'captured' ||
              paymentStatus == 'partially_refunded' ||
              paymentStatus == 'refunded' ||
              paymentStatus == 'authorized') {
            final pollRes = await _service.pollUntilConfirmed(bookingId);
            await pollRes.fold(
              ok: (confirmed) async {
                await _savePending(null);
                state = PaymentFlowState(
                  phase: PaymentFlowPhase.succeeded,
                  booking: confirmed,
                  conditionsAcknowledged: true,
                );
              },
              err: (failure) async {
                // Keep pending record so user never gets double-charged on retry.
                state = PaymentFlowState(
                  phase: PaymentFlowPhase.failed,
                  booking: booking,
                  conditionsAcknowledged: true,
                  resumedFromInterruptedPayment: true,
                  failureReason: failure.message,
                  error: failure,
                );
              },
            );
            return;
          }

          final pollRes = await _service.pollUntilConfirmed(
            bookingId,
            maxAttempts: 2,
          );
          await pollRes.fold(
            ok: (confirmed) async {
              await _savePending(null);
              state = PaymentFlowState(
                phase: PaymentFlowPhase.succeeded,
                booking: confirmed,
                conditionsAcknowledged: true,
              );
            },
            err: (_) async {
              // Still unpaid — return cleanly to checkout step keeping pending key for retry.
              state = _initialReadyState(booking, resumed: true);
            },
          );
          return;
        }

        state = _initialReadyState(booking);
      },
    );
  }

  PaymentFlowState _initialReadyState(
    BookingDetailDto booking, {
    bool resumed = false,
  }) {
    final overlayAck = ref
        .read(bookingLocalOverlayProvider)
        .acknowledgedConditionBookingIds
        .contains(booking.summary.id);
    final hasConditions = booking.conditionsText != null &&
        booking.conditionsText!.trim().isNotEmpty;
    final needsCond = hasConditions && !overlayAck;
    return PaymentFlowState(
      phase: needsCond
          ? PaymentFlowPhase.needsConditions
          : PaymentFlowPhase.readyToPay,
      booking: booking,
      conditionsAcknowledged: !needsCond,
      resumedFromInterruptedPayment: resumed,
    );
  }

  Future<bool> confirmConditions() async {
    final booking = state.booking;
    if (booking == null) return false;
    final res = await _service.acknowledgeConditions(booking.summary.id);
    return res.fold(
      ok: (updated) {
        state = state.copyWith(
          booking: updated,
          conditionsAcknowledged: true,
          phase: PaymentFlowPhase.readyToPay,
          clearError: true,
        );
        return true;
      },
      err: (failure) {
        state = state.copyWith(error: failure);
        return false;
      },
    );
  }

  Future<PaymentOrderInfo?> createOrder() async {
    final booking = state.booking;
    if (booking == null) return null;
    state = state.copyWith(
      phase: PaymentFlowPhase.creatingOrder,
      clearError: true,
      clearFailureReason: true,
    );

    final existingPending = readInterruptedPayment();
    final reusableKey = (existingPending != null &&
            existingPending.bookingId == booking.summary.id &&
            existingPending.idempotencyKey != null &&
            existingPending.idempotencyKey!.isNotEmpty)
        ? existingPending.idempotencyKey!
        : newIdempotencyKey();

    final res = await _service.createPaymentOrder(
      booking: booking,
      idempotencyKey: reusableKey,
    );

    return res.fold(
      err: (failure) {
        state = state.copyWith(
          phase: PaymentFlowPhase.failed,
          failureReason: failure.message,
          error: failure,
        );
        return null;
      },
      ok: (order) async {
        await _savePending(
          PendingPaymentRecord(
            bookingId: booking.summary.id,
            paymentId: order.paymentId,
            orderId: order.orderId,
            provider: order.provider,
            createdAtIso: DateTime.now().toUtc().toIso8601String(),
            idempotencyKey: reusableKey,
          ),
        );
        state = state.copyWith(
          phase: PaymentFlowPhase.checkoutOpen,
          order: order,
        );
        return order;
      },
    );
  }

  Future<void> clearPendingPayment() => _savePending(null);

  Future<void> handleMockOutcome(MockCheckoutOutcome outcome) async {
    final booking = state.booking;
    final order = state.order;
    if (booking == null || order == null) return;

    state = state.copyWith(
      phase: PaymentFlowPhase.confirmingWebhook,
      selectedMethodLabel: outcome.label,
      clearFailureReason: true,
      clearError: true,
    );

    final mockRes = await _service.completeMockCheckout(
      order: order,
      booking: booking,
      outcome: outcome,
    );

    await mockRes.fold(
      err: (failure) async {
        state = state.copyWith(
          phase: PaymentFlowPhase.failed,
          failureReason: failure.message,
          error: failure,
        );
      },
      ok: (_) async {
        final pollRes = await _service.pollUntilConfirmed(booking.summary.id);
        await pollRes.fold(
          err: (failure) async {
            state = state.copyWith(
              phase: PaymentFlowPhase.failed,
              failureReason: failure.message,
              error: failure,
            );
          },
          ok: (confirmed) async {
            await _savePending(null);
            state = state.copyWith(
              phase: PaymentFlowPhase.succeeded,
              booking: confirmed,
            );
          },
        );
      },
    );
  }

  Future<void> handleRazorpayCallback({
    required String razorpayPaymentId,
    required String razorpaySignature,
  }) async {
    final booking = state.booking;
    final order = state.order;
    if (booking == null || order == null) return;

    state = state.copyWith(
      phase: PaymentFlowPhase.confirmingWebhook,
      selectedMethodLabel: 'Razorpay Checkout',
      clearFailureReason: true,
      clearError: true,
    );

    final verifyRes = await _service.verifyRazorpayCallback(
      orderId: order.orderId,
      paymentId: razorpayPaymentId,
      signature: razorpaySignature,
      booking: booking,
    );

    await verifyRes.fold(
      err: (failure) async {
        state = state.copyWith(
          phase: PaymentFlowPhase.failed,
          failureReason: failure.message,
          error: failure,
        );
      },
      ok: (_) async {
        final pollRes = await _service.pollUntilConfirmed(booking.summary.id);
        await pollRes.fold(
          err: (failure) async {
            state = state.copyWith(
              phase: PaymentFlowPhase.failed,
              failureReason: failure.message,
              error: failure,
            );
          },
          ok: (confirmed) async {
            await _savePending(null);
            state = state.copyWith(
              phase: PaymentFlowPhase.succeeded,
              booking: confirmed,
            );
          },
        );
      },
    );
  }

  void cancelCheckoutModal() {
    if (state.phase == PaymentFlowPhase.checkoutOpen) {
      state = state.copyWith(phase: PaymentFlowPhase.readyToPay);
    }
  }

  void retryPayment() {
    state = state.copyWith(
      phase: PaymentFlowPhase.readyToPay,
      clearFailureReason: true,
      clearError: true,
      clearOrder: true,
    );
  }
}
