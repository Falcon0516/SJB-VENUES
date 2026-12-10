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
  SecureTokenStorage({FlutterSecureStorage? secureStorage})
      : _secureStorage = secureStorage ?? const FlutterSecureStorage();

  static const String _accessKey = 'sjb_access_token';
  static const String _refreshKey = 'sjb_refresh_token';

  final FlutterSecureStorage _secureStorage;
  String? _inMemoryAccessToken;

  @override
  Future<String?> readAccessToken() async {
    if (_inMemoryAccessToken != null) return _inMemoryAccessToken;
    if (kIsWeb) return null;
    return _inMemoryAccessToken = await _secureStorage.read(key: _accessKey);
  }

  @override
  Future<String?> readRefreshToken() async {
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_refreshKey);
    }
    return _secureStorage.read(key: _refreshKey);
  }

  @override
  Future<void> saveTokens(StoredTokens tokens) async {
    _inMemoryAccessToken = tokens.accessToken;
    if (kIsWeb) {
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
    if (kIsWeb) {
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
