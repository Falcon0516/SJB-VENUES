import 'dart:typed_data';

import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:venue_booking_app/features/profile/data/profile_service.dart';
import 'package:venue_booking_app/features/profile/models/profile_models.dart';

final profileControllerProvider =
    NotifierProvider<ProfileController, ProfileState>(
  ProfileController.new,
);

class ProfileController extends Notifier<ProfileState> {
  ProfileService get _service => ref.read(profileServiceProvider);

  @override
  ProfileState build() {
    Future.microtask(loadAll);
    return ProfileState(
      profile: _service.loadLocalProfile(),
      documents: _service.loadVaultDocuments(),
      isLoading: true,
    );
  }

  Future<void> loadAll() async {
    state = state.copyWith(isLoading: true, clearError: true);
    final profileRes = await _service.fetchRemoteProfile();
    final docsRes = await _service.fetchRemoteVaultDocuments();
    final schemaRes = await _service.loadProfileFormSchema();
    final paymentsRes = await _service.loadPaymentHistory();
    final policies = await _service.loadHelpAndPolicies();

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
    state = state.copyWith(clearBannerPreviewBytes: true);
    await saveProfile(
      state.profile.copyWith(bannerStyle: style, clearCustomBanner: true),
    );
  }

  Future<void> uploadBannerBytes(
    String fileName,
    String mime,
    Uint8List bytes,
  ) async {
    state = state.copyWith(bannerPreviewBytes: bytes, isSaving: true);
    final res = await _service.uploadProfileImage(
      fileName: fileName,
      contentType: mime,
      bytes: bytes,
      purpose: 'profile_banner',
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
    await saveProfile(state.profile.copyWith(extraAnswers: extra));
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
    await ref.read(authControllerProvider.notifier).logout();
  }

  Future<void> deleteAccount() async {
    state = state.copyWith(isDeleting: true);
    await _service.clearLocalAccountData();
    await ref.read(authControllerProvider.notifier).logout();
    state = state.copyWith(isDeleting: false);
  }
}
