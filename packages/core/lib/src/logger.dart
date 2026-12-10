import 'package:flutter/foundation.dart';

enum LogLevel { debug, info, warning, error }

/// Debug-aware logger with automatic redaction of sensitive auth/PII keys.
class AppLogger {
  const AppLogger({this.tag = 'SJB', this.minLevel = LogLevel.debug});

  final String tag;
  final LogLevel minLevel;

  static final RegExp _bearerPattern = RegExp(
    r'Bearer\s+[A-Za-z0-9\-_\.]+',
    caseSensitive: false,
  );
  static const Set<String> _secretKeys = {
    'password',
    'new_password',
    'access_token',
    'refresh_token',
    'temp_token',
    'authorization',
    'otp',
    'code',
    'id_token',
  };

  void debug(String message, [Map<String, Object?>? context]) =>
      _log(LogLevel.debug, message, context: context);

  void info(String message, [Map<String, Object?>? context]) =>
      _log(LogLevel.info, message, context: context);

  void warn(
    String message, [
    Map<String, Object?>? context,
    Object? error,
    StackTrace? stackTrace,
  ]) =>
      _log(
        LogLevel.warning,
        message,
        context: context,
        error: error,
        stackTrace: stackTrace,
      );

  void error(
    String message, [
    Object? error,
    StackTrace? stackTrace,
    Map<String, Object?>? context,
  ]) =>
      _log(
        LogLevel.error,
        message,
        context: context,
        error: error,
        stackTrace: stackTrace,
      );

  void _log(
    LogLevel level,
    String message, {
    Map<String, Object?>? context,
    Object? error,
    StackTrace? stackTrace,
  }) {
    if (level.index < minLevel.index) return;
    if (kReleaseMode && level == LogLevel.debug) return;

    final sanitizedMessage = message.replaceAll(_bearerPattern, 'Bearer [REDACTED]');
    final sanitizedContext =
        context == null ? '' : ' ${_sanitizeMap(context)}';
    final errorPart = error == null ? '' : ' | err=$error';
    debugPrint('[$tag:${level.name.toUpperCase()}] $sanitizedMessage$sanitizedContext$errorPart');
    if (stackTrace != null && !kReleaseMode) {
      debugPrint(stackTrace.toString());
    }
  }

  static Map<String, Object?> _sanitizeMap(Map<String, Object?> input) {
    return input.map((key, value) {
      if (_secretKeys.contains(key.toLowerCase())) {
        return MapEntry(key, '[REDACTED]');
      }
      if (value is String) {
        return MapEntry(
          key,
          value.replaceAll(_bearerPattern, 'Bearer [REDACTED]'),
        );
      }
      if (value is Map<String, Object?>) {
        return MapEntry(key, _sanitizeMap(value));
      }
      return MapEntry(key, value);
    });
  }
}
