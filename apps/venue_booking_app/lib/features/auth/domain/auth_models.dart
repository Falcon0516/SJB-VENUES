import 'package:core/core.dart';
import 'package:flutter/foundation.dart';

enum OtpChannel {
  phone('phone'),
  email('email');

  const OtpChannel(this.wireValue);
  final String wireValue;

  static OtpChannel fromWire(String? raw) =>
      raw == 'email' ? OtpChannel.email : OtpChannel.phone;
}

@immutable
class RenterProfileDraft {
  const RenterProfileDraft({
    required this.name,
    required this.renterType,
    this.organisationName,
    this.profession,
    this.organisationDescription,
    this.gstin,
    this.billingAddress,
    this.photoUrl,
    this.bannerUrl,
    this.extraAnswers = const <String, dynamic>{},
  });

  final String name;
  final RenterType renterType;
  final String? organisationName;
  final String? profession;
  final String? organisationDescription;
  final String? gstin;
  final String? billingAddress;
  final String? photoUrl;
  final String? bannerUrl;
  final Map<String, dynamic> extraAnswers;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'name': name,
        'renter_type': renterType.wireValue,
        if (organisationName != null) 'organisation_name': organisationName,
        if (profession != null) 'profession': profession,
        if (organisationDescription != null)
          'org_description': organisationDescription,
        if (gstin != null) 'gstin': gstin,
        if (billingAddress != null) 'billing_address': billingAddress,
        if (photoUrl != null) 'photo_url': photoUrl,
        if (bannerUrl != null) 'banner_url': bannerUrl,
        'extra_answers': extraAnswers,
      };

  static RenterProfileDraft? fromJson(Map<String, dynamic>? json) {
    if (json == null) return null;
    final rawName = (json['name'] as String?)?.trim() ?? '';
    if (rawName.isEmpty) return null;
    final rawType = json['renter_type'] as String?;
    return RenterProfileDraft(
      name: rawName,
      renterType: rawType == null
          ? RenterType.externalIndividual
          : RenterType.fromWire(rawType),
      organisationName: (json['organisation_name'] ?? json['organisation']) as String?,
      profession: json['profession'] as String?,
      organisationDescription:
          (json['org_description'] ?? json['organisation_description']) as String?,
      gstin: json['gstin'] as String?,
      billingAddress: json['billing_address'] as String?,
      photoUrl: json['photo_url'] as String?,
      bannerUrl: json['banner_url'] as String?,
      extraAnswers: (json['extra_answers'] as Map?)?.cast<String, dynamic>() ??
          const <String, dynamic>{},
    );
  }
}

@immutable
class PasswordStrengthResult {
  const PasswordStrengthResult({
    required this.hasMinLength,
    required this.hasUppercase,
    required this.hasLowercase,
    required this.hasNumber,
  });

  factory PasswordStrengthResult.evaluate(String password) {
    return PasswordStrengthResult(
      hasMinLength: password.length >= 8,
      hasUppercase: RegExp('[A-Z]').hasMatch(password),
      hasLowercase: RegExp('[a-z]').hasMatch(password),
      hasNumber: RegExp('[0-9]').hasMatch(password),
    );
  }

  final bool hasMinLength;
  final bool hasUppercase;
  final bool hasLowercase;
  final bool hasNumber;

  int get score =>
      (hasMinLength ? 1 : 0) +
      (hasUppercase ? 1 : 0) +
      (hasLowercase ? 1 : 0) +
      (hasNumber ? 1 : 0);

  bool get isValid => score == 4;

  String get label => switch (score) {
        0 => 'Enter a password',
        1 => 'Weak',
        2 => 'Fair',
        3 => 'Good',
        _ => 'Strong',
      };
}

@immutable
class RenterAuthActionState {
  const RenterAuthActionState({
    this.isBusy = false,
    this.errorMessage,
    this.needsPasswordSetup = false,
    this.needsProfileOnboarding = false,
  });

  final bool isBusy;
  final String? errorMessage;
  final bool needsPasswordSetup;
  final bool needsProfileOnboarding;

  RenterAuthActionState copyWith({
    bool? isBusy,
    String? errorMessage,
    bool clearError = false,
    bool? needsPasswordSetup,
    bool? needsProfileOnboarding,
  }) {
    return RenterAuthActionState(
      isBusy: isBusy ?? this.isBusy,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      needsPasswordSetup: needsPasswordSetup ?? this.needsPasswordSetup,
      needsProfileOnboarding:
          needsProfileOnboarding ?? this.needsProfileOnboarding,
    );
  }
}
