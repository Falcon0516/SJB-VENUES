import 'package:core/src/enums.dart';
import 'package:flutter/foundation.dart';

/// Canonical application failure mapped from API `{code, message, details}` envelopes
/// or local network/device conditions.
@immutable
sealed class AppFailure implements Exception {
  const AppFailure({
    required this.message,
    this.code,
    this.statusCode,
    this.details = const <String, dynamic>{},
  });

  /// Maps a canonical API error envelope (`{code, message, details}`) to a typed [AppFailure].
  factory AppFailure.fromApiEnvelope(
    Map<String, dynamic> envelope, {
    int? statusCode,
  }) {
    final rawCode = envelope['code'] as String?;
    final errorCode = ErrorCode.tryFromWire(rawCode);
    final rawMessage = (envelope['message'] as String?)?.trim();
    final message = (rawMessage != null && rawMessage.isNotEmpty)
        ? rawMessage
        : 'Something went wrong. Please try again.';
    final rawDetails = envelope['details'];
    final details = rawDetails is Map<String, dynamic>
        ? Map<String, dynamic>.unmodifiable(rawDetails)
        : rawDetails is Map
            ? Map<String, dynamic>.unmodifiable(
                rawDetails.map((k, v) => MapEntry(k.toString(), v)),
              )
            : const <String, dynamic>{};

    if (errorCode == null) {
      return UnexpectedFailure(
        message: message,
        statusCode: statusCode ?? 500,
        details: details,
      );
    }

    return switch (errorCode) {
      ErrorCode.validationError ||
      ErrorCode.configInvalid ||
      ErrorCode.templateInvalid ||
      ErrorCode.uploadInvalid =>
        ValidationFailure(
          code: errorCode,
          message: message,
          statusCode: statusCode ?? 422,
          details: details,
        ),
      ErrorCode.unauthenticated => UnauthenticatedFailure(
          message: message,
          statusCode: statusCode ?? 401,
          details: details,
        ),
      ErrorCode.twoFactorRequired => TwoFactorRequiredFailure(
          message: message,
          statusCode: statusCode ?? 401,
          details: details,
        ),
      ErrorCode.forbidden ||
      ErrorCode.approvalStepNotAllowed =>
        ForbiddenFailure(
          code: errorCode,
          message: message,
          statusCode: statusCode ?? 403,
          details: details,
        ),
      ErrorCode.accountBlocked => AccountBlockedFailure(
          message: message,
          statusCode: statusCode ?? 403,
          details: details,
        ),
      ErrorCode.notFound => NotFoundFailure(
          message: message,
          statusCode: statusCode ?? 404,
          details: details,
        ),
      ErrorCode.slotUnavailable => SlotUnavailableFailure(
          message: message,
          statusCode: statusCode ?? 409,
          details: details,
        ),
      ErrorCode.outsideOperatingHours ||
      ErrorCode.outsideBookingWindow ||
      ErrorCode.leadTimeTooShort ||
      ErrorCode.blackoutDate ||
      ErrorCode.capacityExceeded ||
      ErrorCode.durationExceeded =>
        BookingRuleFailure(
          code: errorCode,
          message: message,
          statusCode: statusCode ?? 422,
          details: details,
        ),
      ErrorCode.priceChanged => PriceChangedFailure(
          message: message,
          statusCode: statusCode ?? 409,
          details: details,
        ),
      ErrorCode.conflict ||
      ErrorCode.invalidTransition ||
      ErrorCode.versionConflict ||
      ErrorCode.alreadyDecided ||
      ErrorCode.addonStock ||
      ErrorCode.refundNotAllowed ||
      ErrorCode.idempotencyConflict =>
        ConflictFailure(
          code: errorCode,
          message: message,
          statusCode: statusCode ?? 409,
          details: details,
        ),
      ErrorCode.paymentFailed ||
      ErrorCode.paymentSignatureInvalid =>
        PaymentFailure(
          code: errorCode,
          message: message,
          statusCode: statusCode ?? 402,
          details: details,
        ),
      ErrorCode.rateLimited => RateLimitedFailure(
          message: message,
          statusCode: statusCode ?? 429,
          details: details,
          retryAfterSeconds: (details['retry_after'] as num?)?.toInt(),
        ),
      ErrorCode.otpInvalid || ErrorCode.otpExpired => OtpFailure(
          code: errorCode,
          message: message,
          statusCode: statusCode ?? 400,
          details: details,
        ),
      ErrorCode.serviceUnavailable => NetworkFailure(
          message: message,
          statusCode: statusCode ?? 503,
          details: details,
        ),
      ErrorCode.internalError => UnexpectedFailure(
          message: message,
          statusCode: statusCode ?? 500,
          details: details,
        ),
    };
  }

  final ErrorCode? code;
  final String message;
  final int? statusCode;
  final Map<String, dynamic> details;

  @override
  String toString() =>
      'AppFailure(code: ${code?.wireValue}, status: $statusCode, message: $message)';
}

@immutable
final class ValidationFailure extends AppFailure {
  const ValidationFailure({
    required super.message,
    super.code = ErrorCode.validationError,
    super.statusCode = 422,
    super.details,
  });
}

@immutable
final class UnauthenticatedFailure extends AppFailure {
  const UnauthenticatedFailure({
    super.message = 'Your session has expired. Please sign in again.',
    super.code = ErrorCode.unauthenticated,
    super.statusCode = 401,
    super.details,
  });
}

@immutable
final class TwoFactorRequiredFailure extends AppFailure {
  const TwoFactorRequiredFailure({
    super.message = 'Two-factor verification is required.',
    super.code = ErrorCode.twoFactorRequired,
    super.statusCode = 401,
    super.details,
  });

  String? get tempToken => details['temp_token'] as String?;
}

@immutable
final class ForbiddenFailure extends AppFailure {
  const ForbiddenFailure({
    super.message = 'You do not have permission to perform this action.',
    super.code = ErrorCode.forbidden,
    super.statusCode = 403,
    super.details,
  });
}

@immutable
final class AccountBlockedFailure extends AppFailure {
  const AccountBlockedFailure({
    super.message =
        'Your account is currently restricted. Please contact campus administration.',
    super.code = ErrorCode.accountBlocked,
    super.statusCode = 403,
    super.details,
  });
}

@immutable
final class NotFoundFailure extends AppFailure {
  const NotFoundFailure({
    super.message = 'We could not find what you were looking for.',
    super.code = ErrorCode.notFound,
    super.statusCode = 404,
    super.details,
  });
}

@immutable
final class SlotUnavailableFailure extends AppFailure {
  const SlotUnavailableFailure({
    super.message = 'This venue is no longer free for the selected time.',
    super.code = ErrorCode.slotUnavailable,
    super.statusCode = 409,
    super.details,
  });
}

@immutable
final class BookingRuleFailure extends AppFailure {
  const BookingRuleFailure({
    required ErrorCode super.code,
    required super.message,
    super.statusCode = 422,
    super.details,
  });
}

@immutable
final class PriceChangedFailure extends AppFailure {
  const PriceChangedFailure({
    super.message =
        'Pricing updated while you were reviewing. Please review the latest total.',
    super.code = ErrorCode.priceChanged,
    super.statusCode = 409,
    super.details,
  });
}

@immutable
final class ConflictFailure extends AppFailure {
  const ConflictFailure({
    required ErrorCode super.code,
    required super.message,
    super.statusCode = 409,
    super.details,
  });
}

@immutable
final class PaymentFailure extends AppFailure {
  const PaymentFailure({
    required super.message,
    super.code = ErrorCode.paymentFailed,
    super.statusCode = 402,
    super.details,
  });
}

@immutable
final class RateLimitedFailure extends AppFailure {
  const RateLimitedFailure({
    super.message = 'Too many requests. Please wait a moment before trying again.',
    super.code = ErrorCode.rateLimited,
    super.statusCode = 429,
    super.details,
    this.retryAfterSeconds,
  });

  final int? retryAfterSeconds;
}

@immutable
final class OtpFailure extends AppFailure {
  const OtpFailure({
    required ErrorCode super.code,
    required super.message,
    super.statusCode = 400,
    super.details,
  });
}

@immutable
final class NetworkFailure extends AppFailure {
  const NetworkFailure({
    super.message =
        'Unable to reach SJB Venue Hub servers. Please check your connection.',
    super.code = ErrorCode.serviceUnavailable,
    super.statusCode = 503,
    super.details,
  });
}

@immutable
final class OfflineFailure extends AppFailure {
  const OfflineFailure({
    super.message = 'You appear to be offline.',
    super.code,
    super.statusCode,
    super.details,
  });
}

@immutable
final class UnexpectedFailure extends AppFailure {
  const UnexpectedFailure({
    super.message = 'Something went wrong. Please try again.',
    super.code = ErrorCode.internalError,
    super.statusCode = 500,
    super.details,
  });
}
