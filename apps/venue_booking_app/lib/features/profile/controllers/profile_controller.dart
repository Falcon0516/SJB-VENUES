import 'dart:convert';
import 'dart:typed_data';

import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';
import 'package:venue_booking_app/features/auth/data/renter_auth_repository.dart';
import 'package:venue_booking_app/features/auth/domain/auth_models.dart';
import 'package:venue_booking_app/features/booking_flow/controllers/booking_draft_controller.dart';
import 'package:venue_booking_app/features/notifications/data/notifications_service.dart';
import 'package:venue_booking_app/features/profile/data/profile_service.dart';
import 'package:venue_booking_app/features/profile/models/profile_models.dart';

final renterPreviewBytesProvider = StateProvider<
    ({String? userId, Uint8List? avatarBytes, Uint8List? bannerBytes})>(
  (ref) => (userId: null, avatarBytes: null, bannerBytes: null),
);

final profileControllerProvider =
    NotifierProvider<ProfileController, ProfileState>(
  ProfileController.new,
);

class ProfileController extends Notifier<ProfileState> {
  ProfileService get _service => ref.read(profileServiceProvider);
  String? _lastSignedInUserId;
  bool _isSigningOut = false;
  int _mutationSeq = 0;

  @override
  ProfileState build() {
    _isSigningOut = false;
    final auth = ref.watch(authControllerProvider);
    final currentId = auth.isSignedIn ? auth.user?.id : null;
    final prevId = _lastSignedInUserId;
    if (prevId != null && currentId == null) {
      final service = ref.read(profileServiceProvider);
      final notif = ref.read(notificationsServiceProvider);
      final draftCtrl = ref.read(bookingDraftControllerProvider.notifier);
      final prefs = ref.read(sharedPreferencesProvider);
      final overridesNotifier =
          ref.read(renterProfileOverridesProvider.notifier);
      final previewNotifier = ref.read(renterPreviewBytesProvider.notifier);
      Future.microtask(() async {
        await _clearCachesWithRefs(
          userId: prevId,
          service: service,
          notif: notif,
          draftCtrl: draftCtrl,
          prefs: prefs,
          overridesNotifier: overridesNotifier,
        );
        previewNotifier.state =
            (userId: null, avatarBytes: null, bannerBytes: null);
      });
    } else if (prevId != null && currentId != null && prevId != currentId) {
      final previewNotifier = ref.read(renterPreviewBytesProvider.notifier);
      Future.microtask(() {
        previewNotifier.state =
            (userId: null, avatarBytes: null, bannerBytes: null);
      });
    }
    _lastSignedInUserId = currentId;

    if (auth.isSignedIn && !auth.isRenter) {
      return const ProfileState(
        profile: RenterProfileData(
          name: '',
          email: '',
          phone: '',
          renterType: RenterType.externalOrganisation,
        ),
      );
    }

    final preview = ref.read(renterPreviewBytesProvider);
    final matchesPreviewUser = preview.userId == auth.user?.id;
    Future.microtask(loadAll);
    return ProfileState(
      profile: _service.loadLocalProfile(userId: auth.user?.id),
      documents: _service.loadVaultDocuments(userId: auth.user?.id),
      avatarPreviewBytes: matchesPreviewUser ? preview.avatarBytes : null,
      bannerPreviewBytes: matchesPreviewUser ? preview.bannerBytes : null,
      isLoading: true,
    );
  }

  Future<void> _clearCachesWithRefs({
    required String userId,
    required ProfileService service,
    required NotificationsService notif,
    required BookingDraftController draftCtrl,
    required SharedPreferences prefs,
    required StateController<Map<String, RenterProfileDraft>> overridesNotifier,
  }) async {
    await service.clearLocalAccountData(userId: userId);
    await notif.clearLocalAccountData(userId: userId);
    await draftCtrl.clearPersistedDraft(userId: userId);
    try {
      await prefs.remove('sjb_renter_profile_$userId');
    } catch (_) {}
    final overrides = Map<String, RenterProfileDraft>.from(
      overridesNotifier.state,
    )..remove(userId);
    overridesNotifier.state = overrides;
  }

  Future<void> _syncAuthDraftOverrides(RenterProfileData synced) async {
    final user = ref.read(authControllerProvider).user;
    if (user == null || user.roleType != UserRoleType.renter) return;
    final draft = RenterProfileDraft(
      name: synced.name.trim().isNotEmpty ? synced.name.trim() : user.name,
      renterType: synced.renterType,
      organisationName: synced.organisationName.trim().isEmpty
          ? null
          : synced.organisationName.trim(),
      profession:
          synced.profession.trim().isEmpty ? null : synced.profession.trim(),
      organisationDescription: synced.organisationDescription.trim().isEmpty
          ? null
          : synced.organisationDescription.trim(),
      gstin: synced.gstin.trim().isEmpty ? null : synced.gstin.trim(),
      billingAddress: synced.billingAddress.trim().isEmpty
          ? null
          : synced.billingAddress.trim(),
      photoUrl: synced.avatarUrl,
      bannerUrl: synced.customBannerUrl,
      extraAnswers: synced.extraAnswers,
    );
    try {
      await ref.read(sharedPreferencesProvider).setString(
            'sjb_renter_profile_${user.id}',
            jsonEncode(draft.toJson()),
          );
    } catch (_) {}
    final current = Map<String, RenterProfileDraft>.from(
      ref.read(renterProfileOverridesProvider),
    );
    current[user.id] = draft;
    ref.read(renterProfileOverridesProvider.notifier).state = current;
  }

  Future<void> loadAll() => _loadAll(silent: false);

  /// Refreshes profile & document vault status silently without flashing spinners.
  Future<void> refreshSilently() => _loadAll(silent: true);

  Future<void> _loadAll({required bool silent}) async {
    if (_isSigningOut || state.isSaving) return;
    final auth = ref.read(authControllerProvider);
    final startedUserId = auth.isSignedIn ? auth.user?.id : null;
    final startMutationSeq = _mutationSeq;
    final useFake = ref.read(apiConfigProvider).useFakeApi;
    final service = _service;
    if (auth.isSignedIn && !auth.isRenter) {
      state = state.copyWith(isLoading: false);
      return;
    }

    if (!silent) {
      state = state.copyWith(isLoading: true, clearError: true);
    }
    if (!auth.isSignedIn && !useFake) {
      final policies = await service.loadHelpAndPolicies();
      if (_isSigningOut || !service.isSameUser(startedUserId)) return;
      state = state.copyWith(
        policies: policies,
        isLoading: false,
      );
      return;
    }

    final profileRes = await service.fetchRemoteProfile();
    if (_isSigningOut ||
        (startedUserId != null && !service.isSameUser(startedUserId))) {
      return;
    }
    final docsRes = await service.fetchRemoteVaultDocuments();
    final schemaRes = await service.loadProfileFormSchema();
    final paymentsRes = await service.loadPaymentHistory();
    final policies = await service.loadHelpAndPolicies();
    if (_isSigningOut ||
        (startedUserId != null && !service.isSameUser(startedUserId))) {
      return;
    }

    final keepMutatedProfile = _mutationSeq != startMutationSeq;
    final nextProfile = keepMutatedProfile
        ? state.profile
        : (profileRes.getOrNull ?? state.profile);
    if (!keepMutatedProfile && profileRes.getOrNull != null) {
      await _syncAuthDraftOverrides(nextProfile);
    }
    state = state.copyWith(
      profile: nextProfile,
      documents: docsRes.getOrNull ?? state.documents,
      profileFormSchema: schemaRes.getOrNull ?? state.profileFormSchema,
      payments: paymentsRes.getOrNull ?? state.payments,
      policies: policies,
      isLoading: false,
      isOffline: profileRes.errorOrNull is NetworkFailure ||
          paymentsRes.errorOrNull is NetworkFailure,
    );
  }

  Future<void> saveProfile(RenterProfileData next) async {
    _mutationSeq++;
    final fallbackName = ref.read(authControllerProvider).user?.name ?? '';
    final effectiveName =
        next.name.trim().isNotEmpty ? next.name.trim() : fallbackName.trim();
    final sanitized = next.copyWith(name: effectiveName);
    state = state.copyWith(profile: sanitized, isSaving: true, clearError: true);
    final res = await _service.saveRemoteProfile(sanitized);
    await res.fold(
      ok: (synced) async {
        await _syncAuthDraftOverrides(synced);
        state = state.copyWith(profile: synced, isSaving: false);
      },
      err: (f) async => state = state.copyWith(isSaving: false, error: f),
    );
  }

  Future<void> setBannerStyle(ProfileBannerStyle style) async {
    _mutationSeq++;
    final prev = ref.read(renterPreviewBytesProvider);
    ref.read(renterPreviewBytesProvider.notifier).state = (
      userId: prev.userId,
      avatarBytes: prev.avatarBytes,
      bannerBytes: null,
    );
    state = state.copyWith(clearBannerPreviewBytes: true);
    await saveProfile(
      state.profile.copyWith(bannerStyle: style, clearCustomBanner: true),
    );
  }

  Future<void> setUploadedMediaPreview({
    required bool isBanner,
    required Uint8List bytes,
    required String url,
  }) async {
    _mutationSeq++;
    final userId = ref.read(authControllerProvider).user?.id;
    final currentPreview = ref.read(renterPreviewBytesProvider);
    ref.read(renterPreviewBytesProvider.notifier).state = (
      userId: userId,
      avatarBytes: isBanner ? currentPreview.avatarBytes : bytes,
      bannerBytes: isBanner ? bytes : currentPreview.bannerBytes,
    );
    final nextProfile = isBanner
        ? state.profile.copyWith(customBannerUrl: url)
        : state.profile.copyWith(avatarUrl: url);
    state = state.copyWith(
      avatarPreviewBytes: isBanner ? state.avatarPreviewBytes : bytes,
      bannerPreviewBytes: isBanner ? bytes : state.bannerPreviewBytes,
      profile: nextProfile,
    );
    await _service.saveLocalProfile(nextProfile, userId: userId);
    await _syncAuthDraftOverrides(nextProfile);
  }

  Future<void> uploadBannerBytes(
    String fileName,
    String mime,
    Uint8List bytes,
  ) async {
    _mutationSeq++;
    final userId = ref.read(authControllerProvider).user?.id;
    final prev = ref.read(renterPreviewBytesProvider);
    ref.read(renterPreviewBytesProvider.notifier).state = (
      userId: userId,
      avatarBytes: prev.avatarBytes,
      bannerBytes: bytes,
    );
    state = state.copyWith(bannerPreviewBytes: bytes, isSaving: true);
    final res = await _service.uploadProfileImage(
      fileName: fileName,
      contentType: mime,
      bytes: bytes,
      purpose: 'institution_banner',
    );
    await res.fold(
      ok: (url) => saveProfile(state.profile.copyWith(customBannerUrl: url)),
      err: (f) async => state = state.copyWith(isSaving: false, error: f),
    );
  }

  Future<void> uploadAvatarBytes(
    String fileName,
    String mime,
    Uint8List bytes,
  ) async {
    _mutationSeq++;
    final userId = ref.read(authControllerProvider).user?.id;
    final prev = ref.read(renterPreviewBytesProvider);
    ref.read(renterPreviewBytesProvider.notifier).state = (
      userId: userId,
      avatarBytes: bytes,
      bannerBytes: prev.bannerBytes,
    );
    state = state.copyWith(avatarPreviewBytes: bytes, isSaving: true);
    final res = await _service.uploadProfileImage(
      fileName: fileName,
      contentType: mime,
      bytes: bytes,
    );
    await res.fold(
      ok: (url) => saveProfile(state.profile.copyWith(avatarUrl: url)),
      err: (f) async => state = state.copyWith(isSaving: false, error: f),
    );
  }

  Future<void> updateExtraFields(Map<String, dynamic> extra) async {
    _mutationSeq++;
    final remaining = Map<String, dynamic>.from(extra);
    String? takeString(String key) {
      if (!remaining.containsKey(key)) return null;
      return remaining.remove(key)?.toString();
    }

    final orgAlias1 = takeString('organisation');
    final orgAlias2 = takeString('organisation_name');
    final profession = takeString('profession');
    final orgDescription = takeString('org_description');
    final gstin = takeString('gstin');
    final billingAddress = takeString('billing_address');

    final hasPhotoAlias = remaining.containsKey('photo_url') ||
        remaining.containsKey('avatar_url') ||
        remaining.containsKey('profile_photo');
    final photoUrl = takeString('photo_url') ??
        takeString('avatar_url') ??
        takeString('profile_photo');

    final hasBannerAlias = remaining.containsKey('banner_url') ||
        remaining.containsKey('institution_banner') ||
        remaining.containsKey('custom_banner_url');
    final bannerUrl = takeString('banner_url') ??
        takeString('institution_banner') ??
        takeString('custom_banner_url');

    final clearPhoto = hasPhotoAlias && (photoUrl == null || photoUrl.trim().isEmpty);
    final clearBanner =
        hasBannerAlias && (bannerUrl == null || bannerUrl.trim().isEmpty);

    if (clearPhoto || clearBanner) {
      final userId = ref.read(authControllerProvider).user?.id;
      final prev = ref.read(renterPreviewBytesProvider);
      ref.read(renterPreviewBytesProvider.notifier).state = (
        userId: userId,
        avatarBytes: clearPhoto ? null : prev.avatarBytes,
        bannerBytes: clearBanner ? null : prev.bannerBytes,
      );
      if (clearPhoto || clearBanner) {
        state = state.copyWith(
          clearAvatarPreviewBytes: clearPhoto,
          clearBannerPreviewBytes: clearBanner,
        );
      }
    }

    final nextOrg = orgAlias1 ?? orgAlias2;
    final nextProfile = state.profile.copyWith(
      organisationName: nextOrg ?? state.profile.organisationName,
      profession: profession ?? state.profile.profession,
      organisationDescription:
          orgDescription ?? state.profile.organisationDescription,
      gstin: gstin ?? state.profile.gstin,
      billingAddress: billingAddress ?? state.profile.billingAddress,
      avatarUrl: !clearPhoto && photoUrl != null && photoUrl.trim().isNotEmpty
          ? photoUrl.trim()
          : state.profile.avatarUrl,
      clearAvatar: clearPhoto,
      customBannerUrl:
          !clearBanner && bannerUrl != null && bannerUrl.trim().isNotEmpty
              ? bannerUrl.trim()
              : state.profile.customBannerUrl,
      clearCustomBanner: clearBanner,
      extraAnswers: remaining,
    );
    await saveProfile(nextProfile);
  }

  Future<bool> addVaultDocument({
    required DocumentKind kind,
    required String fileName,
    required String contentType,
    required Uint8List bytes,
  }) async {
    final res = await _service.uploadVaultDocument(
      kind: kind,
      fileName: fileName,
      contentType: contentType,
      bytes: bytes,
    );
    return res.fold(
      ok: (doc) async {
        final next = [doc, ...state.documents];
        state = state.copyWith(documents: next);
        await _service.saveVaultDocuments(next);
        return true;
      },
      err: (f) {
        state = state.copyWith(error: f);
        return false;
      },
    );
  }

  Future<void> removeVaultDocument(String docId) async {
    final next = state.documents.where((d) => d.id != docId).toList();
    state = state.copyWith(documents: next);
    await _service.saveVaultDocuments(next);
    await _service.deleteRemoteVaultDocument(docId);
  }

  Future<void> signOut() async {
    _isSigningOut = true;
    final userId = ref.read(authControllerProvider).user?.id;
    final service = _service;
    final notif = ref.read(notificationsServiceProvider);
    final draftCtrl = ref.read(bookingDraftControllerProvider.notifier);
    final prefs = ref.read(sharedPreferencesProvider);
    final overridesNotifier =
        ref.read(renterProfileOverridesProvider.notifier);
    final previewNotifier = ref.read(renterPreviewBytesProvider.notifier);
    final authNotifier = ref.read(authControllerProvider.notifier);

    previewNotifier.state =
        (userId: null, avatarBytes: null, bannerBytes: null);
    await authNotifier.logout();
    if (userId != null) {
      await _clearCachesWithRefs(
        userId: userId,
        service: service,
        notif: notif,
        draftCtrl: draftCtrl,
        prefs: prefs,
        overridesNotifier: overridesNotifier,
      );
    } else {
      await service.clearLocalAccountData();
      await notif.clearLocalAccountData();
      await draftCtrl.clearPersistedDraft();
    }
  }

  Future<void> deleteAccount() async {
    _isSigningOut = true;
    state = state.copyWith(isDeleting: true);
    final userId = ref.read(authControllerProvider).user?.id;
    final service = _service;
    final notif = ref.read(notificationsServiceProvider);
    final draftCtrl = ref.read(bookingDraftControllerProvider.notifier);
    final prefs = ref.read(sharedPreferencesProvider);
    final overridesNotifier =
        ref.read(renterProfileOverridesProvider.notifier);
    final previewNotifier = ref.read(renterPreviewBytesProvider.notifier);
    final authNotifier = ref.read(authControllerProvider.notifier);

    previewNotifier.state =
        (userId: null, avatarBytes: null, bannerBytes: null);
    await authNotifier.logout();
    if (userId != null) {
      await _clearCachesWithRefs(
        userId: userId,
        service: service,
        notif: notif,
        draftCtrl: draftCtrl,
        prefs: prefs,
        overridesNotifier: overridesNotifier,
      );
      try {
        await prefs.remove('sjb_profile_onboarded_$userId');
      } catch (_) {}
    } else {
      await service.clearLocalAccountData();
    }
    state = state.copyWith(isDeleting: false);
  }
}
