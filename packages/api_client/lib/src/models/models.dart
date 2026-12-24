import 'package:core/core.dart';
import 'package:flutter/foundation.dart';

@immutable
class CursorPage<T> {
  const CursorPage({
    required this.items,
    this.nextCursor,
    this.totalCount,
  });

  final List<T> items;
  final String? nextCursor;
  final int? totalCount;

  bool get hasMore => nextCursor != null && nextCursor!.isNotEmpty;
}

@immutable
class AuthUserDto {
  const AuthUserDto({
    required this.id,
    required this.name,
    required this.roleType,
    required this.isVerified,
    required this.locale,
    this.email,
    this.phone,
    this.renterType,
    this.organisationName,
    this.profession,
    this.gstin,
    this.billingStateCode,
  });

  factory AuthUserDto.fromJson(Map<String, dynamic> json) => AuthUserDto(
        id: json['id'].toString(),
        name: (json['name'] as String?) ?? '',
        email: json['email'] as String?,
        phone: json['phone'] as String?,
        roleType: UserRoleType.fromWire((json['role_type'] as String?) ?? 'renter'),
        renterType: json['renter_type'] == null
            ? null
            : RenterType.fromWire(json['renter_type'] as String),
        isVerified: (json['is_verified'] as bool?) ?? false,
        locale: (json['locale'] as String?) ?? 'en',
        organisationName: json['organisation_name'] as String?,
        profession: json['profession'] as String?,
        gstin: json['gstin'] as String?,
        billingStateCode: json['billing_state_code'] as String?,
      );

  final String id;
  final String name;
  final String? email;
  final String? phone;
  final UserRoleType roleType;
  final RenterType? renterType;
  final bool isVerified;
  final String locale;
  final String? organisationName;
  final String? profession;
  final String? gstin;
  final String? billingStateCode;
}

@immutable
class TokenSessionDto {
  const TokenSessionDto({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
    required this.user,
    this.needsPasswordSetup = false,
  });

  factory TokenSessionDto.fromJson(Map<String, dynamic> json) => TokenSessionDto(
        accessToken: json['access_token'] as String,
        refreshToken: json['refresh_token'] as String,
        expiresAt: DateTime.parse(json['expires_at'] as String),
        user: AuthUserDto.fromJson(json['user'] as Map<String, dynamic>),
        needsPasswordSetup: (json['needs_password_setup'] as bool?) ?? false,
      );

  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;
  final AuthUserDto user;
  final bool needsPasswordSetup;
}

@immutable
class GoogleOAuthConfigDto {
  const GoogleOAuthConfigDto({
    required this.enabled,
    this.clientId,
  });

  factory GoogleOAuthConfigDto.fromJson(Map<String, dynamic> json) =>
      GoogleOAuthConfigDto(
        enabled: (json['enabled'] as bool?) ?? false,
        clientId: json['client_id'] as String?,
      );

  final bool enabled;
  final String? clientId;
}

@immutable
class StaffLoginChallengeDto {
  const StaffLoginChallengeDto({
    required this.twoFactorRequired,
    required this.tempToken,
    required this.totpEnrolled,
    required this.methods,
  });

  factory StaffLoginChallengeDto.fromJson(Map<String, dynamic> json) =>
      StaffLoginChallengeDto(
        twoFactorRequired: (json['two_factor_required'] as bool?) ?? true,
        tempToken: json['temp_token'] as String,
        totpEnrolled: (json['totp_enrolled'] as bool?) ?? false,
        methods: List<String>.from((json['methods'] as List?) ?? const []),
      );

  final bool twoFactorRequired;
  final String tempToken;
  final bool totpEnrolled;
  final List<String> methods;
}

@immutable
class StaffMeDto {
  const StaffMeDto({
    required this.user,
    required this.roles,
    required this.permissions,
    required this.navigation,
    this.assignedVenueIds,
  });

  factory StaffMeDto.fromJson(Map<String, dynamic> json) => StaffMeDto(
        user: AuthUserDto.fromJson(json['user'] as Map<String, dynamic>),
        roles: List<String>.from((json['roles'] as List?) ?? const []),
        permissions:
            List<String>.from((json['permissions'] as List?) ?? const []),
        assignedVenueIds: (json['assigned_venue_ids'] as List?)
            ?.map((e) => e.toString())
            .toList(),
        navigation: Map<String, bool>.from(
          ((json['navigation'] as Map?) ?? const {})
              .map((k, v) => MapEntry(k.toString(), v == true)),
        ),
      );

  final AuthUserDto user;
  final List<String> roles;
  final List<String> permissions;
  final List<String>? assignedVenueIds;
  final Map<String, bool> navigation;

  bool hasPermission(String permission) => permissions.contains(permission);
  bool hasAnyPermission(Iterable<String> codes) =>
      codes.any(permissions.contains);
}

@immutable
class VenueMediaDto {
  const VenueMediaDto({
    required this.id,
    required this.kind,
    required this.thumbUrl,
    required this.cardUrl,
    required this.heroUrl,
    required this.fullUrl,
    required this.blurhash,
    this.caption,
    this.sortOrder = 0,
    this.isCover = false,
  });

  final String id;
  final MediaKind kind;
  final String thumbUrl;
  final String cardUrl;
  final String heroUrl;
  final String fullUrl;
  final String blurhash;
  final String? caption;
  final int sortOrder;
  final bool isCover;
}

@immutable
class FacilityDto {
  const FacilityDto({
    required this.id,
    required this.name,
    required this.iconKey,
    this.description,
  });

  final String id;
  final String name;
  final String iconKey;
  final String? description;
}

@immutable
class AddonDto {
  const AddonDto({
    required this.id,
    required this.name,
    required this.description,
    required this.unit,
    required this.unitPricePaise,
    required this.maxQuantity,
    required this.iconKey,
    this.imageUrl,
    this.slug,
    this.minQty = 1,
    this.stock,
    this.availableStock,
    this.isIncluded = false,
    this.basePricePaise,
    this.priceOverridePaise,
    this.defaultTags = const [],
  });

  final String id;
  final String name;
  final String description;
  final AddonUnit unit;
  final int unitPricePaise;
  final int maxQuantity;
  final String iconKey;
  final String? imageUrl;
  final String? slug;
  final int minQty;
  final int? stock;
  final int? availableStock;
  final bool isIncluded;
  final int? basePricePaise;
  final int? priceOverridePaise;
  final List<String> defaultTags;
}

@immutable
class VenueSummaryDto {
  const VenueSummaryDto({
    required this.id,
    required this.slug,
    required this.name,
    required this.category,
    required this.campusLocation,
    required this.capacity,
    required this.hourlyRatePaise,
    required this.halfDayRatePaise,
    required this.fullDayRatePaise,
    required this.bookingMode,
    required this.status,
    required this.rating,
    required this.reviewCount,
    required this.availableOnSelectedDate,
    required this.coverMedia,
    this.tags = const [],
  });

  final String id;
  final String slug;
  final String name;
  final String category;
  final String campusLocation;
  final int capacity;
  final int hourlyRatePaise;
  final int halfDayRatePaise;
  final int fullDayRatePaise;
  final BookingMode bookingMode;
  final VenueStatus status;
  final double rating;
  final int reviewCount;
  final bool availableOnSelectedDate;
  final VenueMediaDto coverMedia;
  final List<String> tags;
}

@immutable
class VenueDetailDto {
  const VenueDetailDto({
    required this.summary,
    required this.description,
    required this.rules,
    required this.operatingHoursLabel,
    required this.cleaningFeePaise,
    required this.weekendSurchargePercent,
    required this.media,
    required this.facilities,
    required this.addons,
    this.needsPrincipalAlways = false,
    this.minLeadHours,
  });

  final VenueSummaryDto summary;
  final String description;
  final List<String> rules;
  final String operatingHoursLabel;
  final int cleaningFeePaise;
  final int weekendSurchargePercent;
  final List<VenueMediaDto> media;
  final List<FacilityDto> facilities;
  final List<AddonDto> addons;
  final bool needsPrincipalAlways;
  final int? minLeadHours;
}

@immutable
class BookedWindowDto {
  const BookedWindowDto({
    required this.startHour,
    required this.endHour,
    required this.isPendingHold,
    this.label,
  });

  final double startHour;
  final double endHour;
  final bool isPendingHold;
  final String? label;
}

@immutable
class DayAvailabilityDto {
  const DayAvailabilityDto({
    required this.date,
    required this.isAvailable,
    required this.isBlackout,
    required this.bookedWindows,
  });

  final DateTime date;
  final bool isAvailable;
  final bool isBlackout;
  final List<BookedWindowDto> bookedWindows;
}

@immutable
class PriceQuoteRequestDto {
  const PriceQuoteRequestDto({
    required this.venueId,
    required this.renterCategory,
    required this.startsAtUtc,
    required this.endsAtUtc,
    this.addonQuantities = const <String, int>{},
  });

  final String venueId;
  final RenterCategory renterCategory;
  final DateTime startsAtUtc;
  final DateTime endsAtUtc;
  final Map<String, int> addonQuantities;
}

@immutable
class PriceQuoteLineDto {
  const PriceQuoteLineDto({
    required this.key,
    required this.label,
    required this.amountPaise,
    this.subtitle,
  });

  final String key;
  final String label;
  final int amountPaise;
  final String? subtitle;
}

@immutable
class PriceQuoteDto {
  const PriceQuoteDto({
    required this.lines,
    required this.taxableSubtotalPaise,
    required this.gstPaise,
    required this.depositPaise,
    required this.totalPayablePaise,
    required this.taxSummaryNote,
  });

  final List<PriceQuoteLineDto> lines;
  final int taxableSubtotalPaise;
  final int gstPaise;
  final int depositPaise;
  final int totalPayablePaise;
  final String taxSummaryNote;
}

@immutable
class ApprovalCheckDto {
  const ApprovalCheckDto({
    required this.label,
    required this.explanation,
    required this.passed,
    this.isWarning = false,
  });

  final String label;
  final String explanation;
  final bool passed;
  final bool isWarning;
}

@immutable
class BookingEventDto {
  const BookingEventDto({
    required this.id,
    required this.type,
    required this.title,
    required this.occurredAtUtc,
    this.actorName,
    this.note,
  });

  final String id;
  final BookingEventType type;
  final String title;
  final DateTime occurredAtUtc;
  final String? actorName;
  final String? note;
}

@immutable
class BookingSummaryDto {
  const BookingSummaryDto({
    required this.id,
    required this.referenceCode,
    required this.venueId,
    required this.venueName,
    required this.eventName,
    required this.renterName,
    required this.organisationName,
    required this.startsAtUtc,
    required this.endsAtUtc,
    required this.attendees,
    required this.totalPayablePaise,
    required this.status,
    required this.needsPrincipal,
    required this.createdAtUtc,
    this.escalationReason,
    this.venueThumbUrl,
  });

  final String id;
  final String referenceCode;
  final String venueId;
  final String venueName;
  final String eventName;
  final String renterName;
  final String organisationName;
  final DateTime startsAtUtc;
  final DateTime endsAtUtc;
  final int attendees;
  final int totalPayablePaise;
  final BookingStatus status;
  final bool needsPrincipal;
  final DateTime createdAtUtc;
  final String? escalationReason;
  final String? venueThumbUrl;
}

@immutable
class BookingDetailDto {
  const BookingDetailDto({
    required this.summary,
    required this.purpose,
    required this.quote,
    required this.checks,
    required this.events,
    this.conditionsText,
    this.rejectionReason,
    this.qrPayload,
    this.paymentDeadlineUtc,
  });

  final BookingSummaryDto summary;
  final String purpose;
  final PriceQuoteDto quote;
  final List<ApprovalCheckDto> checks;
  final List<BookingEventDto> events;
  final String? conditionsText;
  final String? rejectionReason;
  final String? qrPayload;
  final DateTime? paymentDeadlineUtc;
}

@immutable
class CancelEstimateDto {
  const CancelEstimateDto({
    required this.refundPercent,
    required this.refundAmountPaise,
    required this.depositRefundPaise,
    required this.explanation,
  });

  final int refundPercent;
  final int refundAmountPaise;
  final int depositRefundPaise;
  final String explanation;
}

@immutable
class VisibilityRuleDto {
  const VisibilityRuleDto({
    required this.fieldKey,
    required this.op,
    required this.value,
  });

  final String fieldKey;
  final String op;
  final Object value;
}

@immutable
class FormOptionDto {
  const FormOptionDto({
    required this.value,
    required this.label,
    this.iconKey,
    this.description,
  });

  final String value;
  final String label;
  final String? iconKey;
  final String? description;
}

@immutable
class FormFieldDto {
  const FormFieldDto({
    required this.key,
    required this.type,
    required this.label,
    this.required = false,
    this.helpText,
    this.placeholder,
    this.mapsTo,
    this.options = const [],
    this.min,
    this.max,
    this.step,
    this.unitLabel,
    this.visibleIf,
  });

  final String key;
  final String type;
  final String label;
  final bool required;
  final String? helpText;
  final String? placeholder;
  final String? mapsTo;
  final List<FormOptionDto> options;
  final double? min;
  final double? max;
  final double? step;
  final String? unitLabel;
  final VisibilityRuleDto? visibleIf;
}

@immutable
class FormSectionDto {
  const FormSectionDto({
    required this.id,
    required this.title,
    required this.fields,
    this.description,
  });

  final String id;
  final String title;
  final String? description;
  final List<FormFieldDto> fields;
}

@immutable
class FormDefinitionDto {
  const FormDefinitionDto({
    required this.key,
    required this.version,
    required this.title,
    required this.sections,
  });

  final FormKey key;
  final int version;
  final String title;
  final List<FormSectionDto> sections;
}

@immutable
class CustomiserRecommendationDto {
  const CustomiserRecommendationDto({
    required this.venue,
    required this.matchPercentage,
    required this.reasons,
    required this.estimatedTotalPaise,
    this.suggestedAddonIds = const [],
    this.missingPreferencePrompt,
  });

  final VenueSummaryDto venue;
  final int matchPercentage;
  final List<String> reasons;
  final int estimatedTotalPaise;
  final List<String> suggestedAddonIds;
  final String? missingPreferencePrompt;
}

@immutable
class VenueRedirectTargetDto {
  const VenueRedirectTargetDto({
    required this.venueId,
    required this.slug,
    required this.name,
    required this.detailPath,
    required this.bookPath,
    this.category,
    this.campusLocation,
    this.capacity,
    this.coverUrl,
  });

  final String venueId;
  final String slug;
  final String name;
  final String detailPath;
  final String bookPath;
  final String? category;
  final String? campusLocation;
  final int? capacity;
  final String? coverUrl;
}

@immutable
class CustomiserAskMatchDto {
  const CustomiserAskMatchDto({
    required this.venue,
    required this.matchPercent,
    required this.reasons,
    required this.estimatedCostPaise,
    required this.redirectTarget,
    this.rulesNote,
    this.suggestedAddonIds = const [],
    this.prefillAttendees,
    this.prefillEventType,
    this.prefillLayout,
    this.prefillStartsAtUtc,
    this.prefillEndsAtUtc,
  });

  final VenueSummaryDto venue;
  final int matchPercent;
  final List<String> reasons;
  final int estimatedCostPaise;
  final String? rulesNote;
  final VenueRedirectTargetDto redirectTarget;
  final List<String> suggestedAddonIds;
  final int? prefillAttendees;
  final String? prefillEventType;
  final String? prefillLayout;
  final DateTime? prefillStartsAtUtc;
  final DateTime? prefillEndsAtUtc;
}

@immutable
class ClarifyingOptionDto {
  const ClarifyingOptionDto({
    required this.label,
    required this.queryAppend,
    required this.intent,
  });

  final String label;
  final String queryAppend;
  final String intent;
}

@immutable
class ClarifyingQuestionDto {
  const ClarifyingQuestionDto({
    required this.id,
    required this.question,
    this.options = const [],
  });

  final String id;
  final String question;
  final List<ClarifyingOptionDto> options;
}

@immutable
class CustomiserAskResponseDto {
  const CustomiserAskResponseDto({
    required this.answer,
    this.matches = const [],
    this.redirectTargets = const [],
    this.source,
    this.extractedFields = const <String, dynamic>{},
    this.needsClarification = false,
    this.clarifyingQuestions = const [],
    this.blocks = const [],
  });

  final String answer;
  final List<CustomiserAskMatchDto> matches;
  final List<VenueRedirectTargetDto> redirectTargets;
  final String? source;
  final Map<String, dynamic> extractedFields;
  final bool needsClarification;
  final List<ClarifyingQuestionDto> clarifyingQuestions;
  final List<Map<String, dynamic>> blocks;
}

@immutable
class BrandingPublicDto {
  const BrandingPublicDto({
    this.institutionName,
    this.shortName,
    this.address,
    this.logoUrl,
    this.accentColor,
    this.gstHeader,
    this.invoiceFooter,
  });

  final String? institutionName;
  final String? shortName;
  final String? address;
  final String? logoUrl;
  final String? accentColor;
  final String? gstHeader;
  final String? invoiceFooter;
}

@immutable
class PublicSettingsDto {
  const PublicSettingsDto({
    required this.institutionName,
    required this.advanceWindowDays,
    required this.minLeadHours,
    required this.maxDurationHours,
    required this.holdMinutes,
    required this.paymentDeadlineHours,
    required this.contactPhone,
    required this.contactEmail,
    required this.aiCustomiserEnabled,
    required this.instantBookingEnabled,
    required this.maintenanceMode,
    this.branding,
    this.cancellationTiers = const [],
  });

  final String institutionName;
  final int advanceWindowDays;
  final int minLeadHours;
  final int maxDurationHours;
  final int holdMinutes;
  final int paymentDeadlineHours;
  final String contactPhone;
  final String contactEmail;
  final bool aiCustomiserEnabled;
  final bool instantBookingEnabled;
  final bool maintenanceMode;
  final BrandingPublicDto? branding;
  final List<Map<String, dynamic>> cancellationTiers;
}

@immutable
class MediaUploadTicketDto {
  const MediaUploadTicketDto({
    required this.uploadId,
    required this.presignedPutUrl,
    required this.publicUrl,
    required this.headers,
  });

  final String uploadId;
  final String presignedPutUrl;
  final String publicUrl;
  final Map<String, String> headers;
}

@immutable
class KpiMetricDto {
  const KpiMetricDto({
    required this.label,
    required this.valueLabel,
    required this.deltaLabel,
    required this.deltaPositive,
    required this.sparkline,
  });

  final String label;
  final String valueLabel;
  final String deltaLabel;
  final bool deltaPositive;
  final List<double> sparkline;
}

@immutable
class StaffDashboardDto {
  const StaffDashboardDto({
    required this.kpis,
    required this.pendingQueue,
    required this.todaySchedule,
    required this.executiveSummary,
  });

  final List<KpiMetricDto> kpis;
  final List<BookingSummaryDto> pendingQueue;
  final List<BookingSummaryDto> todaySchedule;
  final String executiveSummary;
}

@immutable
class StaffAiActionDto {
  const StaffAiActionDto({
    required this.label,
    required this.route,
  });

  final String label;
  final String route;
}

@immutable
class StaffAiAskResponseDto {
  const StaffAiAskResponseDto({
    required this.query,
    required this.formattedAnswer,
    required this.source,
    this.blocks = const [],
    this.actions = const [],
    this.verifiedFacts = const <String, dynamic>{},
  });

  final String query;
  final String formattedAnswer;
  final String source;
  final List<Map<String, dynamic>> blocks;
  final List<StaffAiActionDto> actions;
  final Map<String, dynamic> verifiedFacts;
}

@immutable
class StaffAiSummarizeResponseDto {
  const StaffAiSummarizeResponseDto({
    required this.scope,
    required this.periodLabel,
    required this.formattedAnswer,
    required this.source,
    this.blocks = const [],
    this.dayHighlights = const <String, dynamic>{},
    this.actions = const [],
  });

  final String scope;
  final String periodLabel;
  final String formattedAnswer;
  final String source;
  final List<Map<String, dynamic>> blocks;
  final Map<String, dynamic> dayHighlights;
  final List<StaffAiActionDto> actions;
}

@immutable
class UserProfileDto {
  const UserProfileDto({
    required this.id,
    required this.name,
    required this.renterType,
    this.email,
    this.phone,
    this.organisationName,
    this.profession,
    this.organisationDescription,
    this.gstin,
    this.billingStateCode,
    this.billingStateName,
    this.billingAddress,
    this.photoUrl,
    this.bannerUrl,
    this.locale = 'en',
    this.isVerified = false,
    this.extra = const <String, dynamic>{},
  });

  final String id;
  final String name;
  final String? email;
  final String? phone;
  final RenterType renterType;
  final String? organisationName;
  final String? profession;
  final String? organisationDescription;
  final String? gstin;
  final String? billingStateCode;
  final String? billingStateName;
  final String? billingAddress;
  final String? photoUrl;
  final String? bannerUrl;
  final String locale;
  final bool isVerified;
  final Map<String, dynamic> extra;
}

@immutable
class DocumentRecordDto {
  const DocumentRecordDto({
    required this.id,
    required this.kind,
    required this.fileName,
    required this.contentType,
    required this.byteSize,
    required this.status,
    required this.createdAtUtc,
    this.storageKey,
    this.downloadUrl,
    this.rejectionReason,
    this.bookingId,
  });

  final String id;
  final DocumentKind kind;
  final String fileName;
  final String contentType;
  final int byteSize;
  final DocumentStatus status;
  final DateTime createdAtUtc;
  final String? storageKey;
  final String? downloadUrl;
  final String? rejectionReason;
  final String? bookingId;
}

@immutable
class UploadedUserMediaDto {
  const UploadedUserMediaDto({
    required this.storageKey,
    required this.publicUrl,
    required this.purpose,
    this.mime,
    this.byteSize,
  });

  final String storageKey;
  final String publicUrl;
  final String purpose;
  final String? mime;
  final int? byteSize;
}

@immutable
class AdminVenueCreateDto {
  const AdminVenueCreateDto({
    required this.name,
    required this.category,
    required this.description,
    required this.capacity,
    required this.locationText,
    this.slug,
    this.bookingMode = BookingMode.request,
    this.approvalPolicyId,
    this.status = VenueStatus.active,
    this.bufferMinutes = 30,
    this.minLeadHours = 24,
    this.maxAdvanceDays = 30,
    this.maxDurationHours,
    this.hours,
    this.tags = const [],
    this.rulesText,
    this.cleaningFeePaise = 0,
    this.sortOrder,
    this.seatingLayouts = const <String, int>{},
    this.videoUrl,
    this.tour360Url,
    this.departmentCode,
    this.hodName,
    this.hodPhone,
    this.hodEmail,
    this.facilityIds = const [],
    this.addonIds = const [],
    this.hourlyPaise,
    this.halfDayPaise,
    this.fullDayPaise,
    this.halfDayHours = 5,
    this.fullDayHours = 10,
    this.publishImmediately = true,
  });

  final String name;
  final String? slug;
  final String category;
  final String description;
  final int capacity;
  final String locationText;
  final BookingMode bookingMode;
  final String? approvalPolicyId;
  final VenueStatus status;
  final int bufferMinutes;
  final int minLeadHours;
  final int maxAdvanceDays;
  final int? maxDurationHours;
  final Map<String, dynamic>? hours;
  final List<String> tags;
  final String? rulesText;
  final int cleaningFeePaise;
  final int? sortOrder;
  final Map<String, int> seatingLayouts;
  final String? videoUrl;
  final String? tour360Url;
  final String? departmentCode;
  final String? hodName;
  final String? hodPhone;
  final String? hodEmail;
  final List<String> facilityIds;
  final List<String> addonIds;
  final int? hourlyPaise;
  final int? halfDayPaise;
  final int? fullDayPaise;
  final int halfDayHours;
  final int fullDayHours;
  final bool publishImmediately;

  static String normalizeWireCategory(String raw) {
    final norm = raw.trim().toLowerCase().replaceAll('-', '_').replaceAll(RegExp(r'\s+'), '_');
    return switch (norm) {
      'seminar' || 'seminar_halls' => 'seminar_hall',
      'boardroom' || 'conferences' => 'conference',
      'auditoriums' => 'auditorium',
      'galleries' => 'gallery',
      'sport' => 'sports',
      _ => norm,
    };
  }

  Map<String, dynamic> toJson() {
    final cleanSlug = slug?.trim();
    final cleanDept = departmentCode?.trim();
    final cleanHodName = hodName?.trim();
    final cleanHodPhone = hodPhone?.trim();
    final cleanHodEmail = hodEmail?.trim();
    final cleanRules = rulesText?.trim();
    final cleanVideo = videoUrl?.trim();
    final cleanTour = tour360Url?.trim();
    final cleanPolicy = approvalPolicyId?.trim();

    return <String, dynamic>{
      'name': name.trim(),
      if (cleanSlug != null && cleanSlug.isNotEmpty) 'slug': cleanSlug,
      'category': normalizeWireCategory(category),
      'description': description.trim(),
      'capacity': capacity,
      'location_text': locationText.trim(),
      'booking_mode': bookingMode.wireValue,
      if (bookingMode == BookingMode.request &&
          cleanPolicy != null &&
          cleanPolicy.isNotEmpty)
        'approval_policy_id': cleanPolicy,
      'status': status.wireValue,
      'buffer_minutes': bufferMinutes,
      'min_lead_hours': minLeadHours,
      'max_advance_days': maxAdvanceDays,
      if (maxDurationHours != null) 'max_duration_hours': maxDurationHours,
      if (hours != null && hours!.isNotEmpty) 'hours': hours,
      'tags': tags,
      if (cleanRules != null && cleanRules.isNotEmpty) 'rules_text': cleanRules,
      'cleaning_fee_paise': cleaningFeePaise,
      if (sortOrder != null) 'sort_order': sortOrder,
      'seating_layouts': seatingLayouts,
      if (cleanVideo != null && cleanVideo.isNotEmpty) 'video_url': cleanVideo,
      if (cleanTour != null && cleanTour.isNotEmpty) 'tour_360_url': cleanTour,
      if (cleanDept != null && cleanDept.isNotEmpty)
        'department_code': cleanDept,
      if (cleanHodName != null && cleanHodName.isNotEmpty)
        'hod_name': cleanHodName,
      if (cleanHodPhone != null && cleanHodPhone.isNotEmpty)
        'hod_phone': cleanHodPhone,
      if (cleanHodEmail != null && cleanHodEmail.isNotEmpty)
        'hod_email': cleanHodEmail,
      if (facilityIds.isNotEmpty) 'facility_ids': facilityIds,
      if (addonIds.isNotEmpty) 'addon_ids': addonIds,
      if (hourlyPaise != null) 'hourly_paise': hourlyPaise,
      if (halfDayPaise != null) 'half_day_paise': halfDayPaise,
      if (fullDayPaise != null) 'full_day_paise': fullDayPaise,
      'half_day_hours': halfDayHours,
      'full_day_hours': fullDayHours,
      'publish_immediately': publishImmediately,
    };
  }
}

@immutable
class AdminVenueRecordDto {
  const AdminVenueRecordDto({
    required this.detail,
    required this.rawJson,
  });

  final VenueDetailDto detail;
  final Map<String, dynamic> rawJson;
}
