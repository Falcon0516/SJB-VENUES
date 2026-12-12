import 'package:venue_booking_app/features/payments/data/gateway/razorpay_checkout_gateway.dart';
import 'package:venue_booking_app/features/payments/data/gateway/razorpay_checkout_gateway_stub.dart'
    if (dart.library.js_interop) 'package:venue_booking_app/features/payments/data/gateway/razorpay_checkout_gateway_web.dart'
    if (dart.library.io) 'package:venue_booking_app/features/payments/data/gateway/razorpay_checkout_gateway_mobile.dart'
    as impl;

RazorpayCheckoutGateway createRazorpayCheckoutGateway() =>
    impl.createPlatformRazorpayGateway();
