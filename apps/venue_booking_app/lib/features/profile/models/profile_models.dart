import 'dart:convert';

import 'package:core/core.dart';
import 'package:dynamic_forms/dynamic_forms.dart';
import 'package:flutter/foundation.dart';
import 'package:venue_booking_app/features/booking_flow/models/booking_draft.dart';

enum ProfileBannerStyle {
  navyStone('profile_navy_stone', 'Navy Stone'),
  ivoryPlaster('profile_ivory_plaster', 'Ivory Plaster'),
  walnutBrass('profile_walnut_brass', 'Walnut & Brass');

  const ProfileBannerStyle(this.assetName, this.label);
  final String assetName;
  final String label;

  static ProfileBannerStyle fromWire(String? value) => values.firstWhere(
        (b) => b.assetName == value,
        orElse: () => ProfileBannerStyle.navyStone,
      );
}

@immutable
class RenterProfileData {
  const RenterProfileData({
    required this.name,
    required this.email,
    required this.phone,
    required this.renterType,
    this.organisationName = '',
    this.profession = '',
    this.organisationDescription = '',
    this.gstin = '',
    this.billingStateCode = IndianBillingState.instituteStateCode,
    this.billingAddress = '',
    this.bannerStyle = ProfileBannerStyle.navyStone,
    this.customBannerUrl,
    this.avatarUrl,
    this.extraAnswers = const <String, dynamic>{},
  });

  factory RenterProfileData.fromJson(Map<String, dynamic> json) =>
      RenterProfileData(
        name: (json['name'] as String?) ?? 'Meera Kulkarni',
        email: (json['email'] as String?) ?? 'meera.kulkarni@rotarykengeri.org',
        phone: (json['phone'] as String?) ?? '',
        renterType: RenterType.fromWire(
          (json['renter_type'] as String?) ?? 'external_organisation',
        ),
        organisationName:
            (json['organisation_name'] as String?) ?? 'Rotary Club of Kengeri',
        profession: (json['profession'] as String?) ?? 'Programme Convenor',
        organisationDescription:
            (json['organisation_description'] as String?) ??
                'Community service and civic leadership chapter serving West Bengaluru.',
        gstin: (json['gstin'] as String?) ?? '',
        billingStateCode: (json['billing_state_code'] as String?) ??
            IndianBillingState.instituteStateCode,
        billingAddress: (json['billing_address'] as String?) ?? '',
        bannerStyle:
            ProfileBannerStyle.fromWire(json['banner_style'] as String?),
        customBannerUrl: json['custom_banner_url'] as String?,
        avatarUrl: json['avatar_url'] as String?,
        extraAnswers: Map<String, dynamic>.from(
          (json['extra_answers'] as Map?)?.map(
                (k, v) => MapEntry(k.toString(), v),
              ) ??
              const <String, dynamic>{},
        ),
      );

  final String name;
  final String email;
  final String phone;
  final RenterType renterType;
  final String organisationName;
  final String profession;
  final String organisationDescription;
  final String gstin;
  final String billingStateCode;
  final String billingAddress;
  final ProfileBannerStyle bannerStyle;
  final String? customBannerUrl;
  final String? avatarUrl;
  final Map<String, dynamic> extraAnswers;

  RenterProfileData copyWith({
    String? name,
    String? email,
    String? phone,
    RenterType? renterType,
    String? organisationName,
    String? profession,
    String? organisationDescription,
    String? gstin,
    String? billingStateCode,
    String? billingAddress,
    ProfileBannerStyle? bannerStyle,
    String? customBannerUrl,
    bool clearCustomBanner = false,
    String? avatarUrl,
    bool clearAvatar = false,
    Map<String, dynamic>? extraAnswers,
  }) {
    return RenterProfileData(
      name: name ?? this.name,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      renterType: renterType ?? this.renterType,
      organisationName: organisationName ?? this.organisationName,
      profession: profession ?? this.profession,
      organisationDescription:
          organisationDescription ?? this.organisationDescription,
      gstin: gstin ?? this.gstin,
      billingStateCode: billingStateCode ?? this.billingStateCode,
      billingAddress: billingAddress ?? this.billingAddress,
      bannerStyle: bannerStyle ?? this.bannerStyle,
      customBannerUrl: clearCustomBanner
          ? null
          : (customBannerUrl ?? this.customBannerUrl),
      avatarUrl: clearAvatar ? null : (avatarUrl ?? this.avatarUrl),
      extraAnswers: extraAnswers ?? this.extraAnswers,
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'email': email,
        'phone': phone,
        'renter_type': renterType.wireValue,
        'organisation_name': organisationName,
        'profession': profession,
        'organisation_description': organisationDescription,
        'gstin': gstin,
        'billing_state_code': billingStateCode,
        'billing_address': billingAddress,
        'banner_style': bannerStyle.assetName,
        'custom_banner_url': customBannerUrl,
        'avatar_url': avatarUrl,
        'extra_answers': extraAnswers,
      };

  String encode() => jsonEncode(toJson());
}

@immutable
class VaultDocumentRecord {
  const VaultDocumentRecord({
    required this.id,
    required this.kind,
    required this.fileName,
    required this.contentType,
    required this.byteSize,
    required this.uploadedAtIso,
    this.publicUrl,
  });

  factory VaultDocumentRecord.fromJson(Map<String, dynamic> json) =>
      VaultDocumentRecord(
        id: (json['id'] ?? '').toString(),
        kind: DocumentKind.fromWire((json['kind'] as String?) ?? 'other'),
        fileName: (json['file_name'] as String?) ?? 'document.pdf',
        contentType: (json['content_type'] as String?) ?? 'application/pdf',
        byteSize: (json['byte_size'] as num?)?.toInt() ?? 0,
        uploadedAtIso: (json['uploaded_at_iso'] as String?) ?? '',
        publicUrl: json['public_url'] as String?,
      );

  final String id;
  final DocumentKind kind;
  final String fileName;
  final String contentType;
  final int byteSize;
  final String uploadedAtIso;
  final String? publicUrl;

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind.wireValue,
        'file_name': fileName,
        'content_type': contentType,
        'byte_size': byteSize,
        'uploaded_at_iso': uploadedAtIso,
        'public_url': publicUrl,
      };
}

@immutable
class PaymentHistoryEntry {
  const PaymentHistoryEntry({
    required this.id,
    required this.bookingId,
    required this.bookingReference,
    required this.venueName,
    required this.amountPaise,
    required this.status,
    required this.method,
    required this.createdAtUtc,
    this.depositStatus,
    this.depositAmountPaise = 0,
    this.invoiceNumber,
  });

  factory PaymentHistoryEntry.fromJson(Map<String, dynamic> json) =>
      PaymentHistoryEntry(
        id: (json['id'] ?? '').toString(),
        bookingId: (json['booking_id'] ?? '').toString(),
        bookingReference: (json['booking_reference'] as String?) ?? 'VH-2026',
        venueName: (json['venue_name'] as String?) ?? 'Campus Hall',
        amountPaise: (json['amount_paise'] as num?)?.toInt() ?? 0,
        status: PaymentStatus.fromWire((json['status'] as String?) ?? 'captured'),
        method:
            PaymentMethodKind.fromWire((json['method'] as String?) ?? 'upi'),
        createdAtUtc: DateTime.tryParse(
              (json['created_at'] as String?) ?? '',
            )?.toUtc() ??
            DateTime.now().toUtc(),
        depositStatus: json['deposit_status'] == null
            ? null
            : DepositStatus.fromWire(json['deposit_status'] as String),
        depositAmountPaise:
            (json['deposit_amount_paise'] as num?)?.toInt() ?? 0,
        invoiceNumber: json['invoice_number'] as String?,
      );

  final String id;
  final String bookingId;
  final String bookingReference;
  final String venueName;
  final int amountPaise;
  final PaymentStatus status;
  final PaymentMethodKind method;
  final DateTime createdAtUtc;
  final DepositStatus? depositStatus;
  final int depositAmountPaise;
  final String? invoiceNumber;
}

@immutable
class CmsPolicyDocument {
  const CmsPolicyDocument({
    required this.key,
    required this.title,
    required this.body,
  });

  final String key;
  final String title;
  final String body;
}

@immutable
class ProfileState {
  const ProfileState({
    required this.profile,
    this.profileFormSchema,
    this.documents = const <VaultDocumentRecord>[],
    this.payments = const <PaymentHistoryEntry>[],
    this.policies = const <CmsPolicyDocument>[],
    this.avatarPreviewBytes,
    this.bannerPreviewBytes,
    this.isLoading = false,
    this.isSaving = false,
    this.isDeleting = false,
    this.isOffline = false,
    this.error,
  });

  final RenterProfileData profile;
  final DynamicFormSchema? profileFormSchema;
  final List<VaultDocumentRecord> documents;
  final List<PaymentHistoryEntry> payments;
  final List<CmsPolicyDocument> policies;
  final Uint8List? avatarPreviewBytes;
  final Uint8List? bannerPreviewBytes;
  final bool isLoading;
  final bool isSaving;
  final bool isDeleting;
  final bool isOffline;
  final AppFailure? error;

  ProfileState copyWith({
    RenterProfileData? profile,
    DynamicFormSchema? profileFormSchema,
    List<VaultDocumentRecord>? documents,
    List<PaymentHistoryEntry>? payments,
    List<CmsPolicyDocument>? policies,
    Uint8List? avatarPreviewBytes,
    bool clearAvatarPreviewBytes = false,
    Uint8List? bannerPreviewBytes,
    bool clearBannerPreviewBytes = false,
    bool? isLoading,
    bool? isSaving,
    bool? isDeleting,
    bool? isOffline,
    AppFailure? error,
    bool clearError = false,
  }) {
    return ProfileState(
      profile: profile ?? this.profile,
      profileFormSchema: profileFormSchema ?? this.profileFormSchema,
      documents: documents ?? this.documents,
      payments: payments ?? this.payments,
      policies: policies ?? this.policies,
      avatarPreviewBytes: clearAvatarPreviewBytes
          ? null
          : (avatarPreviewBytes ?? this.avatarPreviewBytes),
      bannerPreviewBytes: clearBannerPreviewBytes
          ? null
          : (bannerPreviewBytes ?? this.bannerPreviewBytes),
      isLoading: isLoading ?? this.isLoading,
      isSaving: isSaving ?? this.isSaving,
      isDeleting: isDeleting ?? this.isDeleting,
      isOffline: isOffline ?? this.isOffline,
      error: clearError ? null : (error ?? this.error),
    );
  }
}
