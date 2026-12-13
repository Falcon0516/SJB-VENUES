import 'package:api_client/src/http/http_common.dart';
import 'package:api_client/src/models/models.dart';
import 'package:api_client/src/repositories/repositories.dart';
import 'package:core/core.dart';
import 'package:dio/dio.dart';

/// Live HTTP implementation of [AuthRepository] backed by FastAPI `/api/v1/auth` and `/api/v1/staff`.
///
/// Uses an isolated [_authDio] (no `AuthRefreshInterceptor`) so `authRepositoryProvider`
/// never introduces a circular dependency on `dioProvider` during refresh interception.
class HttpAuthRepository implements AuthRepository {
  HttpAuthRepository({
    required Dio authDio,
    Dio Function()? readAppDio,
  })  : _authDio = authDio,
        _readAppDio = readAppDio;

  final Dio _authDio;
  final Dio Function()? _readAppDio;
  String? _lastAccessToken;

  TokenSessionDto _captureSession(dynamic data) {
    final session = TokenSessionDto.fromJson(asJsonMap(data));
    _lastAccessToken = session.accessToken;
    return session;
  }

  String _normalizeDevProvider(String provider) => switch (provider.trim()) {
        'firebase_google' => 'google',
        'firebase_phone' => 'phone',
        _ => provider.trim(),
      };

  @override
  Future<Result<TokenSessionDto, AppFailure>> signInWithDevProvider({
    required String provider,
    required String identifier,
    RenterType? renterType,
    String? name,
  }) =>
      guardHttpCall(() async {
        final tokenRes = await _authDio.post<dynamic>(
          resolveV1Path(_authDio, '/auth/dev/firebase-token'),
          data: {
            'provider': _normalizeDevProvider(provider),
            'identifier': identifier,
          },
        );
        final idToken = asJsonMap(tokenRes.data)['id_token'] as String;
        final res = await _authDio.post<dynamic>(
          resolveV1Path(_authDio, '/auth/firebase'),
          data: {
            'id_token': idToken,
            if (renterType != null) 'renter_type': renterType.wireValue,
            if (name != null) 'name': name,
          },
        );
        return _captureSession(res.data);
      });

  @override
  Future<Result<TokenSessionDto, AppFailure>> exchangeFirebaseToken({
    required String idToken,
    RenterType? renterType,
    String? name,
  }) =>
      guardHttpCall(() async {
        final res = await _authDio.post<dynamic>(
          resolveV1Path(_authDio, '/auth/firebase'),
          data: {
            'id_token': idToken,
            if (renterType != null) 'renter_type': renterType.wireValue,
            if (name != null) 'name': name,
          },
        );
        return _captureSession(res.data);
      });

  @override
  Future<Result<GoogleOAuthConfigDto, AppFailure>> getGoogleOAuthConfig() =>
      guardHttpCall(() async {
        final res = await _authDio.get<dynamic>(
          resolveV1Path(_authDio, '/auth/google/config'),
        );
        return GoogleOAuthConfigDto.fromJson(asJsonMap(res.data));
      });

  @override
  Future<Result<TokenSessionDto, AppFailure>> exchangeGoogleToken({
    String? idToken,
    String? accessToken,
    RenterType? renterType,
    String? name,
  }) =>
      guardHttpCall(() async {
        final res = await _authDio.post<dynamic>(
          resolveV1Path(_authDio, '/auth/google'),
          data: {
            if (idToken != null && idToken.isNotEmpty) 'id_token': idToken,
            if (accessToken != null && accessToken.isNotEmpty)
              'access_token': accessToken,
            if (renterType != null) 'renter_type': renterType.wireValue,
            if (name != null) 'name': name,
          },
        );
        return _captureSession(res.data);
      });

  @override
  Future<Result<void, AppFailure>> requestEmailOtp(String email) =>
      guardHttpCall(() async {
        await _authDio.post<dynamic>(
          resolveV1Path(_authDio, '/auth/email/request-otp'),
          data: {'email': email},
        );
      });

  @override
  Future<Result<TokenSessionDto, AppFailure>> verifyEmailOtp({
    required String email,
    required String code,
    String? name,
    RenterType renterType = RenterType.externalIndividual,
  }) =>
      guardHttpCall(() async {
        final res = await _authDio.post<dynamic>(
          resolveV1Path(_authDio, '/auth/email/verify-otp'),
          data: {
            'email': email,
            'code': code,
            if (name != null) 'name': name,
            'renter_type': renterType.wireValue,
          },
        );
        return _captureSession(res.data);
      });

  @override
  Future<Result<void, AppFailure>> requestPhoneOtp(String phone) =>
      guardHttpCall(() async {
        await _authDio.post<dynamic>(
          resolveV1Path(_authDio, '/auth/phone/request-otp'),
          data: {'phone': phone},
        );
      });

  @override
  Future<Result<TokenSessionDto, AppFailure>> verifyPhoneOtp({
    required String phone,
    required String code,
    String? name,
    RenterType renterType = RenterType.externalIndividual,
  }) =>
      guardHttpCall(() async {
        final res = await _authDio.post<dynamic>(
          resolveV1Path(_authDio, '/auth/phone/verify-otp'),
          data: {
            'phone': phone,
            'code': code,
            if (name != null) 'name': name,
            'renter_type': renterType.wireValue,
          },
        );
        return _captureSession(res.data);
      });

  @override
  Future<Result<TokenSessionDto, AppFailure>> loginRenterWithPassword({
    required String identifier,
    required String password,
  }) =>
      guardHttpCall(() async {
        final res = await _authDio.post<dynamic>(
          resolveV1Path(_authDio, '/auth/login'),
          data: {'identifier': identifier, 'password': password},
        );
        return _captureSession(res.data);
      });

  @override
  Future<Result<StaffLoginChallengeDto, AppFailure>> loginStaff({
    required String email,
    required String password,
  }) =>
      guardHttpCall(() async {
        final res = await _authDio.post<dynamic>(
          resolveV1Path(_authDio, '/staff/auth/login'),
          data: {'email': email, 'password': password},
        );
        return StaffLoginChallengeDto.fromJson(asJsonMap(res.data));
      });

  @override
  Future<Result<TokenSessionDto, AppFailure>> verifyStaffTwoFactor({
    required String tempToken,
    required String code,
  }) =>
      guardHttpCall(() async {
        final res = await _authDio.post<dynamic>(
          resolveV1Path(_authDio, '/staff/auth/2fa/verify'),
          data: {'temp_token': tempToken, 'code': code},
        );
        return _captureSession(res.data);
      });

  @override
  Future<Result<TokenSessionDto, AppFailure>> refreshSession(
    String refreshToken, {
    String? appScope,
  }) =>
      guardHttpCall(() async {
        final res = await _authDio.post<dynamic>(
          resolveV1Path(_authDio, '/auth/refresh'),
          data: {
            'refresh_token': refreshToken,
            if (appScope != null && appScope.trim().isNotEmpty)
              'app_scope': appScope.trim(),
          },
        );
        return _captureSession(res.data);
      });

  @override
  Future<Result<void, AppFailure>> logout({String? refreshToken}) =>
      guardHttpCall(() async {
        final token = _lastAccessToken;
        _lastAccessToken = null;
        await _authDio.post<dynamic>(
          resolveV1Path(_authDio, '/auth/logout'),
          data: {
            if (refreshToken != null) 'refresh_token': refreshToken,
          },
          options: token == null
              ? null
              : Options(headers: {'Authorization': 'Bearer $token'}),
        );
      });

  @override
  Future<Result<StaffMeDto, AppFailure>> fetchStaffMe() =>
      guardHttpCall(() async {
        final token = _lastAccessToken;
        if (token != null && token.isNotEmpty) {
          final res = await _authDio.get<dynamic>(
            resolveV1Path(_authDio, '/staff/me'),
            options: Options(headers: {'Authorization': 'Bearer $token'}),
          );
          return StaffMeDto.fromJson(asJsonMap(res.data));
        }

        final appDio = _readAppDio?.call() ?? _authDio;
        final res = await appDio.get<dynamic>(resolveV1Path(appDio, '/staff/me'));
        return StaffMeDto.fromJson(asJsonMap(res.data));
      });
}
