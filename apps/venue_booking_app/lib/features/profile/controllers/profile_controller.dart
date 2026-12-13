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

  Future<void> loadAll() async {
    if (_isSigningOut) return;
    final auth = ref.read(authControllerProvider);
    final startedUserId = auth.isSignedIn ? auth.user?.id : null;
    final useFake = ref.read(apiConfigProvider).useFakeApi;
    final service = _service;
    if (auth.isSignedIn && !auth.isRenter) {
      state = state.copyWith(isLoading: false);
      return;
    }

    state = state.copyWith(isLoading: true, clearError: true);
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

    state = state.copyWith(
      profile: profileRes.getOrNull ?? state.profile,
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
    state = state.copyWith(profile: next, isSaving: true, clearError: true);
    final res = await _service.saveRemoteProfile(next);
    res.fold(
      ok: (synced) => state = state.copyWith(profile: synced, isSaving: false),
      err: (f) => state = state.copyWith(isSaving: false, error: f),
    );
  }

  Future<void> setBannerStyle(ProfileBannerStyle style) async {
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
  }

  Future<void> uploadBannerBytes(
    String fileName,
    String mime,
    Uint8List bytes,
  ) async {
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
    final remaining = Map<String, dynamic>.from(extra);
    String? takeString(String key) {
      final val = remaining.remove(key)?.toString();
      return val;
    }

    final orgAlias1 = takeString('organisation');
    final orgAlias2 = takeString('organisation_name');
    final profession = takeString('profession');
    final orgDescription = takeString('org_description');
    final gstin = takeString('gstin');
    final billingAddress = takeString('billing_address');
    final photoUrl = takeString('photo_url');
    final bannerUrl = takeString('banner_url');

    final nextOrg = orgAlias1 ?? orgAlias2;
    final nextProfile = state.profile.copyWith(
      organisationName: nextOrg ?? state.profile.organisationName,
      profession: profession ?? state.profile.profession,
      organisationDescription:
          orgDescription ?? state.profile.organisationDescription,
      gstin: gstin ?? state.profile.gstin,
      billingAddress: billingAddress ?? state.profile.billingAddress,
      avatarUrl: (photoUrl != null && photoUrl.isNotEmpty)
          ? photoUrl
          : state.profile.avatarUrl,
      customBannerUrl: (bannerUrl != null && bannerUrl.isNotEmpty)
          ? bannerUrl
          : state.profile.customBannerUrl,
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
