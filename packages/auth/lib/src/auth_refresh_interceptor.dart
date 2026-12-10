import 'dart:async';

import 'package:auth/src/token_storage.dart';
import 'package:dio/dio.dart';

typedef TokenRefreshCallback = Future<StoredTokens?> Function(
  String refreshToken,
);
typedef RefreshFailureCallback = Future<void> Function();

/// Dio interceptor that attaches the bearer token and coalesces concurrent 401 refreshes
/// behind a single-flight [Completer], retrying queued requests once refreshed or logging out.
class AuthRefreshInterceptor extends Interceptor {
  AuthRefreshInterceptor({
    required this.dio,
    required this.storage,
    required this.onRefreshToken,
    required this.onRefreshFailed,
  });

  final Dio dio;
  final TokenStorage storage;
  final TokenRefreshCallback onRefreshToken;
  final RefreshFailureCallback onRefreshFailed;

  Completer<String?>? _refreshCompleter;

  static const String _retriedExtraKey = '_auth_retried';

  bool _isAuthEndpoint(RequestOptions options) {
    final p = options.path;
    return p.contains('/auth/refresh') ||
        p.contains('/auth/login') ||
        p.contains('/staff/auth/login') ||
        p.contains('/staff/auth/2fa/verify');
  }

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (!_isAuthEndpoint(options)) {
      final token = await storage.readAccessToken();
      if (token != null && token.isNotEmpty) {
        options.headers['Authorization'] = 'Bearer $token';
      }
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final status = err.response?.statusCode;
    final alreadyRetried = err.requestOptions.extra[_retriedExtraKey] == true;
    if (status != 401 || alreadyRetried || _isAuthEndpoint(err.requestOptions)) {
      handler.next(err);
      return;
    }

    final newAccessToken = await _coalescedRefresh();
    if (newAccessToken == null || newAccessToken.isEmpty) {
      await storage.clear();
      await onRefreshFailed();
      handler.next(err);
      return;
    }

    final retryOptions = err.requestOptions;
    retryOptions.extra[_retriedExtraKey] = true;
    retryOptions.headers['Authorization'] = 'Bearer $newAccessToken';

    try {
      final response = await dio.fetch<dynamic>(retryOptions);
      handler.resolve(response);
    } on DioException catch (retryErr) {
      handler.next(retryErr);
    }
  }

  Future<String?> _coalescedRefresh() async {
    final existing = _refreshCompleter;
    if (existing != null) {
      return existing.future;
    }

    final completer = Completer<String?>();
    _refreshCompleter = completer;

    try {
      final refreshToken = await storage.readRefreshToken();
      if (refreshToken == null || refreshToken.isEmpty) {
        completer.complete(null);
        return null;
      }
      final updated = await onRefreshToken(refreshToken);
      if (updated == null) {
        completer.complete(null);
        return null;
      }
      await storage.saveTokens(updated);
      completer.complete(updated.accessToken);
    } catch (_) {
      completer.complete(null);
    } finally {
      _refreshCompleter = null;
    }
    return completer.future;
  }
}
