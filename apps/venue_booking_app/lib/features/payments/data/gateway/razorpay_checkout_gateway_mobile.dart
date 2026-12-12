import 'dart:async';
import 'dart:io';

import 'package:core/core.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';
import 'package:venue_booking_app/features/payments/data/gateway/razorpay_checkout_gateway.dart';

RazorpayCheckoutGateway createPlatformRazorpayGateway() =>
    _MobileRazorpayCheckoutGateway();

class _MobileRazorpayCheckoutGateway implements RazorpayCheckoutGateway {
  static const AppLogger _logger = AppLogger(tag: 'RazorpayMobile');

  @override
  Future<RazorpayCheckoutResult> openCheckout(
    RazorpayCheckoutRequest request,
  ) async {
    if (!Platform.isAndroid && !Platform.isIOS) {
      return const RazorpayCheckoutFailure(
        code: -1,
        userMessage:
            'Razorpay checkout is available on Android, iOS, and Web browsers.',
      );
    }

    final razorpay = Razorpay();
    final completer = Completer<RazorpayCheckoutResult>();

    razorpay
      ..on(Razorpay.EVENT_PAYMENT_SUCCESS, (dynamic raw) {
        if (completer.isCompleted) return;
        final res = raw as PaymentSuccessResponse;
        final paymentId = res.paymentId?.trim() ?? '';
        final orderId = (res.orderId?.trim().isNotEmpty ?? false)
            ? res.orderId!.trim()
            : request.orderId;
        final signature = res.signature?.trim() ?? '';
        if (paymentId.isEmpty || signature.isEmpty) {
          completer.complete(
            const RazorpayCheckoutFailure(
              code: Razorpay.UNKNOWN_ERROR,
              userMessage:
                  'Incomplete payment confirmation received from Razorpay.',
            ),
          );
          return;
        }
        completer.complete(
          RazorpayCheckoutSuccess(
            paymentId: paymentId,
            orderId: orderId,
            signature: signature,
          ),
        );
      })
      ..on(Razorpay.EVENT_PAYMENT_ERROR, (dynamic raw) {
        if (completer.isCompleted) return;
        final res = raw as PaymentFailureResponse;
        final code = res.code ?? Razorpay.UNKNOWN_ERROR;
        _logger.debug(
          'Razorpay mobile error code=$code order=${request.orderId}',
        );
        if (code == Razorpay.PAYMENT_CANCELLED) {
          completer.complete(const RazorpayCheckoutDismissed());
          return;
        }
        completer.complete(
          RazorpayCheckoutFailure(
            code: code,
            userMessage: _sanitizeErrorMessage(code, res.message),
          ),
        );
      })
      ..on(Razorpay.EVENT_EXTERNAL_WALLET, (dynamic raw) {
        if (completer.isCompleted) return;
        final res = raw as ExternalWalletResponse;
        completer.complete(
          RazorpayCheckoutExternalWallet(
            walletName: res.walletName?.trim() ?? 'External Wallet',
          ),
        );
      });

    final prefill = <String, String>{
      if (request.prefillName != null && request.prefillName!.trim().isNotEmpty)
        'name': request.prefillName!.trim(),
      if (request.prefillEmail != null &&
          request.prefillEmail!.trim().isNotEmpty)
        'email': request.prefillEmail!.trim(),
      if (request.prefillPhone != null &&
          request.prefillPhone!.trim().isNotEmpty)
        'contact': request.prefillPhone!.trim(),
    };

    try {
      razorpay.open(<String, dynamic>{
        'key': request.keyId,
        'amount': request.amountPaise,
        'currency': request.currency,
        'name': request.name,
        'description': request.description,
        'order_id': request.orderId,
        if (prefill.isNotEmpty) 'prefill': prefill,
        'theme': <String, String>{'color': request.themeColorHex},
        'modal': <String, bool>{
          'escape': false,
          'confirm_close': true,
        },
        'retry': <String, dynamic>{
          'enabled': true,
          'max_count': 2,
        },
      });
      return await completer.future;
    } catch (err) {
      _logger.warn('Failed to open Razorpay mobile checkout', null, err);
      if (!completer.isCompleted) {
        return const RazorpayCheckoutFailure(
          code: Razorpay.UNKNOWN_ERROR,
          userMessage: 'Unable to launch payment checkout. Please try again.',
        );
      }
      return completer.future;
    } finally {
      razorpay.clear();
    }
  }

  String _sanitizeErrorMessage(int code, String? rawMessage) {
    return switch (code) {
      Razorpay.NETWORK_ERROR =>
        'Network connection interrupted during payment. Please try again.',
      Razorpay.TLS_ERROR =>
        'Secure connection could not be established with the payment gateway.',
      Razorpay.INVALID_OPTIONS =>
        'Payment session configuration could not be initialized.',
      _ => (rawMessage != null &&
              rawMessage.trim().isNotEmpty &&
              rawMessage.trim().length <= 140 &&
              !rawMessage.contains('rzp_'))
          ? rawMessage.trim()
          : 'Payment could not be completed. Please try again or choose another method.',
    };
  }
}
