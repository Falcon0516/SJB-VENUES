import 'package:venue_booking_app/features/payments/data/gateway/razorpay_checkout_gateway.dart';

RazorpayCheckoutGateway createPlatformRazorpayGateway() =>
    const _StubRazorpayCheckoutGateway();

class _StubRazorpayCheckoutGateway implements RazorpayCheckoutGateway {
  const _StubRazorpayCheckoutGateway();

  @override
  Future<RazorpayCheckoutResult> openCheckout(
    RazorpayCheckoutRequest request,
  ) async {
    return const RazorpayCheckoutFailure(
      code: -1,
      userMessage: 'Razorpay checkout is not supported on this platform.',
    );
  }
}
