import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

@immutable
class StoredTokens {
  const StoredTokens({
    required this.accessToken,
    required this.refreshToken,
  });

  final String accessToken;
  final String refreshToken;
}

abstract interface class TokenStorage {
  Future<String?> readAccessToken();
  Future<String?> readRefreshToken();
  Future<void> saveTokens(StoredTokens tokens);
  Future<void> clear();
}

/// Secure token storage:
/// - Mobile/Desktop: `flutter_secure_storage` for both tokens.
/// - Web: access token stays strictly in memory; refresh token uses guarded web storage.
class SecureTokenStorage implements TokenStorage {
  SecureTokenStorage({
    FlutterSecureStorage? secureStorage,
    this.namespace = 'default',
    @visibleForTesting bool? isWebOverride,
  })  : _secureStorage = secureStorage ?? const FlutterSecureStorage(),
        _isWebOverride = isWebOverride;

  final String namespace;
  final FlutterSecureStorage _secureStorage;
  final bool? _isWebOverride;
  String? _inMemoryAccessToken;

  bool get _isWeb => _isWebOverride ?? kIsWeb;

  String get _accessKey => 'sjb_${namespace}_access_token';
  String get _refreshKey => 'sjb_${namespace}_refresh_token';

  @visibleForTesting
  String get accessStorageKey => _accessKey;

  @visibleForTesting
  String get refreshStorageKey => _refreshKey;

  @override
  Future<String?> readAccessToken() async {
    if (_inMemoryAccessToken != null) return _inMemoryAccessToken;
    if (_isWeb) return null;
    return _inMemoryAccessToken = await _secureStorage.read(key: _accessKey);
  }

  @override
  Future<String?> readRefreshToken() async {
    if (_isWeb) {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_refreshKey);
    }
    return _secureStorage.read(key: _refreshKey);
  }

  @override
  Future<void> saveTokens(StoredTokens tokens) async {
    _inMemoryAccessToken = tokens.accessToken;
    if (_isWeb) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_refreshKey, tokens.refreshToken);
      return;
    }
    await _secureStorage.write(key: _accessKey, value: tokens.accessToken);
    await _secureStorage.write(key: _refreshKey, value: tokens.refreshToken);
  }

  @override
  Future<void> clear() async {
    _inMemoryAccessToken = null;
    if (_isWeb) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_refreshKey);
      return;
    }
    await _secureStorage.delete(key: _accessKey);
    await _secureStorage.delete(key: _refreshKey);
  }
}

/// Pure in-memory token store for tests.
class MemoryTokenStorage implements TokenStorage {
  MemoryTokenStorage({StoredTokens? initial})
      : _access = initial?.accessToken,
        _refresh = initial?.refreshToken;

  String? _access;
  String? _refresh;

  @override
  Future<String?> readAccessToken() async => _access;

  @override
  Future<String?> readRefreshToken() async => _refresh;

  @override
  Future<void> saveTokens(StoredTokens tokens) async {
    _access = tokens.accessToken;
    _refresh = tokens.refreshToken;
  }

  @override
  Future<void> clear() async {
    _access = null;
    _refresh = null;
  }
}
