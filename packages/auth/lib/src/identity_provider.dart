import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_sign_in/google_sign_in.dart';

export 'package:google_sign_in/google_sign_in.dart'
    show GoogleSignInException, GoogleSignInExceptionCode;

/// Abstraction hiding Firebase/Google SDKs behind a testable interface so apps run locally
/// without external identity configuration.
abstract interface class IdentityProvider {
  Future<Result<TokenSessionDto, AppFailure>> signInWithGoogle({
    required String emailHint,
    RenterType? renterType,
    String? name,
  });

  Future<Result<void, AppFailure>> requestEmailOtp(String email);

  Future<Result<TokenSessionDto, AppFailure>> verifyEmailOtp({
    required String email,
    required String code,
    String? name,
    RenterType renterType = RenterType.externalIndividual,
  });

  Future<Result<void, AppFailure>> requestPhoneOtp(String phone);

  Future<Result<TokenSessionDto, AppFailure>> verifyPhoneOtp({
    required String phone,
    required String code,
    String? name,
    RenterType renterType = RenterType.externalIndividual,
  });

  Future<void> signOut();
}

/// Tokens returned by interactive Google Sign-In across mobile and web.
class GoogleOAuthTokens {
  const GoogleOAuthTokens({
    this.idToken,
    this.accessToken,
    this.displayName,
  });

  final String? idToken;
  final String? accessToken;
  final String? displayName;
}

/// Platform Google Sign-In SDK adapter so [GoogleOAuthIdentityProvider] is unit-testable.
abstract interface class GoogleOAuthSignInClient {
  Future<GoogleOAuthTokens> signIn({required String clientId});
  Future<void> signOut();
}

/// Default Google Sign-In adapter using `google_sign_in ^7.2.0` for Web & Android/iOS.
class PluginGoogleOAuthSignInClient implements GoogleOAuthSignInClient {
  static Future<void>? _initFuture;
  static bool _hasInitialized = false;

  Future<void> _ensureInitialized(String clientId) async {
    if (_initFuture == null) {
      final future = GoogleSignIn.instance.initialize(
        clientId: kIsWeb ? clientId : null,
        serverClientId: kIsWeb ? null : clientId,
      );
      _initFuture = future;
      try {
        await future;
        _hasInitialized = true;
      } catch (_) {
        _initFuture = null;
        _hasInitialized = false;
        rethrow;
      }
    } else {
      await _initFuture;
    }
  }

  @override
  Future<GoogleOAuthTokens> signIn({required String clientId}) async {
    await _ensureInitialized(clientId);
    if (GoogleSignIn.instance.supportsAuthenticate()) {
      final account = await GoogleSignIn.instance.authenticate(
        scopeHint: const <String>['email', 'profile'],
      );
      final idToken = account.authentication.idToken?.trim();
      if (idToken != null && idToken.isNotEmpty) {
        return GoogleOAuthTokens(
          idToken: idToken,
          displayName: account.displayName,
        );
      }
      final authz = await account.authorizationClient.authorizeScopes(
        const <String>['openid', 'email', 'profile'],
      );
      return GoogleOAuthTokens(
        accessToken: authz.accessToken,
        displayName: account.displayName,
      );
    }

    // Web (`google_sign_in_web`): popup OAuth2 access token verified server-side via tokeninfo/userinfo.
    final authz = await GoogleSignIn.instance.authorizationClient.authorizeScopes(
      const <String>['openid', 'email', 'profile'],
    );
    return GoogleOAuthTokens(accessToken: authz.accessToken);
  }

  @override
  Future<void> signOut() async {
    if (!_hasInitialized) return;
    await GoogleSignIn.instance.signOut();
  }
}

/// Local development identity adapter using backend dev endpoints or FakeApi.
class DevIdentityProvider implements IdentityProvider {
  const DevIdentityProvider(this._authRepository);

  final AuthRepository _authRepository;

  @override
  Future<Result<TokenSessionDto, AppFailure>> signInWithGoogle({
    required String emailHint,
    RenterType? renterType,
    String? name,
  }) {
    return _authRepository.signInWithDevProvider(
      provider: 'google',
      identifier: emailHint,
      renterType: renterType,
      name: name,
    );
  }

  @override
  Future<Result<void, AppFailure>> requestEmailOtp(String email) =>
      _authRepository.requestEmailOtp(email);

  @override
  Future<Result<TokenSessionDto, AppFailure>> verifyEmailOtp({
    required String email,
    required String code,
    String? name,
    RenterType renterType = RenterType.externalIndividual,
  }) =>
      _authRepository.verifyEmailOtp(
        email: email,
        code: code,
        name: name,
        renterType: renterType,
      );

  @override
  Future<Result<void, AppFailure>> requestPhoneOtp(String phone) =>
      _authRepository.requestPhoneOtp(phone);

  @override
  Future<Result<TokenSessionDto, AppFailure>> verifyPhoneOtp({
    required String phone,
    required String code,
    String? name,
    RenterType renterType = RenterType.externalIndividual,
  }) =>
      _authRepository.verifyPhoneOtp(
        phone: phone,
        code: code,
        name: name,
        renterType: renterType,
      );

  @override
  Future<void> signOut() async {}
}

/// Direct Google OAuth adapter supporting Web & Mobile while falling back to
/// [DevIdentityProvider] in FakeApi or unconfigured local dev environments.
class GoogleOAuthIdentityProvider implements IdentityProvider {
  GoogleOAuthIdentityProvider({
    required AuthRepository authRepository,
    required AppEnv env,
    GoogleOAuthSignInClient? signInClient,
  })  : _authRepository = authRepository,
        _env = env,
        _signInClient = signInClient ?? PluginGoogleOAuthSignInClient(),
        _devFallback = DevIdentityProvider(authRepository);

  final AuthRepository _authRepository;
  final AppEnv _env;
  final GoogleOAuthSignInClient _signInClient;
  final DevIdentityProvider _devFallback;

  Future<String> _resolveGoogleClientId() async {
    final defineId = _env.googleOauthClientId.trim();
    if (defineId.isNotEmpty) return defineId;

    final configRes = await _authRepository.getGoogleOAuthConfig();
    final cfg = configRes.getOrNull;
    if (cfg != null && cfg.enabled && (cfg.clientId ?? '').trim().isNotEmpty) {
      return cfg.clientId!.trim();
    }
    return '';
  }

  @override
  Future<Result<TokenSessionDto, AppFailure>> signInWithGoogle({
    required String emailHint,
    RenterType? renterType,
    String? name,
  }) async {
    if (_env.useFakeApi) {
      return _devFallback.signInWithGoogle(
        emailHint: emailHint,
        renterType: renterType,
        name: name,
      );
    }

    final clientId = await _resolveGoogleClientId();
    if (clientId.isEmpty) {
      if (_env.isLocal && _env.authMode == AuthMode.dev) {
        return _devFallback.signInWithGoogle(
          emailHint: emailHint,
          renterType: renterType,
          name: name,
        );
      }
      return const Result.err(
        ValidationFailure(
          message:
              'Google Sign-In is not configured yet. Set GOOGLE_OAUTH_CLIENT_ID on the server.',
        ),
      );
    }

    try {
      final tokens = await _signInClient.signIn(clientId: clientId);
      final hasId = (tokens.idToken ?? '').trim().isNotEmpty;
      final hasAccess = (tokens.accessToken ?? '').trim().isNotEmpty;
      if (!hasId && !hasAccess) {
        return const Result.err(
          UnauthenticatedFailure(
            message: 'Google Sign-In did not return a valid token.',
          ),
        );
      }
      return await _authRepository.exchangeGoogleToken(
        idToken: tokens.idToken,
        accessToken: tokens.accessToken,
        renterType: renterType,
        name: name ?? tokens.displayName,
      );
    } on GoogleSignInException catch (exc) {
      final message = switch (exc.code) {
        GoogleSignInExceptionCode.canceled => 'Google sign-in was cancelled.',
        GoogleSignInExceptionCode.clientConfigurationError =>
          'Google OAuth Client ID is invalid or not authorized for this origin/app.',
        GoogleSignInExceptionCode.uiUnavailable =>
          'Allow the Google sign-in popup in your browser and try again.',
        _ => exc.description ?? 'Unable to complete Google sign-in.',
      };
      return Result.err(
        exc.code == GoogleSignInExceptionCode.canceled ||
                exc.code == GoogleSignInExceptionCode.clientConfigurationError ||
                exc.code == GoogleSignInExceptionCode.uiUnavailable
            ? ValidationFailure(message: message)
            : UnauthenticatedFailure(message: message),
      );
    } catch (_) {
      return const Result.err(
        UnauthenticatedFailure(
          message: 'Google sign-in could not be completed. Please try again.',
        ),
      );
    }
  }

  @override
  Future<Result<void, AppFailure>> requestEmailOtp(String email) =>
      _devFallback.requestEmailOtp(email);

  @override
  Future<Result<TokenSessionDto, AppFailure>> verifyEmailOtp({
    required String email,
    required String code,
    String? name,
    RenterType renterType = RenterType.externalIndividual,
  }) =>
      _devFallback.verifyEmailOtp(
        email: email,
        code: code,
        name: name,
        renterType: renterType,
      );

  @override
  Future<Result<void, AppFailure>> requestPhoneOtp(String phone) =>
      _devFallback.requestPhoneOtp(phone);

  @override
  Future<Result<TokenSessionDto, AppFailure>> verifyPhoneOtp({
    required String phone,
    required String code,
    String? name,
    RenterType renterType = RenterType.externalIndividual,
  }) =>
      _devFallback.verifyPhoneOtp(
        phone: phone,
        code: code,
        name: name,
        renterType: renterType,
      );

  @override
  Future<void> signOut() async {
    try {
      await _signInClient.signOut();
    } catch (_) {
      // Best-effort sign-out from Google client cache.
    }
  }
}
