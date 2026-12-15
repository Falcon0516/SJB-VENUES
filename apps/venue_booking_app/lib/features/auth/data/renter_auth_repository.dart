import 'dart:convert';

import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';
import 'package:venue_booking_app/core/cms_text_utils.dart';
import 'package:venue_booking_app/features/auth/data/demo_fill_cycler.dart';
import 'package:venue_booking_app/features/auth/domain/auth_models.dart';
import 'package:venue_booking_app/features/bookings/controllers/bookings_controller.dart';
import 'package:venue_booking_app/features/profile/controllers/profile_controller.dart';
import 'package:venue_booking_app/features/profile/data/profile_service.dart';
import 'package:venue_booking_app/features/profile/models/profile_models.dart';

export 'demo_fill_cycler.dart';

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
  if (user == null || user.roleType != UserRoleType.renter) return null;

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
    final prevUserId = ref.read(authControllerProvider).user?.id;
    final persona = await DemoFillCycler.advanceAndGetPersona(_prefs);

    var res = await _authRepo.loginRenterWithPassword(
      identifier: persona.email,
      password: persona.password,
    );
    if (res.isErr) {
      res = await _authRepo.signInWithDevProvider(
        provider: 'google',
        identifier: persona.email,
        renterType: persona.renterType,
        name: persona.name,
      );
    }

    return res.fold(
      ok: (session) async {
        final userId = session.user.id;
        if (prevUserId != null && prevUserId != userId) {
          final overrides = Map<String, RenterProfileDraft>.from(
            ref.read(renterProfileOverridesProvider),
          )..remove(prevUserId);
          ref.read(renterProfileOverridesProvider.notifier).state = overrides;
          ref.read(renterPreviewBytesProvider.notifier).state =
              (userId: null, avatarBytes: null, bannerBytes: null);
          await _prefs.remove('sjb_renter_profile_$prevUserId');
        }

        final validGstin = DemoFillCycler.validGstinOrEmpty(persona);
        final seededDraft = RenterProfileDraft(
          name: session.user.name.trim().isNotEmpty
              ? session.user.name.trim()
              : persona.name,
          renterType: persona.renterType,
          organisationName: persona.organisationName.isNotEmpty
              ? persona.organisationName
              : null,
          profession: persona.profession.isNotEmpty ? persona.profession : null,
          organisationDescription: persona.organisationDescription.isNotEmpty
              ? persona.organisationDescription
              : null,
          gstin: validGstin.isNotEmpty ? validGstin : null,
          billingAddress: persona.billingAddress.isNotEmpty
              ? persona.billingAddress
              : null,
        );
        await _prefs.setString(
          'sjb_renter_profile_$userId',
          jsonEncode(seededDraft.toJson()),
        );
        await _prefs.setBool('sjb_profile_onboarded_$userId', true);
        final nextOverrides = Map<String, RenterProfileDraft>.from(
          ref.read(renterProfileOverridesProvider),
        )..[userId] = seededDraft;
        ref.read(renterProfileOverridesProvider.notifier).state =
            nextOverrides;

        await ref.read(profileServiceProvider).saveLocalProfile(
              RenterProfileData(
                name: seededDraft.name,
                email: session.user.email ?? persona.email,
                phone: session.user.phone ?? persona.phone,
                renterType: persona.renterType,
                organisationName: persona.organisationName,
                profession: persona.profession,
                organisationDescription: persona.organisationDescription,
                gstin: validGstin,
                billingStateCode: persona.billingStateCode,
                billingAddress: persona.billingAddress,
              ),
              userId: userId,
            );

        await _persistAndRestoreSession(session);
        ref
          ..invalidate(profileControllerProvider)
          ..invalidate(bookingsListControllerProvider);
        state = state.copyWith(
          isBusy: false,
          needsProfileOnboarding: false,
          needsPasswordSetup: false,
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
        final dio = ref.read(dioProvider);
        await dio.post<Map<String, dynamic>>(
          resolveV1Path(dio.options.baseUrl, '/auth/password/set'),
          data: {'new_password': password},
        );
      } on Exception catch (err) {
        final msg = formatFailureHumanely(mapHttpExceptionToFailure(err)).trim();
        state = state.copyWith(
          isBusy: false,
          errorMessage: msg.isNotEmpty
              ? msg
              : 'Unable to save password right now. Please try again.',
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

    final filteredExtra = Map<String, dynamic>.from(draft.extraAnswers)
      ..remove('organisation')
      ..remove('organisation_name')
      ..remove('profession')
      ..remove('org_description')
      ..remove('gstin')
      ..remove('billing_address')
      ..remove('photo_url')
      ..remove('banner_url');

    UserProfileDto? syncedDto;
    if (!_env.useFakeApi && user != null) {
      final updateRes = await ref.read(profileRepositoryProvider).updateProfile(
            name: draft.name,
            renterType: draft.renterType,
            organisationName: draft.organisationName,
            profession: draft.profession,
            organisationDescription: draft.organisationDescription,
            gstin: draft.gstin,
            billingAddress: draft.billingAddress,
            photoUrl: draft.photoUrl,
            bannerUrl: draft.bannerUrl,
            extra: filteredExtra.isEmpty ? null : filteredExtra,
          );
      if (updateRes.isErr) {
        state = state.copyWith(
          isBusy: false,
          errorMessage: formatFailureHumanely(updateRes.errorOrNull!),
        );
        return false;
      }
      syncedDto = updateRes.getOrNull;
    } else if (_env.useFakeApi) {
      final updateRes = await ref.read(profileRepositoryProvider).updateProfile(
            name: draft.name,
            renterType: draft.renterType,
            organisationName: draft.organisationName,
            profession: draft.profession,
            organisationDescription: draft.organisationDescription,
            gstin: draft.gstin,
            billingAddress: draft.billingAddress,
            photoUrl: draft.photoUrl,
            bannerUrl: draft.bannerUrl,
            extra: filteredExtra.isEmpty ? null : filteredExtra,
          );
      syncedDto = updateRes.getOrNull;
    }

    final profileService = ref.read(profileServiceProvider);
    final existingLocal = profileService.loadLocalProfile(userId: user?.id);
    final syncedProfile = RenterProfileData(
      name: (syncedDto?.name.isNotEmpty ?? false) ? syncedDto!.name : draft.name,
      email: syncedDto?.email ?? user?.email ?? existingLocal.email,
      phone: syncedDto?.phone ?? user?.phone ?? existingLocal.phone,
      renterType: syncedDto?.renterType ?? draft.renterType,
      organisationName: syncedDto?.organisationName ??
          draft.organisationName ??
          existingLocal.organisationName,
      profession:
          syncedDto?.profession ?? draft.profession ?? existingLocal.profession,
      organisationDescription: syncedDto?.organisationDescription ??
          draft.organisationDescription ??
          existingLocal.organisationDescription,
      gstin: syncedDto?.gstin ?? draft.gstin ?? existingLocal.gstin,
      billingStateCode:
          syncedDto?.billingStateCode ?? existingLocal.billingStateCode,
      billingAddress: syncedDto?.billingAddress ??
          draft.billingAddress ??
          existingLocal.billingAddress,
      bannerStyle: existingLocal.bannerStyle,
      customBannerUrl: syncedDto?.bannerUrl ??
          draft.bannerUrl ??
          existingLocal.customBannerUrl,
      avatarUrl:
          syncedDto?.photoUrl ?? draft.photoUrl ?? existingLocal.avatarUrl,
      extraAnswers: filteredExtra,
    );
    await profileService.saveLocalProfile(syncedProfile, userId: user?.id);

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
    ref.invalidate(profileControllerProvider);
    state = state.copyWith(isBusy: false, needsProfileOnboarding: false);
    return true;
  }

  Future<String> fetchPolicyBody(String key) async {
    final canonicalKey = switch (key) {
      'cancellation' => 'cancellation_policy',
      'faq' => 'faqs',
      'terms_of_use' => 'terms',
      'privacy_policy' => 'privacy',
      _ => key,
    };

    if (!_env.useFakeApi) {
      try {
        final dio = ref.read(dioProvider);
        final res = await dio.get<Map<String, dynamic>>(
          resolveV1Path(
            dio.options.baseUrl,
            '/content/${Uri.encodeComponent(canonicalKey)}',
          ),
        );
        final data = res.data;
        final content = data?['content'];
        final buffer = StringBuffer();
        if (content is Map) {
          final contentMap = content.map((k, v) => MapEntry(k.toString(), v));
          if (canonicalKey == 'faqs' && contentMap['groups'] is List) {
            final faqText = formatCmsFaqGroups(contentMap['groups'] as List);
            if (faqText.isNotEmpty) buffer.write(faqText);
          }
          if (buffer.isEmpty) {
            final body = contentMap['body_html'] ??
                contentMap['body'] ??
                contentMap['markdown'] ??
                contentMap['text'];
            if (body is String && body.trim().isNotEmpty) {
              buffer.write(htmlToPlainText(body));
            }
          }
        }
        if (canonicalKey == 'cancellation_policy') {
          final livePolicy = data?['live_cancellation_policy'];
          final rawTiers = livePolicy is Map && livePolicy['tiers'] is List
              ? (livePolicy['tiers'] as List)
                  .whereType<Map<dynamic, dynamic>>()
                  .map((m) => m.map((k, v) => MapEntry(k.toString(), v)))
                  .toList()
              : (ref.read(publicSettingsProvider).valueOrNull?.cancellationTiers ??
                  const <Map<String, dynamic>>[]);
          final tiersText = formatCancellationTiersText(rawTiers);
          if (tiersText.isNotEmpty) {
            if (buffer.isNotEmpty) buffer.write('\n\n');
            buffer.write(tiersText);
          }
        }
        if (buffer.isNotEmpty) {
          return buffer.toString().trim();
        }
      } catch (_) {
        // Fall through to institutional policy text.
      }
    }
    return _defaultPolicyCopy(canonicalKey);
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
      'cancellation_policy' || 'cancellation' =>
        'Cancellations requested 7 days (168 hours) or more before the event start receive a 100% rental refund. Cancellations between 48 hours and 7 days receive a 50% rental refund. Cancellations within 48 hours carry no rental refund. Refundable security deposits are returned in full after inspection.',
      'faqs' =>
        '1. How far in advance can I book? Up to 30 days ahead (minimum 24 hours lead time).\n'
            '2. When do I pay? Request-mode venues require payment within 24 hours after approval; instant-book halls hold your slot for 15 minutes at checkout.\n'
            '3. How is the security deposit returned? Untaxed deposits are released within 72 hours after post-event inspection.',
      _ =>
        'External organisations and individuals booking campus venues at SJB Institute of Technology agree to adhere to approved event timings (IST), capacity limits, campus quiet hours (20:00 IST), and equipment inspection guidelines. Provisional holds expire automatically if payment is not completed within the stated window.',
    };
  }
}
