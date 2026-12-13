import 'dart:convert';
import 'dart:typed_data';

import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:dynamic_forms/dynamic_forms.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';
import 'package:venue_booking_app/core/cms_text_utils.dart';
import 'package:venue_booking_app/features/booking_flow/models/booking_draft.dart';
import 'package:venue_booking_app/features/customise/models/customise_models.dart';
import 'package:venue_booking_app/features/profile/models/profile_models.dart';

const String kRenterProfileStorageKey = 'sjb.renter_profile.v1';
const String kDocumentsVaultStorageKey = 'sjb.documents_vault.v1';

final profileServiceProvider = Provider<ProfileService>((ref) {
  return ProfileService(ref);
});

/// Handles `/me/profile`, `/me/media/upload`, `/me/documents`, `/forms/profile`,
/// `/me/payments` history, and `/content/{key}` CMS help/policies with offline cache.
class ProfileService {
  ProfileService(this._ref);

  final Ref _ref;

  bool get _useFake => _ref.read(apiConfigProvider).useFakeApi;
  String? get _currentUserId => _ref.read(authControllerProvider).user?.id;
  bool isSameUser(String? userId) =>
      _ref.read(authControllerProvider).user?.id == userId;

  String _profileKey([String? userId]) =>
      renterCacheKey(kRenterProfileStorageKey, userId ?? _currentUserId);

  String _documentsKey([String? userId]) =>
      renterCacheKey(kDocumentsVaultStorageKey, userId ?? _currentUserId);

  SharedPreferences? _tryPrefs() {
    try {
      return _ref.read(sharedPreferencesProvider);
    } catch (_) {
      return null;
    }
  }

  RenterProfileData loadLocalProfile({String? userId}) {
    final user = _ref.read(authControllerProvider).user;
    final raw = _tryPrefs()?.getString(_profileKey(userId ?? user?.id));
    if (raw != null && raw.isNotEmpty) {
      try {
        return RenterProfileData.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
      } catch (_) {}
    }
    if (user != null) {
      return RenterProfileData(
        name: user.name,
        email: user.email ?? '',
        phone: user.phone ?? '',
        renterType: user.renterType ?? RenterType.externalOrganisation,
        organisationName: user.organisationName ?? '',
        profession: user.profession ?? '',
        gstin: user.gstin ?? '',
        billingStateCode: user.billingStateCode ?? '29',
      );
    }
    return RenterProfileData(
      name: _useFake ? 'Meera Kulkarni' : '',
      email: _useFake ? 'meera.kulkarni@rotarykengeri.org' : '',
      phone: '',
      renterType: RenterType.externalOrganisation,
      organisationName: _useFake ? 'Rotary Club of Kengeri' : '',
      profession: _useFake ? 'Programme Convenor' : '',
    );
  }

  Future<void> saveLocalProfile(
    RenterProfileData profile, {
    String? userId,
  }) async {
    await _tryPrefs()?.setString(_profileKey(userId), profile.encode());
  }

  Future<Result<RenterProfileData, AppFailure>> fetchRemoteProfile() async {
    final res = await _ref.read(profileRepositoryProvider).getProfile();
    return res.fold(
      err: Result.err,
      ok: (dto) async {
        final local = loadLocalProfile();
        final bannerWire = dto.extra['banner_style']?.toString();
        final merged = RenterProfileData(
          name: dto.name.isNotEmpty ? dto.name : local.name,
          email: dto.email ?? local.email,
          phone: dto.phone ?? local.phone,
          renterType: dto.renterType,
          organisationName: dto.organisationName ?? local.organisationName,
          profession: dto.profession ?? local.profession,
          organisationDescription:
              dto.organisationDescription ?? local.organisationDescription,
          gstin: dto.gstin ?? local.gstin,
          billingStateCode: dto.billingStateCode ?? local.billingStateCode,
          billingAddress: dto.billingAddress ?? local.billingAddress,
          bannerStyle: bannerWire != null
              ? ProfileBannerStyle.fromWire(bannerWire)
              : local.bannerStyle,
          customBannerUrl: dto.bannerUrl ?? local.customBannerUrl,
          avatarUrl: dto.photoUrl ?? local.avatarUrl,
          extraAnswers: dto.extra.isNotEmpty ? dto.extra : local.extraAnswers,
        );
        await saveLocalProfile(merged);
        return Result.ok(merged);
      },
    );
  }

  Future<Result<RenterProfileData, AppFailure>> saveRemoteProfile(
    RenterProfileData next,
  ) async {
    await saveLocalProfile(next);
    final res = await _ref.read(profileRepositoryProvider).updateProfile(
      name: next.name,
      email: next.email,
      phone: next.phone,
      renterType: next.renterType,
      organisationName: next.organisationName,
      profession: next.profession,
      organisationDescription: next.organisationDescription,
      gstin: next.gstin,
      billingStateCode: next.billingStateCode,
      billingStateName: IndianBillingState.byCode(next.billingStateCode).name,
      billingAddress: next.billingAddress,
      photoUrl: next.avatarUrl,
      bannerUrl: next.customBannerUrl,
      extra: {
        ...next.extraAnswers,
        'banner_style': next.bannerStyle.assetName,
      },
    );
    return res.fold(
      err: Result.err,
      ok: (dto) async {
        final synced = next.copyWith(
          name: dto.name.isNotEmpty ? dto.name : next.name,
          email: dto.email ?? next.email,
          phone: dto.phone ?? next.phone,
          organisationName: dto.organisationName ?? next.organisationName,
          profession: dto.profession ?? next.profession,
          organisationDescription:
              dto.organisationDescription ?? next.organisationDescription,
          gstin: dto.gstin ?? next.gstin,
          billingAddress: dto.billingAddress ?? next.billingAddress,
          avatarUrl: dto.photoUrl ?? next.avatarUrl,
          customBannerUrl: dto.bannerUrl ?? next.customBannerUrl,
        );
        await saveLocalProfile(synced);
        return Result.ok(synced);
      },
    );
  }

  Future<Result<DynamicFormSchema, AppFailure>> loadProfileFormSchema() async {
    final res =
        await _ref.read(formsRepositoryProvider).getPublishedForm(FormKey.profile);
    return res.fold(
      ok: (dto) => Result.ok(dynamicFormSchemaFromDto(dto)),
      err: Result.err,
    );
  }

  List<VaultDocumentRecord> loadVaultDocuments({String? userId}) {
    final raw = _tryPrefs()?.getString(_documentsKey(userId));
    if (raw != null && raw.isNotEmpty) {
      try {
        final list = jsonDecode(raw) as List;
        return list
            .whereType<Map<dynamic, dynamic>>()
            .map(
              (m) => VaultDocumentRecord.fromJson(
                m.map((k, v) => MapEntry(k.toString(), v)),
              ),
            )
            .toList();
      } catch (_) {}
    }
    if (!_useFake) return const [];
    final seeded = [
      VaultDocumentRecord(
        id: 'vault-doc-1',
        kind: DocumentKind.orgLetter,
        fileName: 'rotary_kengeri_letterhead.pdf',
        contentType: 'application/pdf',
        byteSize: 184320,
        uploadedAtIso: DateTime.now().toUtc().toIso8601String(),
        publicUrl: 'private-docs://vault/rotary_kengeri_letterhead.pdf',
      ),
      VaultDocumentRecord(
        id: 'vault-doc-2',
        kind: DocumentKind.idProof,
        fileName: 'convenor_photo_id.pdf',
        contentType: 'application/pdf',
        byteSize: 96256,
        uploadedAtIso: DateTime.now().toUtc().toIso8601String(),
        publicUrl: 'private-docs://vault/convenor_photo_id.pdf',
      ),
    ];
    saveVaultDocuments(seeded, userId: userId);
    return seeded;
  }

  Future<Result<List<VaultDocumentRecord>, AppFailure>>
      fetchRemoteVaultDocuments() async {
    final res = await _ref.read(profileRepositoryProvider).listDocuments();
    return res.fold(
      err: Result.err,
      ok: (dtos) async {
        final mapped = [
          for (final d in dtos)
            VaultDocumentRecord(
              id: d.id,
              kind: d.kind,
              fileName: d.fileName,
              contentType: d.contentType,
              byteSize: d.byteSize,
              uploadedAtIso: d.createdAtUtc.toIso8601String(),
              publicUrl: d.downloadUrl,
            ),
        ];
        if (mapped.isNotEmpty || !_useFake) {
          await saveVaultDocuments(mapped);
          return Result.ok(mapped);
        }
        return Result.ok(loadVaultDocuments());
      },
    );
  }

  Future<void> saveVaultDocuments(
    List<VaultDocumentRecord> docs, {
    String? userId,
  }) async {
    await _tryPrefs()?.setString(
      _documentsKey(userId),
      jsonEncode(docs.map((d) => d.toJson()).toList()),
    );
  }

  Future<Result<VaultDocumentRecord, AppFailure>> uploadVaultDocument({
    required DocumentKind kind,
    required String fileName,
    required String contentType,
    required Uint8List bytes,
  }) async {
    final res = await _ref.read(profileRepositoryProvider).uploadDocument(
          bytes: bytes,
          fileName: fileName,
          contentType: contentType,
          kind: kind,
        );
    return res.fold(
      err: Result.err,
      ok: (uploaded) => Result.ok(
        VaultDocumentRecord(
          id: uploaded.id,
          kind: uploaded.kind,
          fileName: uploaded.fileName,
          contentType: uploaded.contentType,
          byteSize: uploaded.byteSize,
          uploadedAtIso: uploaded.createdAtUtc.toIso8601String(),
          publicUrl: uploaded.downloadUrl,
        ),
      ),
    );
  }

  Future<Result<void, AppFailure>> deleteRemoteVaultDocument(String docId) {
    return _ref.read(profileRepositoryProvider).deleteDocument(docId);
  }

  Future<Result<String, AppFailure>> uploadProfileImage({
    required String fileName,
    required String contentType,
    required Uint8List bytes,
    String purpose = 'profile_photo',
  }) async {
    final res = await _ref.read(profileRepositoryProvider).uploadProfileMedia(
          bytes: bytes,
          fileName: fileName,
          contentType: contentType,
          purpose: purpose,
        );
    return res.fold(
      err: Result.err,
      ok: (item) => Result.ok(item.publicUrl),
    );
  }

  Future<Result<List<PaymentHistoryEntry>, AppFailure>>
      loadPaymentHistory() async {
    if (_useFake) {
      final now = DateTime.now().toUtc();
      return Result.ok([
        PaymentHistoryEntry(
          id: 'pay-001',
          bookingId: 'bk-002',
          bookingReference: 'VH-2026-0413',
          venueName: 'SJBIT Gallery',
          amountPaise: 1840000,
          status: PaymentStatus.captured,
          method: PaymentMethodKind.upi,
          createdAtUtc: now.subtract(const Duration(days: 5)),
          depositStatus: DepositStatus.held,
          depositAmountPaise: 500000,
          invoiceNumber: 'SJB/25-26/00413',
        ),
        PaymentHistoryEntry(
          id: 'pay-002',
          bookingId: 'bk-005',
          bookingReference: 'VH-2026-0401',
          venueName: 'Executive Board Room',
          amountPaise: 472000,
          status: PaymentStatus.captured,
          method: PaymentMethodKind.card,
          createdAtUtc: now.subtract(const Duration(days: 12)),
          depositStatus: DepositStatus.released,
          depositAmountPaise: 500000,
          invoiceNumber: 'SJB/25-26/00401',
        ),
        PaymentHistoryEntry(
          id: 'pay-003',
          bookingId: 'bk-009',
          bookingReference: 'VH-2026-0388',
          venueName: 'Executive Board Room',
          amountPaise: 240000,
          status: PaymentStatus.refunded,
          method: PaymentMethodKind.upi,
          createdAtUtc: now.subtract(const Duration(days: 14)),
          depositStatus: DepositStatus.released,
          depositAmountPaise: 500000,
          invoiceNumber: 'SJB/CN/25-26/00388',
        ),
      ]);
    }

    try {
      final dio = _ref.read(dioProvider);
      final resp = await dio.get<Map<String, dynamic>>(
        resolveV1Path(dio.options.baseUrl, '/me/payments'),
        queryParameters: {'limit': 50},
      );
      final rawItems = (resp.data?['items'] as List?) ?? const [];
      final entries = rawItems
          .whereType<Map<dynamic, dynamic>>()
          .map(
            (m) => PaymentHistoryEntry.fromJson(
              m.map((k, v) => MapEntry(k.toString(), v)),
            ),
          )
          .toList();
      return Result.ok(entries);
    } on AppFailure catch (f) {
      return Result.err(f);
    } catch (_) {
      return const Result.err(NetworkFailure());
    }
  }

  Future<List<CmsPolicyDocument>> getCmsDocuments() => loadHelpAndPolicies();

  Future<List<CmsPolicyDocument>> loadHelpAndPolicies() async {
    const fallback = [
      CmsPolicyDocument(
        key: 'faqs',
        title: 'Frequently asked questions',
        body:
            '1. How far in advance can I book? Up to 30 days ahead (minimum 24 hours lead time).\n'
            '2. When do I pay? Request-mode venues require payment within 24 hours after approval; instant-book halls hold your slot for 15 minutes at checkout.\n'
            '3. How is the security deposit returned? Untaxed deposits are released within 72 hours after post-event inspection.',
      ),
      CmsPolicyDocument(
        key: 'cancellation_policy',
        title: 'Cancellation & rescheduling policy',
        body:
            '• More than 7 days before start: 100% rental & add-on refund.\n'
            '• 48 hours to 7 days before start: 50% rental & add-on refund.\n'
            '• Less than 48 hours before start: 0% rental refund.\n'
            '• Security deposits are 100% refundable whenever cancelled prior to event start.',
      ),
      CmsPolicyDocument(
        key: 'terms',
        title: 'Campus venue terms of use',
        body:
            'SJB Institute of Technology campus halls operate Mon–Sat 08:00 am to 08:00 pm IST. External equipment must pass campus safety inspection 2 hours prior to start.',
      ),
      CmsPolicyDocument(
        key: 'privacy',
        title: 'Privacy & record retention',
        body:
            'Uploaded organiser letters and photo IDs are stored in encrypted private storage accessible solely to authorised review staff. GST tax invoices are retained for 8 years per statutory law.',
      ),
    ];

    if (_useFake) return fallback;

    final dio = _ref.read(dioProvider);
    final loaded = <CmsPolicyDocument>[];
    for (final doc in fallback) {
      try {
        final resp = await dio.get<Map<String, dynamic>>(
          resolveV1Path(
            dio.options.baseUrl,
            '/content/${Uri.encodeComponent(doc.key)}',
          ),
        );
        final data = resp.data;
        final rawContent = data?['content'];
        final content = rawContent is Map
            ? rawContent.map((k, v) => MapEntry(k.toString(), v))
            : const <String, dynamic>{};

        final title = (content['title'] as String?)?.trim();
        final effectiveTitle =
            (title != null && title.isNotEmpty) ? title : doc.title;

        var parsedBody = '';
        if (doc.key == 'faqs' && content['groups'] is List) {
          parsedBody = formatCmsFaqGroups(content['groups'] as List);
        }
        if (parsedBody.isEmpty) {
          final rawBody = content['body_html'] ??
              content['body'] ??
              content['markdown'] ??
              content['text'] ??
              data?['body_html'] ??
              data?['body'];
          if (rawBody is String && rawBody.trim().isNotEmpty) {
            parsedBody = htmlToPlainText(rawBody);
          }
        }
        if (doc.key == 'cancellation_policy') {
          final livePolicy = data?['live_cancellation_policy'];
          final rawTiers = livePolicy is Map && livePolicy['tiers'] is List
              ? (livePolicy['tiers'] as List)
                  .whereType<Map<dynamic, dynamic>>()
                  .map((m) => m.map((k, v) => MapEntry(k.toString(), v)))
                  .toList()
              : (_ref.read(publicSettingsProvider).valueOrNull?.cancellationTiers ??
                  const <Map<String, dynamic>>[]);
          final tiersText = formatCancellationTiersText(rawTiers);
          if (tiersText.isNotEmpty) {
            parsedBody = parsedBody.isEmpty
                ? tiersText
                : '$parsedBody\n\n$tiersText';
          }
        }

        if (parsedBody.isNotEmpty) {
          loaded.add(
            CmsPolicyDocument(
              key: doc.key,
              title: effectiveTitle,
              body: parsedBody,
            ),
          );
          continue;
        }
      } catch (_) {}
      loaded.add(doc);
    }
    return loaded;
  }

  Future<void> clearLocalAccountData({String? userId}) async {
    final prefs = _tryPrefs();
    await prefs?.remove(_profileKey(userId));
    await prefs?.remove(_documentsKey(userId));
    await prefs?.remove(kRenterProfileStorageKey);
    await prefs?.remove(kDocumentsVaultStorageKey);
  }
}
