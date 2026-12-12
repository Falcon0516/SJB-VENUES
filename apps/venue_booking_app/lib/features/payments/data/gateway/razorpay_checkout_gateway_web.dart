import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:core/core.dart';
import 'package:venue_booking_app/features/payments/data/gateway/razorpay_checkout_gateway.dart';

RazorpayCheckoutGateway createPlatformRazorpayGateway() =>
    _WebRazorpayCheckoutGateway();

class _WebRazorpayCheckoutGateway implements RazorpayCheckoutGateway {
  static const String _checkoutScriptUrl =
      'https://checkout.razorpay.com/v1/checkout.js';
  static const Duration _scriptLoadTimeout = Duration(seconds: 15);
  static const AppLogger _logger = AppLogger(tag: 'RazorpayWeb');

  Completer<void>? _scriptLoadCompleter;

  @override
  Future<RazorpayCheckoutResult> openCheckout(
    RazorpayCheckoutRequest request,
  ) async {
    try {
      await _ensureCheckoutScriptLoaded();
    } on TimeoutException {
      return const RazorpayCheckoutFailure(
        code: -2,
        userMessage:
            'Razorpay checkout timed out loading. Check your internet connection or ad-blocker and try again.',
      );
    } catch (err) {
      _logger.warn('Razorpay checkout.js load failed', null, err);
      return const RazorpayCheckoutFailure(
        code: -3,
        userMessage:
            'Razorpay checkout script could not be loaded (blocked or offline). Allow checkout.razorpay.com and try again.',
      );
    }

    final ctorAny = globalContext.getProperty<JSAny?>('Razorpay'.toJS);
    if (ctorAny == null || !ctorAny.isA<JSFunction>()) {
      return const RazorpayCheckoutFailure(
        code: -4,
        userMessage: 'Razorpay checkout is unavailable right now.',
      );
    }
    final ctor = ctorAny as JSFunction;
    final completer = Completer<RazorpayCheckoutResult>();

    final prefill = <String, Object?>{
      if (request.prefillName != null && request.prefillName!.trim().isNotEmpty)
        'name': request.prefillName!.trim(),
      if (request.prefillEmail != null &&
          request.prefillEmail!.trim().isNotEmpty)
        'email': request.prefillEmail!.trim(),
      if (request.prefillPhone != null &&
          request.prefillPhone!.trim().isNotEmpty)
        'contact': request.prefillPhone!.trim(),
    };

    final optionsJs = (<String, Object?>{
      'key': request.keyId,
      'amount': request.amountPaise,
      'currency': request.currency,
      'name': request.name,
      'description': request.description,
      'order_id': request.orderId,
      if (prefill.isNotEmpty) 'prefill': prefill,
      'theme': <String, String>{'color': request.themeColorHex},
    }.jsify()! as JSObject)
      ..setProperty(
        'handler'.toJS,
        ((JSObject response) {
          if (completer.isCompleted) return;
          final paymentId =
              response.getProperty<JSString?>('razorpay_payment_id'.toJS)?.toDart ??
                  '';
          final orderId =
              response.getProperty<JSString?>('razorpay_order_id'.toJS)?.toDart ??
                  request.orderId;
          final signature =
              response.getProperty<JSString?>('razorpay_signature'.toJS)?.toDart ??
                  '';
          if (paymentId.isEmpty || signature.isEmpty) {
            completer.complete(
              const RazorpayCheckoutFailure(
                code: -1,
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
        }).toJS,
      );

    final modalJs = (<String, Object?>{
      'escape': false,
      'confirm_close': true,
    }.jsify()! as JSObject)
      ..setProperty(
        'ondismiss'.toJS,
        (() {
          if (!completer.isCompleted) {
            completer.complete(const RazorpayCheckoutDismissed());
          }
        }).toJS,
      );
    optionsJs.setProperty('modal'.toJS, modalJs);

    try {
      ctor.callAsConstructor<JSObject>(optionsJs)
        ..callMethod<JSAny?>(
          'on'.toJS,
          'payment.failed'.toJS,
          ((JSObject payload) {
            if (completer.isCompleted) return;
            final errorObj = payload.getProperty<JSObject?>('error'.toJS);
            final description = errorObj
                    ?.getProperty<JSString?>('description'.toJS)
                    ?.toDart ??
                errorObj?.getProperty<JSString?>('reason'.toJS)?.toDart;
            _logger.debug(
              'Razorpay web payment.failed for order=${request.orderId}',
            );
            completer.complete(
              RazorpayCheckoutFailure(
                code: 1,
                userMessage: _sanitizeWebError(description),
              ),
            );
          }).toJS,
        )
        ..callMethod<JSAny?>('open'.toJS);
    } catch (err) {
      _logger.warn('Razorpay web open() failed', null, err);
      if (!completer.isCompleted) {
        return const RazorpayCheckoutFailure(
          code: -5,
          userMessage: 'Unable to open Razorpay checkout in browser.',
        );
      }
    }

    return completer.future;
  }

  Future<void> _ensureCheckoutScriptLoaded() async {
    final existingCtor = globalContext.getProperty<JSAny?>('Razorpay'.toJS);
    if (existingCtor != null && existingCtor.isA<JSFunction>()) {
      return;
    }

    final inFlight = _scriptLoadCompleter;
    if (inFlight != null && !inFlight.isCompleted) {
      return inFlight.future.timeout(_scriptLoadTimeout);
    }

    final doc = globalContext.getProperty<JSObject>('document'.toJS);
    final existingTag = doc.callMethod<JSObject?>(
      'querySelector'.toJS,
      'script[src="$_checkoutScriptUrl"]'.toJS,
    );
    existingTag?.callMethod<JSAny?>('remove'.toJS);

    final completer = Completer<void>();
    _scriptLoadCompleter = completer;

    final script = doc.callMethod<JSObject>('createElement'.toJS, 'script'.toJS)
      ..setProperty('src'.toJS, _checkoutScriptUrl.toJS)
      ..setProperty('async'.toJS, true.toJS)
      ..setProperty(
        'onload'.toJS,
        (() {
          if (!completer.isCompleted) {
            completer.complete();
          }
        }).toJS,
      )
      ..setProperty(
        'onerror'.toJS,
        (() {
          if (!completer.isCompleted) {
            completer.completeError(
              StateError('Failed to load Razorpay checkout.js'),
            );
          }
        }).toJS,
      );

    final head = doc.getProperty<JSObject?>('head'.toJS) ??
        doc.getProperty<JSObject>('documentElement'.toJS);
    // ignore: cascade_invocations
    head.callMethod<JSAny?>('appendChild'.toJS, script);

    try {
      await completer.future.timeout(_scriptLoadTimeout);
    } catch (_) {
      script.callMethod<JSAny?>('remove'.toJS);
      _scriptLoadCompleter = null;
      rethrow;
    }
  }

  String _sanitizeWebError(String? rawDescription) {
    if (rawDescription == null) {
      return 'Payment was declined or cancelled. Please try again.';
    }
    final trimmed = rawDescription.trim();
    if (trimmed.isEmpty || trimmed.length > 140 || trimmed.contains('rzp_')) {
      return 'Payment was declined or cancelled. Please try again.';
    }
    return trimmed;
  }
}
