import 'dart:async';

import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

/// HTTP configuration for SJB Venue Hub API client.
@immutable
class ApiConfig {
  const ApiConfig({
    required this.baseUrl,
    this.useFakeApi = true,
    this.connectTimeout = const Duration(seconds: 12),
    this.receiveTimeout = const Duration(seconds: 20),
    this.enableDebugLogs = !kReleaseMode,
    this.maxRetries = 2,
  });

  factory ApiConfig.fromEnv(AppEnv env) => ApiConfig(
        baseUrl: env.apiBaseUrl,
        useFakeApi: env.useFakeApi,
        enableDebugLogs: !env.isProduction && !kReleaseMode,
      );

  final String baseUrl;
  final bool useFakeApi;
  final Duration connectTimeout;
  final Duration receiveTimeout;
  final bool enableDebugLogs;
  final int maxRetries;

  /// Origin base URL with `/api/v1` and trailing slashes stripped.
  String get originBaseUrl => normalizeOriginBaseUrl(baseUrl);

  /// Normalizes relative or leaked localhost asset/proxy URLs against [originBaseUrl].
  String normalizeAssetUrl(String url) =>
      normalizeRemoteUrl(url, originBaseUrl: originBaseUrl);
}

/// Generates a unique `Idempotency-Key` UUID v4 per submit attempt.
const Uuid _uuid = Uuid();
String newIdempotencyKey() => _uuid.v4();

/// Builds a configured [Dio] instance with retry, debug-safe logging, and error mapping.
abstract final class DioFactory {
  static Dio create(
    ApiConfig config, {
    AppLogger logger = const AppLogger(tag: 'HTTP'),
    List<Interceptor> extraInterceptors = const [],
  }) {
    final dio = Dio(
      BaseOptions(
        baseUrl: config.baseUrl,
        connectTimeout: config.connectTimeout,
        receiveTimeout: config.receiveTimeout,
        headers: const {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
        },
      ),
    );

    dio.interceptors.addAll([
      ...extraInterceptors,
      _V1PathDeduplicationInterceptor(),
      _RetryInterceptor(dio: dio, maxRetries: config.maxRetries),
      if (config.enableDebugLogs) _RedactingLogInterceptor(logger: logger),
    ]);

    return dio;
  }

  /// Maps any [DioException] into a canonical [AppFailure].
  static AppFailure mapDioError(DioException error) {
    if (error.type == DioExceptionType.connectionError ||
        error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.sendTimeout) {
      return const NetworkFailure();
    }

    final response = error.response;
    final data = response?.data;
    if (data is Map<String, dynamic>) {
      return AppFailure.fromApiEnvelope(data, statusCode: response?.statusCode);
    }
    if (data is Map) {
      return AppFailure.fromApiEnvelope(
        data.map((k, v) => MapEntry(k.toString(), v)),
        statusCode: response?.statusCode,
      );
    }
    return UnexpectedFailure(
      message: error.message ?? 'Request failed.',
      statusCode: response?.statusCode ?? 500,
    );
  }
}

class _V1PathDeduplicationInterceptor extends Interceptor {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final normalizedBase = options.baseUrl.replaceFirst(RegExp(r'/+$'), '');
    if (normalizedBase.endsWith('/api/v1')) {
      if (options.path.startsWith('/api/v1/')) {
        options.path = options.path.substring('/api/v1'.length);
      } else if (options.path == '/healthz' || options.path == '/readyz') {
        options.baseUrl =
            normalizedBase.substring(0, normalizedBase.length - '/api/v1'.length);
      }
    }
    handler.next(options);
  }
}

class _RetryInterceptor extends Interceptor {
  _RetryInterceptor({required this.dio, required this.maxRetries});

  final Dio dio;
  final int maxRetries;

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final method = err.requestOptions.method.toUpperCase();
    final isIdempotentMethod =
        method == 'GET' || method == 'HEAD' || err.requestOptions.headers.containsKey('Idempotency-Key');
    final status = err.response?.statusCode;
    final isTransient = err.type == DioExceptionType.connectionTimeout ||
        err.type == DioExceptionType.receiveTimeout ||
        status == 502 ||
        status == 503 ||
        status == 504;

    final attempt = (err.requestOptions.extra['_retryCount'] as int?) ?? 0;
    if (isIdempotentMethod && isTransient && attempt < maxRetries) {
      err.requestOptions.extra['_retryCount'] = attempt + 1;
      await Future<void>.delayed(Duration(milliseconds: 250 * (attempt + 1)));
      try {
        final response = await dio.fetch<dynamic>(err.requestOptions);
        handler.resolve(response);
        return;
      } on DioException catch (retryErr) {
        handler.next(retryErr);
        return;
      }
    }

    handler.next(err);
  }
}

class _RedactingLogInterceptor extends Interceptor {
  _RedactingLogInterceptor({required this.logger});

  final AppLogger logger;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    logger.debug('--> ${options.method} ${options.path}');
    handler.next(options);
  }

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    logger.debug('<-- ${response.statusCode} ${response.requestOptions.path}');
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    logger.warn(
      '<-- ERR ${err.response?.statusCode ?? err.type.name} ${err.requestOptions.path}',
    );
    handler.next(err);
  }
}
