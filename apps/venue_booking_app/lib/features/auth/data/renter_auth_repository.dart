import 'dart:convert';

import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';
import 'package:venue_booking_app/features/auth/domain/auth_models.dart';

/// Sanitizes any `from` redirect target so open-redirect URLs are impossible.
String sanitizeAuthReturnRoute(String? raw, {String fallback = '/explore'}) {
  if (raw == null || raw.trim().isEmpty) return fallback;
  final decoded = Uri.decodeComponent(raw).trim();
  if (!decoded.startsWith('/') || decoded.startsWith('//')) return fallback;
  if (decoded.startsWith('/login') ||
      decoded.startsWith('/otp') ||
      decoded.startsWith('/set-password') ||
      decoded.startsWith('/splash')) {
    return fallback;
  }
  return decoded;
}

String formatFailureHumanely(AppFailure failure) {
  if (failure is RateLimitedFailure) {
    final secs = failure.retryAfterSeconds;
    if (secs != null && secs > 0) {
      return 'Too many attempts. Please wait $secs seconds and try again.';
    }
    return 'Too many attempts. Please pause briefly and try again.';
  }
  if (failure is AccountBlockedFailure) {
    return 'This account is currently paused. Please contact the campus administration office.';
  }
  if (failure is OtpFailure) {
    return failure.message;
  }
  if (failure is NetworkFailure || failure is OfflineFailure) {
    return 'Unable to reach SJB Venue Hub right now. Check your connection and try again.';
  }
  return failure.message;
}

final renterProfileOverridesProvider =
    StateProvider<Map<String, RenterProfileDraft>>((ref) => const {});

/// Returns the active signed-in renter merged with any locally completed onboarding fields.
final effectiveRenterUserProvider = Provider<AuthUserDto?>((ref) {
  final auth = ref.watch(authControllerProvider);
  final user = auth.user;
  if (user == null) return null;

  final inMemory = ref.watch(renterProfileOverridesProvider)[user.id];
  final prefs = ref.watch(sharedPreferencesProvider);
  final storedRaw = prefs.getString('sjb_renter_profile_${user.id}');
  RenterProfileDraft? stored;
  if (storedRaw != null && storedRaw.isNotEmpty) {
    try {
      stored = RenterProfileDraft.fromJson(
        (jsonDecode(storedRaw) as Map).cast<String, dynamic>(),
      );
    } catch (_) {
      stored = null;
    }
  }
  final draft = inMemory ?? stored;
  if (draft == null) return user;

  return AuthUserDto(
    id: user.id,
    name: draft.name.isNotEmpty ? draft.name : user.name,
    email: user.email,
    phone: user.phone,
    roleType: user.roleType,
    renterType: draft.renterType,
    isVerified: user.isVerified,
    locale: user.locale,
    organisationName: draft.organisationName ?? user.organisationName,
    profession: draft.profession ?? user.profession,
    gstin: draft.gstin ?? user.gstin,
    billingStateCode: user.billingStateCode,
  );
});

final renterAuthControllerProvider =
    NotifierProvider<RenterAuthController, RenterAuthActionState>(
  RenterAuthController.new,
);

class RenterAuthController extends Notifier<RenterAuthActionState> {
  @override
  RenterAuthActionState build() => const RenterAuthActionState();

  AuthRepository get _authRepo => ref.read(authRepositoryProvider);
  TokenStorage get _tokenStorage => ref.read(tokenStorageProvider);
  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);
  AppEnv get _env => ref.read(appEnvProvider);

  bool isProfileOnboarded(AuthUserDto user) {
    final flag = _prefs.getBool('sjb_profile_onboarded_${user.id}') ?? false;
    if (flag) return true;
    final hasOrgOrProf = (user.organisationName ?? '').trim().isNotEmpty ||
        (user.profession ?? '').trim().isNotEmpty;
    return user.name.trim().isNotEmpty && hasOrgOrProf;
  }

  Future<bool> signInWithGoogle({
    RenterType renterType = RenterType.externalOrganisation,
  }) async {
    state = state.copyWith(isBusy: true, clearError: true);
    final ok = await ref
        .read(authControllerProvider.notifier)
        .signInWithGoogle(renterType: renterType);
    if (!ok) {
      final err = ref.read(authControllerProvider).error;
      state = state.copyWith(
        isBusy: false,
        errorMessage:
            err != null ? formatFailureHumanely(err) : 'Google sign-in failed.',
      );
      return false;
    }
    final user = ref.read(authControllerProvider).user;
    final needsOnboarding = user != null && !isProfileOnboarded(user);
    state = state.copyWith(
      isBusy: false,
      needsProfileOnboarding: needsOnboarding,
      needsPasswordSetup: false,
    );
    return true;
  }

  Future<bool> signInDemoAccount() async {
    state = state.copyWith(isBusy: true, clearError: true);
    // Uses canonical seeded renter account ('renter.org@example.com').
    final ok = await ref.read(authControllerProvider.notifier).signInWithGoogle();
    if (!ok) {
      final err = ref.read(authControllerProvider).error;
      state = state.copyWith(
        isBusy: false,
        errorMessage:
            err != null ? formatFailureHumanely(err) : 'Demo sign-in failed.',
      );
      return false;
    }
    final user = ref.read(authControllerProvider).user;
    if (user != null) {
      await _prefs.setBool('sjb_profile_onboarded_${user.id}', true);
    }
    state = state.copyWith(
      isBusy: false,
      needsProfileOnboarding: false,
      needsPasswordSetup: false,
    );
    return true;
  }

  Future<bool> requestOtp({
    required OtpChannel channel,
    required String identifier,
  }) async {
    state = state.copyWith(isBusy: true, clearError: true);
    final res = channel == OtpChannel.phone
        ? await _authRepo.requestPhoneOtp(identifier)
        : await _authRepo.requestEmailOtp(identifier);
    return res.fold(
      ok: (_) {
        state = state.copyWith(isBusy: false);
        return true;
      },
      err: (failure) {
        state = state.copyWith(
          isBusy: false,
          errorMessage: formatFailureHumanely(failure),
        );
        return false;
      },
    );
  }

  Future<bool> verifyOtp({
    required OtpChannel channel,
    required String identifier,
    required String code,
    RenterType renterType = RenterType.externalIndividual,
  }) async {
    state = state.copyWith(isBusy: true, clearError: true);
    final res = channel == OtpChannel.phone
        ? await _authRepo.verifyPhoneOtp(
            phone: identifier,
            code: code,
            renterType: renterType,
          )
        : await _authRepo.verifyEmailOtp(
            email: identifier,
            code: code,
            renterType: renterType,
          );

    return res.fold(
      ok: (session) async {
        await _persistAndRestoreSession(session);
        final hasPasswordSet =
            _prefs.getBool('sjb_password_set_${session.user.id}') ?? false;
        final needsPassword = session.needsPasswordSetup ||
            (channel == OtpChannel.email && !hasPasswordSet);
        final needsOnboarding = !isProfileOnboarded(session.user);
        state = state.copyWith(
          isBusy: false,
          needsPasswordSetup: needsPassword,
          needsProfileOnboarding: needsOnboarding,
        );
        return true;
      },
      err: (failure) {
        state = state.copyWith(
          isBusy: false,
          errorMessage: formatFailureHumanely(failure),
        );
        return false;
      },
    );
  }

  Future<bool> loginWithPassword({
    required String email,
    required String password,
  }) async {
    state = state.copyWith(isBusy: true, clearError: true);
    final res = await _authRepo.loginRenterWithPassword(
      identifier: email,
      password: password,
    );
    return res.fold(
      ok: (session) async {
        await _persistAndRestoreSession(session);
        final needsOnboarding = !isProfileOnboarded(session.user);
        state = state.copyWith(
          isBusy: false,
          needsPasswordSetup: false,
          needsProfileOnboarding: needsOnboarding,
        );
        return true;
      },
      err: (failure) {
        state = state.copyWith(
          isBusy: false,
          errorMessage: formatFailureHumanely(failure),
        );
        return false;
      },
    );
  }

  Future<bool> setPassword(String password) async {
    state = state.copyWith(isBusy: true, clearError: true);
    final user = ref.read(authControllerProvider).user;
    if (!_env.useFakeApi) {
      try {
        await ref.read(dioProvider).post<Map<String, dynamic>>(
          '/auth/password/set',
          data: {'password': password},
        );
      } on Exception {
        state = state.copyWith(
          isBusy: false,
          errorMessage: 'Unable to save password right now. Please try again.',
        );
        return false;
      }
    }
    if (user != null) {
      await _prefs.setBool('sjb_password_set_${user.id}', true);
    }
    state = state.copyWith(isBusy: false, needsPasswordSetup: false);
    return true;
  }

  Future<bool> completeProfileOnboarding(RenterProfileDraft draft) async {
    state = state.copyWith(isBusy: true, clearError: true);
    final user = ref.read(authControllerProvider).user;
    if (user != null) {
      await _prefs.setString(
        'sjb_renter_profile_${user.id}',
        jsonEncode(draft.toJson()),
      );
      await _prefs.setBool('sjb_profile_onboarded_${user.id}', true);
      final current = Map<String, RenterProfileDraft>.from(
        ref.read(renterProfileOverridesProvider),
      );
      current[user.id] = draft;
      ref.read(renterProfileOverridesProvider.notifier).state = current;
    }
    state = state.copyWith(isBusy: false, needsProfileOnboarding: false);
    return true;
  }

  Future<String> fetchPolicyBody(String key) async {
    if (!_env.useFakeApi) {
      try {
        final res = await ref.read(dioProvider).get<Map<String, dynamic>>(
              '/content/${Uri.encodeComponent(key)}',
            );
        final content = res.data?['content'];
        if (content is Map<String, dynamic>) {
          final body = content['body'] ?? content['markdown'] ?? content['text'];
          if (body is String && body.trim().isNotEmpty) {
            return body;
          }
        }
      } catch (_) {
        // Fall through to institutional policy text.
      }
    }
    return _defaultPolicyCopy(key);
  }

  Future<void> _persistAndRestoreSession(TokenSessionDto session) async {
    await _tokenStorage.saveTokens(
      StoredTokens(
        accessToken: session.accessToken,
        refreshToken: session.refreshToken,
      ),
    );
    await ref.read(authControllerProvider.notifier).restoreSession();
  }

  String _defaultPolicyCopy(String key) {
    return switch (key) {
      'privacy' =>
        'SJB Institute of Technology collects organiser contact details, identification, and billing GSTIN strictly to verify external venue bookings, coordinate campus access passes, and issue GST tax invoices. Uploaded documents are stored in private institutional storage and never shared with third-party marketers.',
      'cancellation' =>
        'Cancellations requested 7 days (168 hours) or more before the event start receive a 100% rental refund. Cancellations between 48 hours and 7 days receive a 50% rental refund. Cancellations within 48 hours carry no rental refund. Refundable security deposits are returned in full after inspection.',
      _ =>
        'External organisations and individuals booking campus venues at SJB Institute of Technology agree to adhere to approved event timings (IST), capacity limits, campus quiet hours (20:00 IST), and equipment inspection guidelines. Provisional holds expire automatically if payment is not completed within the stated window.',
    };
  }
}
