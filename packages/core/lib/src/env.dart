import 'package:core/src/enums.dart';
import 'package:flutter/foundation.dart';

@immutable
class AppEnv {
  const AppEnv({
    required this.apiBaseUrl,
    required this.environment,
    required this.authMode,
    required this.useFakeApi,
    this.sentryDsn = '',
    this.featureFlags = const <String, bool>{},
  });

  factory AppEnv.fromDartDefines({
    Map<String, bool> featureFlags = const <String, bool>{},
  }) {
    const rawUrl = String.fromEnvironment(
      'API_BASE_URL',
      defaultValue: 'http://localhost:8000/api/v1',
    );
    const rawEnv = String.fromEnvironment('ENV', defaultValue: 'local');
    const rawAuthMode = String.fromEnvironment('AUTH_MODE', defaultValue: 'dev');
    const rawFakeApi = bool.fromEnvironment('USE_FAKE_API', defaultValue: true);
    const sentryDsnValue = String.fromEnvironment('SENTRY_DSN');

    return AppEnv(
      apiBaseUrl: rawUrl,
      environment: AppEnvMode.fromWire(rawEnv),
      authMode: AuthMode.fromWire(rawAuthMode),
      useFakeApi: rawFakeApi,
      sentryDsn: sentryDsnValue.isEmpty ? '' : sentryDsnValue,
      featureFlags: featureFlags,
    );
  }

  final String apiBaseUrl;
  final AppEnvMode environment;
  final AuthMode authMode;
  final bool useFakeApi;
  final String sentryDsn;
  final Map<String, bool> featureFlags;

  bool get isLocal => environment == AppEnvMode.local;
  bool get isProduction => environment == AppEnvMode.production;
  bool flag(String key, {bool fallback = false}) =>
      featureFlags[key] ?? fallback;

  AppEnv copyWith({
    String? apiBaseUrl,
    AppEnvMode? environment,
    AuthMode? authMode,
    bool? useFakeApi,
    String? sentryDsn,
    Map<String, bool>? featureFlags,
  }) {
    return AppEnv(
      apiBaseUrl: apiBaseUrl ?? this.apiBaseUrl,
      environment: environment ?? this.environment,
      authMode: authMode ?? this.authMode,
      useFakeApi: useFakeApi ?? this.useFakeApi,
      sentryDsn: sentryDsn ?? this.sentryDsn,
      featureFlags: featureFlags ?? this.featureFlags,
    );
  }
}
