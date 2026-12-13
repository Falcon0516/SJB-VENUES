import 'package:core/src/enums.dart';
import 'package:flutter/foundation.dart';

const Set<String> _loopbackOrContainerHosts = <String>{
  'localhost',
  '127.0.0.1',
  '0.0.0.0',
  'minio',
};

/// Strips trailing slashes and any `/api/v1` API prefix from [apiBaseUrl].
String normalizeOriginBaseUrl(String apiBaseUrl) {
  var trimmed = apiBaseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
  if (trimmed.endsWith('/api/v1')) {
    trimmed = trimmed.substring(0, trimmed.length - '/api/v1'.length);
    trimmed = trimmed.replaceFirst(RegExp(r'/+$'), '');
  }
  return trimmed;
}

/// Resolves relative paths and rewrites leaked local/Docker hosts (`localhost`,
/// `127.0.0.1`, `0.0.0.0`, `minio`) to match [originBaseUrl] (e.g. a Tailscale IP).
String normalizeRemoteUrl(
  String url, {
  required String originBaseUrl,
}) {
  final trimmed = url.trim();
  if (trimmed.isEmpty ||
      trimmed.startsWith('asset://') ||
      trimmed.startsWith('data:') ||
      trimmed.startsWith('private-docs://') ||
      trimmed.startsWith('uploaded://')) {
    return trimmed;
  }

  final origin = normalizeOriginBaseUrl(originBaseUrl);
  if (trimmed.startsWith('/')) {
    return origin.isEmpty ? trimmed : '$origin$trimmed';
  }

  final uri = Uri.tryParse(trimmed);
  final originUri = Uri.tryParse(origin);
  if (uri == null ||
      !uri.hasScheme ||
      originUri == null ||
      !originUri.hasAuthority ||
      originUri.host.isEmpty) {
    return trimmed;
  }

  final rawHost = uri.host.toLowerCase();
  final targetHost = originUri.host.toLowerCase();
  final isOriginHttps = originUri.scheme.toLowerCase() == 'https';
  final isSameHost = rawHost == targetHost;
  final isLoopback = _loopbackOrContainerHosts.contains(rawHost);

  if (!isLoopback && !isSameHost) {
    return trimmed;
  }

  // Upgrade http:// same-host or loopback-mapped URLs to https:// on HTTPS origins
  // and strip raw backend/MinIO ports (:80, :8000, :9000) so reverse-proxied VPS
  // origins never trigger browser Mixed Content errors.
  if (isOriginHttps &&
      uri.scheme.toLowerCase() == 'http' &&
      (isSameHost || isLoopback)) {
    final strippedPort = (!uri.hasPort ||
            uri.port == 80 ||
            uri.port == 8000 ||
            uri.port == 9000)
        ? (originUri.hasPort ? originUri.port : null)
        : uri.port;
    return Uri(
      scheme: 'https',
      userInfo: uri.userInfo.isEmpty ? null : uri.userInfo,
      host: originUri.host,
      port: strippedPort,
      path: uri.path,
      query: uri.hasQuery ? uri.query : null,
      fragment: uri.hasFragment ? uri.fragment : null,
    ).toString();
  }

  if (isSameHost) {
    return trimmed;
  }

  // Keep distinct service ports (such as MinIO :9000) on HTTP origins while
  // rewriting the host, and mirror the origin scheme/port for :8000/default.
  final isDistinctServicePort =
      uri.hasPort && uri.port != 8000 && uri.port != originUri.port;
  if (isDistinctServicePort) {
    return uri.replace(host: originUri.host).toString();
  }

  return Uri(
    scheme: originUri.scheme,
    userInfo: uri.userInfo.isEmpty ? null : uri.userInfo,
    host: originUri.host,
    port: originUri.hasPort ? originUri.port : null,
    path: uri.path,
    query: uri.hasQuery ? uri.query : null,
    fragment: uri.hasFragment ? uri.fragment : null,
  ).toString();
}

@immutable
class AppEnv {
  const AppEnv({
    required this.apiBaseUrl,
    required this.environment,
    required this.authMode,
    required this.useFakeApi,
    this.googleOauthClientId = '',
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
    const googleClientIdValue = String.fromEnvironment('GOOGLE_OAUTH_CLIENT_ID');
    const sentryDsnValue = String.fromEnvironment('SENTRY_DSN');

    return AppEnv(
      apiBaseUrl: rawUrl,
      environment: AppEnvMode.fromWire(rawEnv),
      authMode: AuthMode.fromWire(rawAuthMode),
      useFakeApi: rawFakeApi,
      googleOauthClientId:
          googleClientIdValue.isEmpty ? '' : googleClientIdValue,
      sentryDsn: sentryDsnValue.isEmpty ? '' : sentryDsnValue,
      featureFlags: featureFlags,
    );
  }

  final String apiBaseUrl;
  final AppEnvMode environment;
  final AuthMode authMode;
  final bool useFakeApi;
  final String googleOauthClientId;
  final String sentryDsn;
  final Map<String, bool> featureFlags;

  /// Origin base URL with `/api/v1` and trailing slashes stripped.
  String get originBaseUrl => normalizeOriginBaseUrl(apiBaseUrl);

  /// Normalizes relative or leaked localhost asset/proxy URLs against [originBaseUrl].
  String normalizeAssetUrl(String url) =>
      normalizeRemoteUrl(url, originBaseUrl: originBaseUrl);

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
