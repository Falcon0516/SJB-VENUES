import 'dart:convert';

import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart';

enum CheckoutProviderKind {
  mock('mock'),
  razorpay('razorpay');

  const CheckoutProviderKind(this.wireValue);
  final String wireValue;

  static CheckoutProviderKind fromWire(String? value) =>
      value == 'razorpay' ? CheckoutProviderKind.razorpay : CheckoutProviderKind.mock;
}

enum MockCheckoutOutcome {
  upiSuccess('upi_success', 'UPI (Instant demo)', 'Simulate instant UPI capture'),
  cardSuccess('card_success', 'Card (Visa / RuPay)', 'Simulate instant card capture'),
  pendingThenSuccess(
    'pending_then_success',
    'NetBanking (Delayed webhook)',
    'Simulate processing state before webhook capture',
  ),
  failure('failure', 'Simulate decline', 'Test calm payment failure recovery');

  const MockCheckoutOutcome(this.wireValue, this.label, this.description);
  final String wireValue;
  final String label;
  final String description;
}

@immutable
class PaymentOrderInfo {
  const PaymentOrderInfo({
    required this.paymentId,
    required this.bookingId,
    required this.provider,
    required this.orderId,
    required this.keyId,
    required this.amountPaise,
    required this.currency,
    required this.receipt,
    this.checkoutUrl,
    this.prefillName,
    this.prefillEmail,
    this.prefillPhone,
  });

  factory PaymentOrderInfo.fromJson(Map<String, dynamic> json) {
    final checkout = (json['checkout'] as Map?)?.cast<String, dynamic>() ?? json;
    final prefill = (checkout['prefill'] as Map?) ?? const {};
    return PaymentOrderInfo(
      paymentId: (json['payment_id'] ?? '').toString(),
      bookingId: (json['booking_id'] ?? '').toString(),
      provider: CheckoutProviderKind.fromWire(checkout['provider'] as String?),
      orderId: (checkout['order_id'] ?? '').toString(),
      keyId: (checkout['key_id'] ?? '').toString(),
      amountPaise: (checkout['amount_paise'] as num?)?.toInt() ?? 0,
      currency: (checkout['currency'] as String?) ?? 'INR',
      receipt: (checkout['receipt'] as String?) ?? '',
      checkoutUrl: checkout['checkout_url'] as String?,
      prefillName: prefill['name'] as String?,
      prefillEmail: prefill['email'] as String?,
      prefillPhone: prefill['phone'] as String?,
    );
  }

  final String paymentId;
  final String bookingId;
  final CheckoutProviderKind provider;
  final String orderId;
  final String keyId;
  final int amountPaise;
  final String currency;
  final String receipt;
  final String? checkoutUrl;
  final String? prefillName;
  final String? prefillEmail;
  final String? prefillPhone;
}

@immutable
class PendingPaymentRecord {
  const PendingPaymentRecord({
    required this.bookingId,
    required this.paymentId,
    required this.orderId,
    required this.provider,
    required this.createdAtIso,
    this.idempotencyKey,
  });

  factory PendingPaymentRecord.fromJson(Map<String, dynamic> json) =>
      PendingPaymentRecord(
        bookingId: (json['booking_id'] ?? '').toString(),
        paymentId: (json['payment_id'] ?? '').toString(),
        orderId: (json['order_id'] ?? '').toString(),
        provider: CheckoutProviderKind.fromWire(json['provider'] as String?),
        createdAtIso: (json['created_at_iso'] as String?) ?? '',
        idempotencyKey: json['idempotency_key'] as String?,
      );

  final String bookingId;
  final String paymentId;
  final String orderId;
  final CheckoutProviderKind provider;
  final String createdAtIso;
  final String? idempotencyKey;

  Map<String, dynamic> toJson() => {
        'booking_id': bookingId,
        'payment_id': paymentId,
        'order_id': orderId,
        'provider': provider.wireValue,
        'created_at_iso': createdAtIso,
        if (idempotencyKey != null && idempotencyKey!.isNotEmpty)
          'idempotency_key': idempotencyKey,
      };

  String encode() => jsonEncode(toJson());

  static PendingPaymentRecord? tryDecode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final rec = PendingPaymentRecord.fromJson(decoded);
        return rec.bookingId.isEmpty ? null : rec;
      }
    } catch (_) {
      return null;
    }
    return null;
  }
}

enum PaymentFlowPhase {
  loading,
  needsConditions,
  readyToPay,
  creatingOrder,
  checkoutOpen,
  verifying,
  confirmingWebhook,
  succeeded,
  failed,
  dismissed,
  pendingConfirmation,
}

@immutable
class PaymentFlowState {
  const PaymentFlowState({
    this.phase = PaymentFlowPhase.loading,
    this.booking,
    this.order,
    this.conditionsAcknowledged = false,
    this.resumedFromInterruptedPayment = false,
    this.failureReason,
    this.error,
    this.selectedMethodLabel = 'Mock Checkout (Local)',
  });

  final PaymentFlowPhase phase;
  final BookingDetailDto? booking;
  final PaymentOrderInfo? order;
  final bool conditionsAcknowledged;
  final bool resumedFromInterruptedPayment;
  final String? failureReason;
  final AppFailure? error;
  final String selectedMethodLabel;

  bool get isTestModeKey => order?.keyId.startsWith('rzp_test_') ?? false;

  PaymentFlowState copyWith({
    PaymentFlowPhase? phase,
    BookingDetailDto? booking,
    PaymentOrderInfo? order,
    bool clearOrder = false,
    bool? conditionsAcknowledged,
    bool? resumedFromInterruptedPayment,
    String? failureReason,
    bool clearFailureReason = false,
    AppFailure? error,
    bool clearError = false,
    String? selectedMethodLabel,
  }) {
    return PaymentFlowState(
      phase: phase ?? this.phase,
      booking: booking ?? this.booking,
      order: clearOrder ? null : (order ?? this.order),
      conditionsAcknowledged:
          conditionsAcknowledged ?? this.conditionsAcknowledged,
      resumedFromInterruptedPayment:
          resumedFromInterruptedPayment ?? this.resumedFromInterruptedPayment,
      failureReason: clearFailureReason
          ? null
          : (failureReason ?? this.failureReason),
      error: clearError ? null : (error ?? this.error),
      selectedMethodLabel: selectedMethodLabel ?? this.selectedMethodLabel,
    );
  }
}

/// Formats remaining time before a payment deadline or hold expires (`23 h 40 min`).
String formatPaymentDeadlineCountdown(DateTime? deadlineUtc, {DateTime? nowUtc}) {
  if (deadlineUtc == null) return 'Complete payment soon';
  final ref = (nowUtc ?? DateTime.now()).toUtc();
  final diff = deadlineUtc.toUtc().difference(ref);
  if (diff.isNegative || diff.inSeconds <= 0) {
    return 'Payment window expired';
  }
  final hours = diff.inHours;
  final mins = diff.inMinutes % 60;
  if (hours >= 1) {
    return 'Pay within $hours h ${mins.toString().padLeft(2, '0')} min';
  }
  final secs = diff.inSeconds % 60;
  return 'Pay within ${mins}m ${secs.toString().padLeft(2, '0')}s';
}
