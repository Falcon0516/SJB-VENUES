import 'dart:async';

import 'package:api_client/api_client.dart';
import 'package:auth/src/identity_provider.dart';
import 'package:auth/src/token_storage.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum AuthStatus { unknown, signedOut, twoFactorPending, authenticated }

@immutable
class AuthState {
  const AuthState({
    required this.status,
    this.user,
    this.staffMe,
    this.tempToken,
    this.isBusy = false,
    this.error,
  });

  const AuthState.initial() : this(status: AuthStatus.unknown);
  const AuthState.signedOut({AppFailure? error})
      : this(status: AuthStatus.signedOut, error: error);

  final AuthStatus status;
  final AuthUserDto? user;
  final StaffMeDto? staffMe;
  final String? tempToken;
  final bool isBusy;
  final AppFailure? error;

  bool get isSignedIn => status == AuthStatus.authenticated && user != null;
  bool get isStaff => isSignedIn && user!.roleType == UserRoleType.staff;
  bool get isRenter => isSignedIn && user!.roleType == UserRoleType.renter;

  bool hasPermission(String permission) =>
      staffMe?.hasPermission(permission) ?? false;

  bool hasAnyPermission(Iterable<String> permissions) =>
      staffMe?.hasAnyPermission(permissions) ?? false;

  bool canAccessVenue(String venueId) {
    final assigned = staffMe?.assignedVenueIds;
    if (assigned == null) return isStaff;
    return assigned.contains(venueId);
  }

  AuthState copyWith({
    AuthStatus? status,
    AuthUserDto? user,
    StaffMeDto? staffMe,
    String? tempToken,
    bool? isBusy,
    AppFailure? error,
    bool clearError = false,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: user ?? this.user,
      staffMe: staffMe ?? this.staffMe,
      tempToken: tempToken ?? this.tempToken,
      isBusy: isBusy ?? this.isBusy,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

final tokenStorageProvider = Provider<TokenStorage>(
  (ref) => SecureTokenStorage(),
);

final expectedRoleTypeProvider = Provider<UserRoleType?>((ref) => null);
final authAppScopeProvider = Provider<String?>((ref) => null);

final googleSignInClientProvider = Provider<GoogleOAuthSignInClient>(
  (ref) => PluginGoogleOAuthSignInClient(),
);

final identityProvider = Provider<IdentityProvider>(
  (ref) => GoogleOAuthIdentityProvider(
    authRepository: ref.watch(authRepositoryProvider),
    env: ref.watch(appEnvProvider),
    signInClient: ref.watch(googleSignInClientProvider),
  ),
);

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

/// Listenable bridge so `go_router`'s `refreshListenable` updates routes automatically.
final authRefreshListenableProvider = Provider<ValueNotifier<AuthState>>((ref) {
  final notifier = ValueNotifier<AuthState>(ref.read(authControllerProvider));
  ref
    ..listen(authControllerProvider, (_, next) => notifier.value = next)
    ..onDispose(notifier.dispose);
  return notifier;
});

class AuthController extends Notifier<AuthState> {
  AuthController({
    UserRoleType? expectedRoleType,
    String? appScope,
  })  : _constructorExpectedRoleType = expectedRoleType,
        _constructorAppScope = appScope;

  final UserRoleType? _constructorExpectedRoleType;
  final String? _constructorAppScope;

  @override
  AuthState build() => const AuthState.signedOut();

  TokenStorage get _storage => ref.read(tokenStorageProvider);
  AuthRepository get _authRepo => ref.read(authRepositoryProvider);
  IdentityProvider get _identity => ref.read(identityProvider);
  UserRoleType? get _expectedRoleType =>
      _constructorExpectedRoleType ?? ref.read(expectedRoleTypeProvider);
  String? get _appScope =>
      _constructorAppScope ?? ref.read(authAppScopeProvider);

  Future<void> restoreSession({bool expectStaff = false}) async {
    final refreshToken = await _storage.readRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) {
      state = const AuthState.signedOut();
      return;
    }
    final res = await _authRepo.refreshSession(
      refreshToken,
      appScope: _appScope,
    );
    await res.fold(
      ok: (session) async {
        final expected = _expectedRoleType;
        if (expected != null && session.user.roleType != expected) {
          await _storage.clear();
          state = const AuthState.signedOut();
          return;
        }
        await _completeSession(session, loadStaff: expectStaff);
      },
      err: (_) async {
        await _storage.clear();
        state = const AuthState.signedOut();
      },
    );
  }

  Future<bool> signInWithGoogle({
    String emailHint = 'renter.org@example.com',
    RenterType renterType = RenterType.externalOrganisation,
  }) async {
    state = state.copyWith(isBusy: true, clearError: true);
    final res = await _identity.signInWithGoogle(
      emailHint: emailHint,
      renterType: renterType,
    );
    return res.fold(
      ok: (session) async => _completeSession(session),
      err: (failure) {
        state = state.copyWith(isBusy: false, error: failure);
        return false;
      },
    );
  }

  Future<bool> signInStaff({
    required String email,
    required String password,
  }) async {
    state = state.copyWith(isBusy: true, clearError: true);
    final res = await _authRepo.loginStaff(email: email, password: password);
    return res.fold(
      ok: (challenge) {
        state = AuthState(
          status: AuthStatus.twoFactorPending,
          tempToken: challenge.tempToken,
        );
        return true;
      },
      err: (failure) {
        state = state.copyWith(isBusy: false, error: failure);
        return false;
      },
    );
  }

  Future<bool> verifyStaffTwoFactor(String code) async {
    final temp = state.tempToken;
    if (temp == null) return false;
    state = state.copyWith(isBusy: true, clearError: true);
    final res = await _authRepo.verifyStaffTwoFactor(
      tempToken: temp,
      code: code,
    );
    return res.fold(
      ok: (session) async => _completeSession(session, loadStaff: true),
      err: (failure) {
        state = state.copyWith(isBusy: false, error: failure);
        return false;
      },
    );
  }

  Future<bool> _completeSession(
    TokenSessionDto session, {
    bool loadStaff = false,
  }) async {
    final expected = _expectedRoleType;
    if (expected != null && session.user.roleType != expected) {
      await _storage.clear();
      state = const AuthState.signedOut();
      return false;
    }
    await _storage.saveTokens(
      StoredTokens(
        accessToken: session.accessToken,
        refreshToken: session.refreshToken,
      ),
    );
    StaffMeDto? staffMe;
    if (loadStaff || session.user.roleType == UserRoleType.staff) {
      final meRes = await _authRepo.fetchStaffMe();
      staffMe = meRes.getOrNull;
    }
    state = AuthState(
      status: AuthStatus.authenticated,
      user: session.user,
      staffMe: staffMe,
    );
    return true;
  }

  void resetToSignedOutLocally() {
    unawaited(_storage.clear());
    state = const AuthState.signedOut();
  }

  Future<void> logout() async {
    final refresh = await _storage.readRefreshToken();
    await _authRepo.logout(refreshToken: refresh);
    await _identity.signOut();
    await _storage.clear();
    state = const AuthState.signedOut();
  }
}
