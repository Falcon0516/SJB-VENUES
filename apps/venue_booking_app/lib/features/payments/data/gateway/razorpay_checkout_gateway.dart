import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:venue_booking_app/features/payments/data/gateway/razorpay_checkout_gateway_factory.dart';

/// Overridable provider supplying the platform-specific Razorpay checkout adapter.
final razorpayCheckoutGatewayProvider = Provider<RazorpayCheckoutGateway>((ref) {
  return createRazorpayCheckoutGateway();
});

@immutable
class RazorpayCheckoutRequest {
  const RazorpayCheckoutRequest({
    required this.keyId,
    required this.orderId,
    required this.amountPaise,
    required this.currency,
    required this.receipt,
    required this.description,
    required this.themeColorHex,
    this.name = 'SJB Venue Hub',
    this.prefillName,
    this.prefillEmail,
    this.prefillPhone,
  });

  final String keyId;
  final String orderId;
  final int amountPaise;
  final String currency;
  final String receipt;
  final String name;
  final String description;
  final String themeColorHex;
  final String? prefillName;
  final String? prefillEmail;
  final String? prefillPhone;
}

sealed class RazorpayCheckoutResult {
  const RazorpayCheckoutResult();
}

@immutable
final class RazorpayCheckoutSuccess extends RazorpayCheckoutResult {
  const RazorpayCheckoutSuccess({
    required this.paymentId,
    required this.orderId,
    required this.signature,
  });

  final String paymentId;
  final String orderId;
  final String signature;
}

@immutable
final class RazorpayCheckoutFailure extends RazorpayCheckoutResult {
  const RazorpayCheckoutFailure({
    required this.code,
    required this.userMessage,
  });

  final int code;
  final String userMessage;
}

@immutable
final class RazorpayCheckoutDismissed extends RazorpayCheckoutResult {
  const RazorpayCheckoutDismissed();
}

@immutable
final class RazorpayCheckoutExternalWallet extends RazorpayCheckoutResult {
  const RazorpayCheckoutExternalWallet({required this.walletName});

  final String walletName;
}

abstract interface class RazorpayCheckoutGateway {
  Future<RazorpayCheckoutResult> openCheckout(RazorpayCheckoutRequest request);
}
