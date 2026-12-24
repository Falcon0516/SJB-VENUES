import 'package:core/core.dart';
import 'package:flutter/foundation.dart';

@immutable
class ApprovalPolicyStep {
  const ApprovalPolicyStep({
    required this.order,
    required this.role,
  });

  factory ApprovalPolicyStep.fromJson(Map<String, dynamic> json) =>
      ApprovalPolicyStep(
        order: (json['order'] as num?)?.toInt() ?? 1,
        role: (json['role'] as String?) ?? 'administration',
      );

  final int order;
  final String role;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'order': order,
        'role': role,
      };

  String get roleDisplayName => switch (role) {
        'principal' => 'Principal',
        'administration' => 'Administration',
        'super_admin' => 'Super Admin',
        'finance' => 'Finance',
        'venue_coordinator' => 'Venue Coordinator',
        _ => role,
      };
}

@immutable
class ApprovalPolicySummary {
  const ApprovalPolicySummary({
    required this.id,
    required this.name,
    required this.description,
    required this.mode,
    required this.steps,
    required this.rejectByAny,
    required this.slaHours,
    required this.autoExpireHours,
    required this.paymentDeadlineHours,
    this.isDefault = false,
    this.isActive = true,
    this.usedByVenueCount = 0,
  });

  factory ApprovalPolicySummary.fromJson(Map<String, dynamic> json) {
    final rawSteps = (json['steps'] as List?) ?? const [];
    return ApprovalPolicySummary(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] as String?) ?? 'Approval policy',
      description: (json['description'] as String?) ?? '',
      mode: ApprovalPolicyMode.fromWire(
        (json['mode'] as String?) ?? 'any_one',
      ),
      steps: [
        for (final step in rawSteps)
          if (step is Map)
            ApprovalPolicyStep.fromJson(step.cast<String, dynamic>()),
      ],
      rejectByAny: (json['reject_by_any'] as bool?) ?? true,
      slaHours: (json['sla_hours'] as num?)?.toInt() ?? 48,
      autoExpireHours: (json['auto_expire_hours'] as num?)?.toInt() ?? 120,
      paymentDeadlineHours:
          (json['payment_deadline_hours'] as num?)?.toInt() ?? 24,
      isDefault: (json['is_default'] as bool?) ?? false,
      isActive: (json['is_active'] as bool?) ?? true,
      usedByVenueCount: (json['used_by_venue_count'] as num?)?.toInt() ?? 0,
    );
  }

  final String id;
  final String name;
  final String description;
  final ApprovalPolicyMode mode;
  final List<ApprovalPolicyStep> steps;
  final bool rejectByAny;
  final int slaHours;
  final int autoExpireHours;
  final int paymentDeadlineHours;
  final bool isDefault;
  final bool isActive;
  final int usedByVenueCount;

  ApprovalPolicySummary copyWith({
    String? id,
    String? name,
    String? description,
    ApprovalPolicyMode? mode,
    List<ApprovalPolicyStep>? steps,
    bool? rejectByAny,
    int? slaHours,
    int? autoExpireHours,
    int? paymentDeadlineHours,
    bool? isDefault,
    bool? isActive,
    int? usedByVenueCount,
  }) {
    return ApprovalPolicySummary(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      mode: mode ?? this.mode,
      steps: steps ?? this.steps,
      rejectByAny: rejectByAny ?? this.rejectByAny,
      slaHours: slaHours ?? this.slaHours,
      autoExpireHours: autoExpireHours ?? this.autoExpireHours,
      paymentDeadlineHours: paymentDeadlineHours ?? this.paymentDeadlineHours,
      isDefault: isDefault ?? this.isDefault,
      isActive: isActive ?? this.isActive,
      usedByVenueCount: usedByVenueCount ?? this.usedByVenueCount,
    );
  }

  String get modeShortDescription => switch (mode) {
        ApprovalPolicyMode.anyOne =>
          'Either Administration or the Principal can decide; first valid action wins.',
        ApprovalPolicyMode.sequential =>
          'Approvers review in order, one step at a time.',
        ApprovalPolicyMode.allRequired =>
          'Both Administration and the Principal must approve (in any order).',
      };

  String plainSummaryForVenue(String venueName) {
    final orderedSteps = [...steps]..sort((a, b) => a.order.compareTo(b.order));
    final roles = orderedSteps.map((s) => s.roleDisplayName).toList();
    final routeText = switch (mode) {
      ApprovalPolicyMode.anyOne =>
        roles.length >= 2
            ? 'either ${roles.join(' or ')} (first to act decides)'
            : (roles.isEmpty ? 'staff' : roles.first),
      ApprovalPolicyMode.sequential =>
        roles.length >= 2
            ? '${roles.first} first, then ${roles.skip(1).join(', then ')}'
            : (roles.isEmpty ? 'staff' : roles.first),
      ApprovalPolicyMode.allRequired =>
        'both ${roles.join(' and ')} (in any order)',
    };
    return 'Requests for $venueName go to $routeText. '
        'After final approval, the renter has $paymentDeadlineHours hours to pay.';
  }

  List<String> get flowStepsDiagram {
    final orderedSteps = [...steps]..sort((a, b) => a.order.compareTo(b.order));
    final roleSteps = switch (mode) {
      ApprovalPolicyMode.anyOne => [
          orderedSteps.map((e) => e.roleDisplayName).join(' or '),
        ],
      ApprovalPolicyMode.sequential => [
          for (final s in orderedSteps) s.roleDisplayName,
        ],
      ApprovalPolicyMode.allRequired => [
          orderedSteps.map((e) => e.roleDisplayName).join(' + '),
        ],
    };
    return ['Renter requests', ...roleSteps, 'Renter pays'];
  }
}

@immutable
class VenueOperatingDayConfig {
  const VenueOperatingDayConfig({
    required this.dayKey,
    required this.dayLabel,
    required this.isOpen,
    required this.openTime,
    required this.closeTime,
  });

  final String dayKey;
  final String dayLabel;
  final bool isOpen;
  final String openTime;
  final String closeTime;

  VenueOperatingDayConfig copyWith({
    bool? isOpen,
    String? openTime,
    String? closeTime,
  }) {
    return VenueOperatingDayConfig(
      dayKey: dayKey,
      dayLabel: dayLabel,
      isOpen: isOpen ?? this.isOpen,
      openTime: openTime ?? this.openTime,
      closeTime: closeTime ?? this.closeTime,
    );
  }

  Map<String, dynamic> toHoursJson() => <String, dynamic>{
        'closed': !isOpen,
        'open': openTime,
        'close': closeTime,
        'ranges': isOpen
            ? <Map<String, dynamic>>[
                {'open': openTime, 'close': closeTime},
              ]
            : const <Map<String, dynamic>>[],
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is VenueOperatingDayConfig &&
          dayKey == other.dayKey &&
          dayLabel == other.dayLabel &&
          isOpen == other.isOpen &&
          openTime == other.openTime &&
          closeTime == other.closeTime;

  @override
  int get hashCode =>
      Object.hash(dayKey, dayLabel, isOpen, openTime, closeTime);
}

@immutable
class AdminVenueMediaItem {
  const AdminVenueMediaItem({
    required this.id,
    required this.kind,
    required this.thumbUrl,
    required this.cardUrl,
    required this.heroUrl,
    required this.fullUrl,
    required this.caption,
    required this.altText,
    required this.sortOrder,
    required this.isCover,
    this.variantStatus = 'ready',
    this.uploadProgress,
  });

  factory AdminVenueMediaItem.fromJson(Map<String, dynamic> json) {
    final variants =
        ((json['url_variants'] ?? json['variants']) as Map?)
            ?.cast<String, dynamic>();
    final fallbackUrl =
        (json['url'] ?? json['external_url'] ?? json['public_url'] ?? '')
            .toString();
    final thumb =
        (variants?['thumb'] ?? json['thumb_url'] ?? fallbackUrl).toString();
    final card = (variants?['card'] ?? json['card_url'] ?? thumb).toString();
    final hero = (variants?['hero'] ?? json['hero_url'] ?? card).toString();
    final full = (variants?['full'] ?? json['full_url'] ?? hero).toString();
    return AdminVenueMediaItem(
      id: (json['id'] ?? '').toString(),
      kind: MediaKind.fromWire((json['kind'] as String?) ?? 'photo'),
      thumbUrl: thumb,
      cardUrl: card,
      heroUrl: hero,
      fullUrl: full,
      caption: (json['caption'] as String?) ?? '',
      altText: (json['alt_text'] as String?) ?? '',
      sortOrder: (json['sort_order'] as num?)?.toInt() ?? 0,
      isCover: (json['is_cover'] as bool?) ?? false,
      variantStatus:
          (json['status'] ?? json['processing_status'] ?? 'ready').toString(),
    );
  }

  final String id;
  final MediaKind kind;
  final String thumbUrl;
  final String cardUrl;
  final String heroUrl;
  final String fullUrl;
  final String caption;
  final String altText;
  final int sortOrder;
  final bool isCover;
  final String variantStatus;
  final double? uploadProgress;

  AdminVenueMediaItem copyWith({
    MediaKind? kind,
    String? caption,
    String? altText,
    int? sortOrder,
    bool? isCover,
    String? variantStatus,
    double? uploadProgress,
  }) {
    return AdminVenueMediaItem(
      id: id,
      kind: kind ?? this.kind,
      thumbUrl: thumbUrl,
      cardUrl: cardUrl,
      heroUrl: heroUrl,
      fullUrl: fullUrl,
      caption: caption ?? this.caption,
      altText: altText ?? this.altText,
      sortOrder: sortOrder ?? this.sortOrder,
      isCover: isCover ?? this.isCover,
      variantStatus: variantStatus ?? this.variantStatus,
      uploadProgress: uploadProgress ?? this.uploadProgress,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AdminVenueMediaItem &&
          id == other.id &&
          kind == other.kind &&
          thumbUrl == other.thumbUrl &&
          cardUrl == other.cardUrl &&
          heroUrl == other.heroUrl &&
          fullUrl == other.fullUrl &&
          caption == other.caption &&
          altText == other.altText &&
          sortOrder == other.sortOrder &&
          isCover == other.isCover &&
          variantStatus == other.variantStatus &&
          uploadProgress == other.uploadProgress;

  @override
  int get hashCode => Object.hash(
        id,
        kind,
        thumbUrl,
        cardUrl,
        heroUrl,
        fullUrl,
        caption,
        altText,
        sortOrder,
        isCover,
        variantStatus,
        uploadProgress,
      );
}

@immutable
class VenueAddonOffer {
  const VenueAddonOffer({
    required this.addonId,
    required this.name,
    required this.unit,
    required this.defaultPricePaise,
    required this.enabled,
    this.overridePricePaise,
  });

  factory VenueAddonOffer.fromJson(Map<String, dynamic> json) {
    return VenueAddonOffer(
      addonId: (json['addon_id'] ?? json['id'] ?? '').toString(),
      name: (json['name'] as String?) ?? '',
      unit: AddonUnit.fromWire((json['unit'] as String?) ?? 'piece'),
      defaultPricePaise:
          (json['base_price_paise'] as num?)?.toInt() ??
              (json['price_paise'] as num?)?.toInt() ??
              0,
      enabled: (json['enabled'] as bool?) ?? true,
      overridePricePaise: (json['price_override_paise'] as num?)?.toInt(),
    );
  }

  final String addonId;
  final String name;
  final AddonUnit unit;
  final int defaultPricePaise;
  final bool enabled;
  final int? overridePricePaise;

  int get effectivePricePaise => overridePricePaise ?? defaultPricePaise;

  VenueAddonOffer copyWith({
    bool? enabled,
    int? overridePricePaise,
    bool clearOverride = false,
  }) {
    return VenueAddonOffer(
      addonId: addonId,
      name: name,
      unit: unit,
      defaultPricePaise: defaultPricePaise,
      enabled: enabled ?? this.enabled,
      overridePricePaise:
          clearOverride ? null : (overridePricePaise ?? this.overridePricePaise),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is VenueAddonOffer &&
          addonId == other.addonId &&
          name == other.name &&
          unit == other.unit &&
          defaultPricePaise == other.defaultPricePaise &&
          enabled == other.enabled &&
          overridePricePaise == other.overridePricePaise;

  @override
  int get hashCode => Object.hash(
        addonId,
        name,
        unit,
        defaultPricePaise,
        enabled,
        overridePricePaise,
      );
}

@immutable
class AdminVenueItem {
  const AdminVenueItem({
    required this.id,
    required this.slug,
    required this.name,
    required this.category,
    required this.capacity,
    required this.locationText,
    required this.description,
    required this.rulesText,
    required this.bookingMode,
    required this.status,
    required this.bufferMinutes,
    required this.minLeadHours,
    required this.maxAdvanceDays,
    required this.maxDurationHours,
    required this.cleaningFeePaise,
    required this.operatingDays,
    required this.facilityIds,
    required this.media,
    required this.addonOffers,
    required this.seatingLayoutsSummary,
    this.approvalPolicyId,
    this.inFlightRequestsCount = 0,
    this.hourlyRatePaise = 250000,
    this.halfDayRatePaise = 3000000,
    this.fullDayRatePaise = 5000000,
    this.publishedVersion = 1,
    this.hasPendingDraft = false,
    this.lastChangedBy = 'Priya Nair',
    this.lastChangedRelative = '2 hours ago',
    this.tags = const [],
    this.videoUrl,
    this.tour360Url,
    this.sortOrder = 0,
    this.departmentCode,
    this.hodName,
    this.hodPhone,
    this.hodEmail,
  });

  factory AdminVenueItem.fromJson(Map<String, dynamic> json) {
    final hasPendingDraft = (json['has_pending_draft'] as bool?) ?? false;
    final pendingDraft = json['pending_draft_content'];
    final effective = hasPendingDraft && pendingDraft is Map
        ? <String, dynamic>{
            ...json,
            ...pendingDraft.cast<String, dynamic>(),
          }
        : json;

    final mediaList = (json['media'] as List?) ?? const [];
    final facList = (json['facilities'] as List?) ?? const [];
    final addonList = (json['addons'] as List?) ?? const [];
    final rawHours =
        (effective['hours'] as Map?)?.cast<String, dynamic>() ?? const {};
    const dayOrder = [
      ('mon', 'Monday'),
      ('tue', 'Tuesday'),
      ('wed', 'Wednesday'),
      ('thu', 'Thursday'),
      ('fri', 'Friday'),
      ('sat', 'Saturday'),
      ('sun', 'Sunday'),
    ];
    final days = [
      for (final d in dayOrder)
        _parseDayConfig(d.$1, d.$2, rawHours[d.$1]),
    ];

    final rateCards = (json['rate_cards'] as List?) ?? const [];
    var hourly = 250000;
    var halfDay = 3000000;
    var fullDay = 5000000;
    for (final card in rateCards) {
      if (card is Map) {
        hourly = (card['hourly_paise'] as num?)?.toInt() ?? hourly;
        halfDay = (card['half_day_paise'] as num?)?.toInt() ?? halfDay;
        fullDay = (card['full_day_paise'] as num?)?.toInt() ?? fullDay;
        break;
      }
    }

    final layouts =
        (effective['seating_layouts'] as Map?)?.cast<String, dynamic>();
    final capacity = (effective['capacity'] as num?)?.toInt() ?? 100;
    final layoutLabel = layouts == null || layouts.isEmpty
        ? 'Theatre $capacity'
        : layouts.entries.map((e) => '${e.key}: ${e.value}').join(' · ');

    return AdminVenueItem(
      id: (json['id'] ?? '').toString(),
      slug: (effective['slug'] as String?) ?? '',
      name: (effective['name'] as String?) ?? '',
      category: (effective['category'] as String?) ?? 'auditorium',
      capacity: capacity,
      locationText: (effective['location_text'] as String?) ?? '',
      description: (effective['description'] as String?) ?? '',
      rulesText: (effective['rules_text'] as String?) ?? '',
      bookingMode: BookingMode.fromWire(
        (json['booking_mode'] as String?) ?? 'request',
      ),
      approvalPolicyId: json['approval_policy_id']?.toString(),
      status:
          VenueStatus.fromWire((effective['status'] as String?) ?? 'active'),
      bufferMinutes: (effective['buffer_minutes'] as num?)?.toInt() ?? 30,
      minLeadHours: (effective['min_lead_hours'] as num?)?.toInt() ?? 24,
      maxAdvanceDays: (effective['max_advance_days'] as num?)?.toInt() ?? 30,
      maxDurationHours: (effective['max_duration_hours'] as num?)?.toInt() ?? 72,
      cleaningFeePaise:
          (effective['cleaning_fee_paise'] as num?)?.toInt() ?? 200000,
      operatingDays: days,
      facilityIds: [
        for (final f in facList)
          if (f is Map) (f['id'] ?? f['facility_id'] ?? '').toString(),
      ],
      media: [
        for (final m in mediaList)
          if (m is Map) AdminVenueMediaItem.fromJson(m.cast<String, dynamic>()),
      ],
      addonOffers: [
        for (final a in addonList)
          if (a is Map) VenueAddonOffer.fromJson(a.cast<String, dynamic>()),
      ],
      seatingLayoutsSummary: layoutLabel,
      hourlyRatePaise: hourly,
      halfDayRatePaise: halfDay,
      fullDayRatePaise: fullDay,
      publishedVersion: (json['published_version'] as num?)?.toInt() ?? 1,
      hasPendingDraft: hasPendingDraft,
      tags: [
        for (final t in (effective['tags'] as List?) ?? const []) t.toString(),
      ],
      videoUrl: effective['video_url']?.toString(),
      tour360Url: effective['tour_360_url']?.toString(),
      sortOrder: (effective['sort_order'] as num?)?.toInt() ?? 0,
      departmentCode: effective['department_code']?.toString(),
      hodName: effective['hod_name']?.toString(),
      hodPhone: effective['hod_phone']?.toString(),
      hodEmail: effective['hod_email']?.toString(),
    );
  }

  static VenueOperatingDayConfig _parseDayConfig(
    String key,
    String label,
    dynamic raw,
  ) {
    if (raw is Map) {
      final closed = (raw['closed'] as bool?) ?? false;
      final ranges = (raw['ranges'] as List?) ?? const [];
      if (!closed && ranges.isNotEmpty && ranges.first is Map) {
        final first = (ranges.first as Map).cast<String, dynamic>();
        return VenueOperatingDayConfig(
          dayKey: key,
          dayLabel: label,
          isOpen: true,
          openTime: (first['open'] ?? first['start'] ?? raw['open'])
                  ?.toString() ??
              '08:00',
          closeTime: (first['close'] ?? first['end'] ?? raw['close'])
                  ?.toString() ??
              '20:00',
        );
      }
      return VenueOperatingDayConfig(
        dayKey: key,
        dayLabel: label,
        isOpen: !closed,
        openTime: (raw['open'] ?? raw['start'])?.toString() ?? '08:00',
        closeTime: (raw['close'] ?? raw['end'])?.toString() ?? '20:00',
      );
    }
    return VenueOperatingDayConfig(
      dayKey: key,
      dayLabel: label,
      isOpen: key != 'sun',
      openTime: '08:00',
      closeTime: '20:00',
    );
  }

  final String id;
  final String slug;
  final String name;
  final String category;
  final int capacity;
  final String locationText;
  final String description;
  final String rulesText;
  final BookingMode bookingMode;
  final String? approvalPolicyId;
  final VenueStatus status;
  final int bufferMinutes;
  final int minLeadHours;
  final int maxAdvanceDays;
  final int maxDurationHours;
  final int cleaningFeePaise;
  final List<VenueOperatingDayConfig> operatingDays;
  final List<String> facilityIds;
  final List<AdminVenueMediaItem> media;
  final List<VenueAddonOffer> addonOffers;
  final String seatingLayoutsSummary;
  final int inFlightRequestsCount;
  final int hourlyRatePaise;
  final int halfDayRatePaise;
  final int fullDayRatePaise;
  final int publishedVersion;
  final bool hasPendingDraft;
  final String lastChangedBy;
  final String lastChangedRelative;
  final List<String> tags;
  final String? videoUrl;
  final String? tour360Url;
  final int sortOrder;
  final String? departmentCode;
  final String? hodName;
  final String? hodPhone;
  final String? hodEmail;

  Map<String, dynamic> hoursToJson() => <String, dynamic>{
        for (final day in operatingDays) day.dayKey: day.toHoursJson(),
      };

  Map<String, int> get seatingLayoutsMap {
    final trimmed = seatingLayoutsSummary.trim();
    if (trimmed.isEmpty) return const {};
    final result = <String, int>{};
    for (final part in trimmed.split(RegExp(r'[·,\n]+'))) {
      final segment = part.trim();
      if (segment.isEmpty) continue;
      final colonIdx = segment.indexOf(':');
      if (colonIdx > 0) {
        final name = segment.substring(0, colonIdx).trim();
        final digits =
            segment.substring(colonIdx + 1).replaceAll(RegExp('[^0-9]'), '');
        final count = int.tryParse(digits);
        if (name.isNotEmpty && count != null && count > 0) {
          result[name] = count;
        }
      } else {
        final match = RegExp(r'^(.+?)\s+(\d[\d,]*)$').firstMatch(segment);
        if (match != null) {
          final name = match.group(1)!.trim();
          final count =
              int.tryParse(match.group(2)!.replaceAll(',', ''));
          if (name.isNotEmpty && count != null && count > 0) {
            result[name] = count;
          }
        }
      }
    }
    if (result.isEmpty) {
      result['Theatre'] = capacity;
    }
    return result;
  }

  AdminVenueItem copyWith({
    String? slug,
    String? name,
    String? category,
    int? capacity,
    String? locationText,
    String? description,
    String? rulesText,
    BookingMode? bookingMode,
    String? approvalPolicyId,
    bool clearApprovalPolicy = false,
    VenueStatus? status,
    int? bufferMinutes,
    int? minLeadHours,
    int? maxAdvanceDays,
    int? maxDurationHours,
    int? cleaningFeePaise,
    List<VenueOperatingDayConfig>? operatingDays,
    List<String>? facilityIds,
    List<AdminVenueMediaItem>? media,
    List<VenueAddonOffer>? addonOffers,
    String? seatingLayoutsSummary,
    int? inFlightRequestsCount,
    int? hourlyRatePaise,
    int? halfDayRatePaise,
    int? fullDayRatePaise,
    int? publishedVersion,
    bool? hasPendingDraft,
    String? lastChangedBy,
    String? lastChangedRelative,
    List<String>? tags,
    String? videoUrl,
    String? tour360Url,
    int? sortOrder,
    String? departmentCode,
    String? hodName,
    String? hodPhone,
    String? hodEmail,
  }) {
    return AdminVenueItem(
      id: id,
      slug: slug ?? this.slug,
      name: name ?? this.name,
      category: category ?? this.category,
      capacity: capacity ?? this.capacity,
      locationText: locationText ?? this.locationText,
      description: description ?? this.description,
      rulesText: rulesText ?? this.rulesText,
      bookingMode: bookingMode ?? this.bookingMode,
      approvalPolicyId: clearApprovalPolicy
          ? null
          : (approvalPolicyId ?? this.approvalPolicyId),
      status: status ?? this.status,
      bufferMinutes: bufferMinutes ?? this.bufferMinutes,
      minLeadHours: minLeadHours ?? this.minLeadHours,
      maxAdvanceDays: maxAdvanceDays ?? this.maxAdvanceDays,
      maxDurationHours: maxDurationHours ?? this.maxDurationHours,
      cleaningFeePaise: cleaningFeePaise ?? this.cleaningFeePaise,
      operatingDays: operatingDays ?? this.operatingDays,
      facilityIds: facilityIds ?? this.facilityIds,
      media: media ?? this.media,
      addonOffers: addonOffers ?? this.addonOffers,
      seatingLayoutsSummary:
          seatingLayoutsSummary ?? this.seatingLayoutsSummary,
      inFlightRequestsCount:
          inFlightRequestsCount ?? this.inFlightRequestsCount,
      hourlyRatePaise: hourlyRatePaise ?? this.hourlyRatePaise,
      halfDayRatePaise: halfDayRatePaise ?? this.halfDayRatePaise,
      fullDayRatePaise: fullDayRatePaise ?? this.fullDayRatePaise,
      publishedVersion: publishedVersion ?? this.publishedVersion,
      hasPendingDraft: hasPendingDraft ?? this.hasPendingDraft,
      lastChangedBy: lastChangedBy ?? this.lastChangedBy,
      lastChangedRelative: lastChangedRelative ?? this.lastChangedRelative,
      tags: tags ?? this.tags,
      videoUrl: videoUrl ?? this.videoUrl,
      tour360Url: tour360Url ?? this.tour360Url,
      sortOrder: sortOrder ?? this.sortOrder,
      departmentCode: departmentCode ?? this.departmentCode,
      hodName: hodName ?? this.hodName,
      hodPhone: hodPhone ?? this.hodPhone,
      hodEmail: hodEmail ?? this.hodEmail,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AdminVenueItem &&
          id == other.id &&
          slug == other.slug &&
          name == other.name &&
          category == other.category &&
          capacity == other.capacity &&
          locationText == other.locationText &&
          description == other.description &&
          rulesText == other.rulesText &&
          bookingMode == other.bookingMode &&
          approvalPolicyId == other.approvalPolicyId &&
          status == other.status &&
          bufferMinutes == other.bufferMinutes &&
          minLeadHours == other.minLeadHours &&
          maxAdvanceDays == other.maxAdvanceDays &&
          maxDurationHours == other.maxDurationHours &&
          cleaningFeePaise == other.cleaningFeePaise &&
          listEquals(operatingDays, other.operatingDays) &&
          listEquals(facilityIds, other.facilityIds) &&
          listEquals(media, other.media) &&
          listEquals(addonOffers, other.addonOffers) &&
          seatingLayoutsSummary == other.seatingLayoutsSummary &&
          inFlightRequestsCount == other.inFlightRequestsCount &&
          hourlyRatePaise == other.hourlyRatePaise &&
          halfDayRatePaise == other.halfDayRatePaise &&
          fullDayRatePaise == other.fullDayRatePaise &&
          publishedVersion == other.publishedVersion &&
          hasPendingDraft == other.hasPendingDraft &&
          listEquals(tags, other.tags) &&
          videoUrl == other.videoUrl &&
          tour360Url == other.tour360Url &&
          sortOrder == other.sortOrder &&
          departmentCode == other.departmentCode &&
          hodName == other.hodName &&
          hodPhone == other.hodPhone &&
          hodEmail == other.hodEmail;

  @override
  int get hashCode => Object.hashAll([
        id,
        slug,
        name,
        category,
        capacity,
        locationText,
        description,
        rulesText,
        bookingMode,
        approvalPolicyId,
        status,
        bufferMinutes,
        minLeadHours,
        maxAdvanceDays,
        maxDurationHours,
        cleaningFeePaise,
        Object.hashAll(operatingDays),
        Object.hashAll(facilityIds),
        Object.hashAll(media),
        Object.hashAll(addonOffers),
        seatingLayoutsSummary,
        inFlightRequestsCount,
        hourlyRatePaise,
        halfDayRatePaise,
        fullDayRatePaise,
        publishedVersion,
        hasPendingDraft,
        Object.hashAll(tags),
        videoUrl,
        tour360Url,
        sortOrder,
        departmentCode,
        hodName,
        hodPhone,
        hodEmail,
      ]);
}

@immutable
class AdminFacilityItem {
  const AdminFacilityItem({
    required this.id,
    required this.name,
    required this.iconKey,
    required this.description,
    required this.sortOrder,
    this.assignedVenueIds = const [],
    this.bookingUsageCount = 0,
    this.isArchived = false,
  });

  factory AdminFacilityItem.fromJson(Map<String, dynamic> json) =>
      AdminFacilityItem(
        id: (json['id'] ?? '').toString(),
        name: (json['name'] as String?) ?? '',
        iconKey: (json['icon'] ?? json['icon_key'] ?? 'check_circle').toString(),
        description: (json['description'] as String?) ?? '',
        sortOrder: (json['sort_order'] as num?)?.toInt() ?? 0,
        assignedVenueIds: [
          for (final id in (json['venue_ids'] as List?) ?? const [])
            id.toString(),
        ],
        isArchived:
            json['archived_at'] != null || ((json['is_archived'] as bool?) ?? false),
      );

  final String id;
  final String name;
  final String iconKey;
  final String description;
  final int sortOrder;
  final List<String> assignedVenueIds;
  final int bookingUsageCount;
  final bool isArchived;

  AdminFacilityItem copyWith({
    String? name,
    String? iconKey,
    String? description,
    int? sortOrder,
    List<String>? assignedVenueIds,
    bool? isArchived,
  }) {
    return AdminFacilityItem(
      id: id,
      name: name ?? this.name,
      iconKey: iconKey ?? this.iconKey,
      description: description ?? this.description,
      sortOrder: sortOrder ?? this.sortOrder,
      assignedVenueIds: assignedVenueIds ?? this.assignedVenueIds,
      bookingUsageCount: bookingUsageCount,
      isArchived: isArchived ?? this.isArchived,
    );
  }
}

@immutable
class AdminAddonItem {
  const AdminAddonItem({
    required this.id,
    required this.name,
    required this.description,
    required this.unit,
    required this.unitPricePaise,
    required this.minQuantity,
    required this.maxQuantity,
    required this.stock,
    required this.active,
    required this.iconKey,
    this.imageUrl,
    this.defaultTags = const [],
    this.assignedVenueIds = const [],
    this.bookingUsageCount = 0,
  });

  factory AdminAddonItem.fromJson(Map<String, dynamic> json) => AdminAddonItem(
        id: (json['id'] ?? '').toString(),
        name: (json['name'] as String?) ?? '',
        description: (json['description'] as String?) ?? '',
        unit: AddonUnit.fromWire((json['unit'] as String?) ?? 'piece'),
        unitPricePaise:
            (json['price_paise'] as num?)?.toInt() ??
            (json['unit_price_paise'] as num?)?.toInt() ??
            0,
        minQuantity: (json['min_qty'] as num?)?.toInt() ?? 1,
        maxQuantity: (json['max_qty'] as num?)?.toInt() ?? 100,
        stock: (json['stock'] as num?)?.toInt() ?? 50,
        active: (json['is_active'] as bool?) ?? true,
        iconKey: (json['icon'] ?? json['icon_key'] ?? 'chair').toString(),
        imageUrl: (json['photo_url'] ?? json['image_url'])?.toString(),
        defaultTags: [
          for (final t in (json['default_tags'] as List?) ?? const [])
            t.toString(),
        ],
        assignedVenueIds: [
          for (final id in (json['venue_ids'] as List?) ?? const [])
            id.toString(),
        ],
      );

  final String id;
  final String name;
  final String description;
  final AddonUnit unit;
  final int unitPricePaise;
  final int minQuantity;
  final int maxQuantity;
  final int stock;
  final bool active;
  final String iconKey;
  final String? imageUrl;
  final List<String> defaultTags;
  final List<String> assignedVenueIds;
  final int bookingUsageCount;

  AdminAddonItem copyWith({
    String? name,
    String? description,
    AddonUnit? unit,
    int? unitPricePaise,
    int? minQuantity,
    int? maxQuantity,
    int? stock,
    bool? active,
    String? iconKey,
    String? imageUrl,
    List<String>? defaultTags,
    List<String>? assignedVenueIds,
  }) {
    return AdminAddonItem(
      id: id,
      name: name ?? this.name,
      description: description ?? this.description,
      unit: unit ?? this.unit,
      unitPricePaise: unitPricePaise ?? this.unitPricePaise,
      minQuantity: minQuantity ?? this.minQuantity,
      maxQuantity: maxQuantity ?? this.maxQuantity,
      stock: stock ?? this.stock,
      active: active ?? this.active,
      iconKey: iconKey ?? this.iconKey,
      imageUrl: imageUrl ?? this.imageUrl,
      defaultTags: defaultTags ?? this.defaultTags,
      assignedVenueIds: assignedVenueIds ?? this.assignedVenueIds,
      bookingUsageCount: bookingUsageCount,
    );
  }
}

@immutable
class AdminRateCardItem {
  const AdminRateCardItem({
    required this.id,
    required this.venueId,
    required this.venueName,
    required this.renterCategory,
    required this.hourlyPaise,
    required this.halfDayPaise,
    required this.fullDayPaise,
    required this.cleaningFeePaise,
  });

  factory AdminRateCardItem.fromJson(
    Map<String, dynamic> json, {
    String venueName = '',
  }) =>
      AdminRateCardItem(
        id: (json['id'] ?? '').toString(),
        venueId: (json['venue_id'] ?? '').toString(),
        venueName: (json['venue_name'] as String?) ?? venueName,
        renterCategory: RenterCategory.fromWire(
          (json['renter_category'] as String?) ?? 'external_organisation',
        ),
        hourlyPaise: (json['hourly_paise'] as num?)?.toInt() ?? 0,
        halfDayPaise: (json['half_day_paise'] as num?)?.toInt() ?? 0,
        fullDayPaise: (json['full_day_paise'] as num?)?.toInt() ?? 0,
        cleaningFeePaise: (json['cleaning_fee_paise'] as num?)?.toInt() ?? 0,
      );

  final String id;
  final String venueId;
  final String venueName;
  final RenterCategory renterCategory;
  final int hourlyPaise;
  final int halfDayPaise;
  final int fullDayPaise;
  final int cleaningFeePaise;

  AdminRateCardItem copyWith({
    String? venueName,
    int? hourlyPaise,
    int? halfDayPaise,
    int? fullDayPaise,
    int? cleaningFeePaise,
  }) {
    return AdminRateCardItem(
      id: id,
      venueId: venueId,
      venueName: venueName ?? this.venueName,
      renterCategory: renterCategory,
      hourlyPaise: hourlyPaise ?? this.hourlyPaise,
      halfDayPaise: halfDayPaise ?? this.halfDayPaise,
      fullDayPaise: fullDayPaise ?? this.fullDayPaise,
      cleaningFeePaise: cleaningFeePaise ?? this.cleaningFeePaise,
    );
  }
}

@immutable
class AdminPricingRuleItem {
  const AdminPricingRuleItem({
    required this.id,
    required this.name,
    required this.scope,
    required this.type,
    required this.percentage,
    required this.plainSummary,
    required this.isActive,
    required this.priority,
    this.minDurationDays,
    this.weekendOnly = false,
  });

  factory AdminPricingRuleItem.fromJson(Map<String, dynamic> json) {
    final pct = (json['percent'] as num?)?.toInt() ??
        ((json['config'] as Map?)?['percent'] as num?)?.toInt() ??
        15;
    final summary = (json['plain_summary'] as String?) ??
        (json['summary'] as String?) ??
        '${json['name'] ?? 'Pricing rule'}: $pct%';
    return AdminPricingRuleItem(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] as String?) ?? 'Rule',
      scope: (json['scope'] as String?) ?? 'global',
      type: (json['type'] as String?) ?? 'surcharge',
      percentage: pct,
      plainSummary: summary,
      isActive: (json['is_active'] as bool?) ?? true,
      priority: (json['priority'] as num?)?.toInt() ?? 100,
    );
  }

  final String id;
  final String name;
  final String scope;
  final String type;
  final int percentage;
  final String plainSummary;
  final bool isActive;
  final int priority;
  final int? minDurationDays;
  final bool weekendOnly;

  AdminPricingRuleItem copyWith({
    String? name,
    String? scope,
    String? type,
    int? percentage,
    String? plainSummary,
    bool? isActive,
    int? priority,
  }) {
    return AdminPricingRuleItem(
      id: id,
      name: name ?? this.name,
      scope: scope ?? this.scope,
      type: type ?? this.type,
      percentage: percentage ?? this.percentage,
      plainSummary: plainSummary ?? this.plainSummary,
      isActive: isActive ?? this.isActive,
      priority: priority ?? this.priority,
      minDurationDays: minDurationDays,
      weekendOnly: weekendOnly,
    );
  }
}

@immutable
class BookingRulesConfig {
  const BookingRulesConfig({
    required this.advanceWindowDays,
    required this.minLeadHours,
    required this.maxDurationHours,
    required this.holdMinutes,
    required this.paymentDeadlineHours,
    required this.defaultBufferMinutes,
    required this.operatingStartTime,
    required this.operatingEndTime,
    required this.sundayClosed,
  });

  final int advanceWindowDays;
  final int minLeadHours;
  final int maxDurationHours;
  final int holdMinutes;
  final int paymentDeadlineHours;
  final int defaultBufferMinutes;
  final String operatingStartTime;
  final String operatingEndTime;
  final bool sundayClosed;

  BookingRulesConfig copyWith({
    int? advanceWindowDays,
    int? minLeadHours,
    int? maxDurationHours,
    int? holdMinutes,
    int? paymentDeadlineHours,
    int? defaultBufferMinutes,
    String? operatingStartTime,
    String? operatingEndTime,
    bool? sundayClosed,
  }) {
    return BookingRulesConfig(
      advanceWindowDays: advanceWindowDays ?? this.advanceWindowDays,
      minLeadHours: minLeadHours ?? this.minLeadHours,
      maxDurationHours: maxDurationHours ?? this.maxDurationHours,
      holdMinutes: holdMinutes ?? this.holdMinutes,
      paymentDeadlineHours: paymentDeadlineHours ?? this.paymentDeadlineHours,
      defaultBufferMinutes: defaultBufferMinutes ?? this.defaultBufferMinutes,
      operatingStartTime: operatingStartTime ?? this.operatingStartTime,
      operatingEndTime: operatingEndTime ?? this.operatingEndTime,
      sundayClosed: sundayClosed ?? this.sundayClosed,
    );
  }
}

@immutable
class BlackoutItem {
  const BlackoutItem({
    required this.id,
    required this.dateIso,
    required this.reason,
    required this.title,
    this.venueId,
    this.venueName,
  });

  final String id;
  final String dateIso;
  final BlockReason reason;
  final String title;
  final String? venueId;
  final String? venueName;
}

@immutable
class SimulatedPriceLine {
  const SimulatedPriceLine({
    required this.label,
    required this.amountPaise,
    this.subtitle,
    this.isDeduction = false,
  });

  final String label;
  final int amountPaise;
  final String? subtitle;
  final bool isDeduction;
}

@immutable
class SimulatedPriceQuote {
  const SimulatedPriceQuote({
    required this.lines,
    required this.taxableSubtotalPaise,
    required this.gstPaise,
    required this.cgstPaise,
    required this.sgstPaise,
    required this.depositPaise,
    required this.totalPayablePaise,
    required this.taxNote,
  });

  final List<SimulatedPriceLine> lines;
  final int taxableSubtotalPaise;
  final int gstPaise;
  final int cgstPaise;
  final int sgstPaise;
  final int depositPaise;
  final int totalPayablePaise;
  final String taxNote;
}

@immutable
class VersionHistoryEntry {
  const VersionHistoryEntry({
    required this.version,
    required this.status,
    required this.actorName,
    required this.createdAtLabel,
    this.note,
  });

  final int version;
  final VersionedDocStatus status;
  final String actorName;
  final String createdAtLabel;
  final String? note;
}

@immutable
class AdminCmsBlockItem {
  const AdminCmsBlockItem({
    required this.key,
    required this.title,
    required this.category,
    required this.bodyHtml,
    required this.publishedVersion,
    required this.hasDraft,
    required this.lastChangedBy,
    required this.lastChangedRelative,
    this.faqs = const [],
    this.banners = const [],
    this.onboardingSteps = const [],
    this.emptyStates = const {},
    this.note = '',
    this.rawContent = const {},
  });

  factory AdminCmsBlockItem.fromApi(
    Map<String, dynamic> json, {
    Map<String, dynamic>? overrideContent,
  }) {
    final key = (json['key'] ?? '').toString();
    final hasDraft =
        (json['has_pending_draft'] as bool?) ?? (json['has_draft'] as bool?) ?? false;
    final draftMap = (json['draft_content'] as Map?)?.cast<String, dynamic>();
    final contentMap = (json['content'] as Map?)?.cast<String, dynamic>();
    final effective = overrideContent ??
        (hasDraft && draftMap != null && draftMap.isNotEmpty
            ? draftMap
            : (contentMap ?? const <String, dynamic>{}));

    final category = switch (key) {
      'banners' || 'landing' => 'Discovery',
      'faqs' || 'onboarding' || 'empty_states' => 'Help',
      'cancellation_policy' || 'terms' || 'privacy' => 'Policies',
      _ => 'Content',
    };

    final defaultTitle = switch (key) {
      'banners' => 'Explore Hero Banners',
      'faqs' => 'Frequently Asked Questions',
      'onboarding' => 'Renter Onboarding Steps',
      'empty_states' => 'Empty State Messages',
      'cancellation_policy' => 'Cancellation & Refund Policy',
      'terms' => 'Terms of Venue Use',
      'privacy' => 'Privacy Policy',
      'landing' => 'Landing Page Copy',
      _ => key.isEmpty ? 'Content' : key,
    };

    final faqs = <({String question, String answer, String group})>[];
    final groupsRaw = (effective['groups'] as List?) ?? const [];
    for (final grp in groupsRaw) {
      if (grp is Map) {
        final grpTitle = (grp['title'] ?? 'General').toString();
        for (final item in (grp['items'] as List?) ?? const []) {
          if (item is Map) {
            faqs.add((
              group: grpTitle,
              question: (item['q'] ?? item['question'] ?? '').toString(),
              answer: (item['a'] ?? item['answer'] ?? '').toString(),
            ),);
          }
        }
      }
    }

    final banners = <({
      String id,
      String title,
      String subtitle,
      String linkUrl,
      String? imageUrl,
      bool active,
    })>[];
    final bannerItems = (effective['items'] as List?) ?? const [];
    for (var i = 0; i < bannerItems.length; i++) {
      final item = bannerItems[i];
      if (item is Map) {
        final rawSlug = item['link_slug']?.toString();
        final rawUrl = item['link_url']?.toString();
        final linkUrl = (rawUrl != null && rawUrl.isNotEmpty)
            ? rawUrl
            : (rawSlug != null && rawSlug.isNotEmpty ? '/venues/$rawSlug' : '');
        banners.add((
          id: (item['id'] ?? 'banner-${i + 1}').toString(),
          title: (item['title'] ?? '').toString(),
          subtitle: (item['subtitle'] ?? '').toString(),
          linkUrl: linkUrl,
          imageUrl: item['image_url']?.toString(),
          active: (item['active'] as bool?) ?? true,
        ),);
      }
    }

    final onboardingSteps = <({String numeral, String title, String line})>[];
    final stepsRaw = (effective['steps'] as List?) ?? const [];
    for (var i = 0; i < stepsRaw.length; i++) {
      final st = stepsRaw[i];
      if (st is Map) {
        onboardingSteps.add((
          numeral: (st['numeral'] ?? '${i + 1}'.padLeft(2, '0')).toString(),
          title: (st['title'] ?? '').toString(),
          line: (st['line'] ?? st['description'] ?? '').toString(),
        ),);
      }
    }

    final emptyStates = <String, String>{};
    if (key == 'empty_states') {
      for (final entry in effective.entries) {
        if (entry.key != 'title' &&
            entry.key != 'body_html' &&
            entry.value is String) {
          emptyStates[entry.key] = entry.value as String;
        }
      }
    }

    return AdminCmsBlockItem(
      key: key,
      title: (effective['title'] ?? json['title'] ?? defaultTitle).toString(),
      category: category,
      bodyHtml:
          (effective['body_html'] ?? json['body_html'] ?? '').toString(),
      publishedVersion: (json['published_version'] as num?)?.toInt() ?? 1,
      hasDraft: hasDraft,
      lastChangedBy: (json['last_changed_by'] as String?) ?? 'Administration',
      lastChangedRelative:
          (json['updated_at'] as String?) ?? 'Recently',
      faqs: faqs,
      banners: banners,
      onboardingSteps: onboardingSteps,
      emptyStates: emptyStates,
      note: (effective['note'] ?? '').toString(),
      rawContent: Map<String, dynamic>.from(effective),
    );
  }

  final String key;
  final String title;
  final String category;
  final String bodyHtml;
  final int publishedVersion;
  final bool hasDraft;
  final String lastChangedBy;
  final String lastChangedRelative;
  final List<({String question, String answer, String group})> faqs;
  final List<({
    String id,
    String title,
    String subtitle,
    String linkUrl,
    String? imageUrl,
    bool active,
  })> banners;
  final List<({String numeral, String title, String line})> onboardingSteps;
  final Map<String, String> emptyStates;
  final String note;
  final Map<String, dynamic> rawContent;

  /// Serializes this block back to backend CMS JSONB while preserving unknown keys.
  Map<String, dynamic> toContentJson() {
    final out = Map<String, dynamic>.from(rawContent);
    if (title.isNotEmpty ||
        rawContent.containsKey('title') ||
        key == 'terms' ||
        key == 'privacy' ||
        key == 'cancellation_policy' ||
        key == 'landing') {
      out['title'] = title;
    }
    if (bodyHtml.isNotEmpty ||
        rawContent.containsKey('body_html') ||
        key == 'terms' ||
        key == 'privacy' ||
        key == 'cancellation_policy' ||
        key == 'landing') {
      out['body_html'] = bodyHtml;
    }
    if (key == 'cancellation_policy' ||
        note.isNotEmpty ||
        rawContent.containsKey('note')) {
      out['note'] = note;
    }
    if (key == 'faqs' || faqs.isNotEmpty || rawContent.containsKey('groups')) {
      final grouped = <String, List<Map<String, String>>>{};
      for (final f in faqs) {
        final grp = f.group.trim().isEmpty ? 'General' : f.group.trim();
        grouped.putIfAbsent(grp, () => <Map<String, String>>[]).add({
          'q': f.question,
          'a': f.answer,
        });
      }
      out['groups'] = [
        for (final entry in grouped.entries)
          <String, dynamic>{
            'title': entry.key,
            'items': entry.value,
          },
      ];
    }
    if (key == 'banners' ||
        banners.isNotEmpty ||
        rawContent.containsKey('items')) {
      out['items'] = [
        for (var i = 0; i < banners.length; i++)
          <String, dynamic>{
            'id': banners[i].id.isEmpty ? 'banner-${i + 1}' : banners[i].id,
            'title': banners[i].title,
            'subtitle': banners[i].subtitle,
            if (banners[i].linkUrl.startsWith('/venues/'))
              'link_slug': banners[i].linkUrl.replaceFirst('/venues/', '')
            else if (!banners[i].linkUrl.contains('/'))
              'link_slug': banners[i].linkUrl,
            'link_url': banners[i].linkUrl,
            if (banners[i].imageUrl != null && banners[i].imageUrl!.isNotEmpty)
              'image_url': banners[i].imageUrl,
            'order': i + 1,
            'active': banners[i].active,
          },
      ];
    }
    if (key == 'onboarding' ||
        onboardingSteps.isNotEmpty ||
        rawContent.containsKey('steps')) {
      out['steps'] = [
        for (var i = 0; i < onboardingSteps.length; i++)
          <String, dynamic>{
            'numeral': onboardingSteps[i].numeral.isEmpty
                ? '${i + 1}'.padLeft(2, '0')
                : onboardingSteps[i].numeral,
            'title': onboardingSteps[i].title,
            'line': onboardingSteps[i].line,
          },
      ];
    }
    if (key == 'empty_states' || emptyStates.isNotEmpty) {
      for (final entry in emptyStates.entries) {
        out[entry.key] = entry.value;
      }
    }
    return out;
  }

  AdminCmsBlockItem copyWith({
    String? title,
    String? bodyHtml,
    int? publishedVersion,
    bool? hasDraft,
    String? lastChangedBy,
    String? lastChangedRelative,
    List<({String question, String answer, String group})>? faqs,
    List<({
      String id,
      String title,
      String subtitle,
      String linkUrl,
      String? imageUrl,
      bool active,
    })>? banners,
    List<({String numeral, String title, String line})>? onboardingSteps,
    Map<String, String>? emptyStates,
    String? note,
    Map<String, dynamic>? rawContent,
  }) {
    return AdminCmsBlockItem(
      key: key,
      title: title ?? this.title,
      category: category,
      bodyHtml: bodyHtml ?? this.bodyHtml,
      publishedVersion: publishedVersion ?? this.publishedVersion,
      hasDraft: hasDraft ?? this.hasDraft,
      lastChangedBy: lastChangedBy ?? this.lastChangedBy,
      lastChangedRelative: lastChangedRelative ?? this.lastChangedRelative,
      faqs: faqs ?? this.faqs,
      banners: banners ?? this.banners,
      onboardingSteps: onboardingSteps ?? this.onboardingSteps,
      emptyStates: emptyStates ?? this.emptyStates,
      note: note ?? this.note,
      rawContent: rawContent ?? this.rawContent,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AdminCmsBlockItem &&
          key == other.key &&
          title == other.title &&
          category == other.category &&
          bodyHtml == other.bodyHtml &&
          publishedVersion == other.publishedVersion &&
          hasDraft == other.hasDraft &&
          listEquals(faqs, other.faqs) &&
          listEquals(banners, other.banners) &&
          listEquals(onboardingSteps, other.onboardingSteps) &&
          mapEquals(emptyStates, other.emptyStates) &&
          note == other.note;

  @override
  int get hashCode => Object.hashAll([
        key,
        title,
        category,
        bodyHtml,
        publishedVersion,
        hasDraft,
        Object.hashAll(faqs),
        Object.hashAll(banners),
        Object.hashAll(onboardingSteps),
        Object.hashAll(emptyStates.entries),
        note,
      ]);
}

@immutable
class MeetingSlotItem {
  const MeetingSlotItem({
    required this.id,
    required this.dayOfWeek,
    required this.startTime,
    required this.endTime,
    required this.capacity,
    required this.isActive,
    this.slotMinutes,
  });

  static String dayLabelFromValue(dynamic raw) {
    if (raw is num) {
      return switch (raw.toInt()) {
        0 => 'Monday',
        1 => 'Tuesday',
        2 => 'Wednesday',
        3 => 'Thursday',
        4 => 'Friday',
        5 => 'Saturday',
        6 => 'Sunday',
        _ => 'Monday',
      };
    }
    return (raw as String?) ?? 'Monday';
  }

  final String id;
  final String dayOfWeek;
  final String startTime;
  final String endTime;
  final int capacity;
  final bool isActive;
  final int? slotMinutes;
}

@immutable
class CallbackRequestItem {
  const CallbackRequestItem({
    required this.id,
    required this.renterName,
    required this.phone,
    required this.preferredWindow,
    required this.topic,
    required this.status,
    required this.createdAtLabel,
    this.staffNote = '',
  });

  final String id;
  final String renterName;
  final String phone;
  final String preferredWindow;
  final String topic;
  final String status;
  final String createdAtLabel;
  final String staffNote;

  CallbackRequestItem copyWith({
    String? status,
    String? staffNote,
  }) {
    return CallbackRequestItem(
      id: id,
      renterName: renterName,
      phone: phone,
      preferredWindow: preferredWindow,
      topic: topic,
      status: status ?? this.status,
      createdAtLabel: createdAtLabel,
      staffNote: staffNote ?? this.staffNote,
    );
  }
}

@immutable
class AdminContactConfig {
  const AdminContactConfig({
    required this.phones,
    required this.email,
    required this.callbackHours,
    required this.meetingLinkTemplate,
    required this.autoReplyText,
    required this.slots,
    required this.callbacks,
  });

  final List<String> phones;
  final String email;
  final String callbackHours;
  final String meetingLinkTemplate;
  final String autoReplyText;
  final List<MeetingSlotItem> slots;
  final List<CallbackRequestItem> callbacks;

  AdminContactConfig copyWith({
    List<String>? phones,
    String? email,
    String? callbackHours,
    String? meetingLinkTemplate,
    String? autoReplyText,
    List<MeetingSlotItem>? slots,
    List<CallbackRequestItem>? callbacks,
  }) {
    return AdminContactConfig(
      phones: phones ?? this.phones,
      email: email ?? this.email,
      callbackHours: callbackHours ?? this.callbackHours,
      meetingLinkTemplate: meetingLinkTemplate ?? this.meetingLinkTemplate,
      autoReplyText: autoReplyText ?? this.autoReplyText,
      slots: slots ?? this.slots,
      callbacks: callbacks ?? this.callbacks,
    );
  }
}

@immutable
class AdminNotificationTemplateItem {
  const AdminNotificationTemplateItem({
    required this.id,
    required this.event,
    required this.channel,
    required this.subject,
    required this.body,
    required this.isActive,
    required this.variables,
    this.dltTemplateId = '',
  });

  final String id;
  final NotificationEvent event;
  final String channel;
  final String subject;
  final String body;
  final bool isActive;
  final List<String> variables;
  final String dltTemplateId;

  AdminNotificationTemplateItem copyWith({
    String? subject,
    String? body,
    bool? isActive,
    String? dltTemplateId,
  }) {
    return AdminNotificationTemplateItem(
      id: id,
      event: event,
      channel: channel,
      subject: subject ?? this.subject,
      body: body ?? this.body,
      isActive: isActive ?? this.isActive,
      variables: variables,
      dltTemplateId: dltTemplateId ?? this.dltTemplateId,
    );
  }
}

@immutable
class UserDocumentItem {
  const UserDocumentItem({
    required this.id,
    required this.kind,
    required this.fileName,
    required this.status,
  });

  final String id;
  final DocumentKind kind;
  final String fileName;
  final DocumentStatus status;

  UserDocumentItem copyWith({DocumentStatus? status}) => UserDocumentItem(
        id: id,
        kind: kind,
        fileName: fileName,
        status: status ?? this.status,
      );
}

@immutable
class AdminUserAccount {
  const AdminUserAccount({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
    required this.roleType,
    required this.isVerified,
    required this.isBlocked,
    this.blockReason,
    this.organisationName,
    this.designation,
    this.departmentCode,
    this.staffRole,
    this.smsRoutingRoles = const [],
    this.assignedVenueIds = const [],
    this.documents = const [],
    this.bookingsCount = 0,
    this.totpEnabled = true,
  });

  factory AdminUserAccount.fromJson(Map<String, dynamic> json) {
    final rawDocs = (json['documents'] as List?) ?? const [];
    final rawSmsRoles = (json['sms_routing_roles'] as List?) ?? const [];
    final rawVenues = (json['assigned_venue_ids'] as List?) ?? const [];
    final staffRoleRaw = json['staff_role']?.toString();
    return AdminUserAccount(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] as String?) ?? '',
      email: (json['email'] as String?) ?? '',
      phone: (json['phone'] as String?) ?? '',
      roleType: (json['role_type'] as String?) == 'staff'
          ? UserRoleType.staff
          : UserRoleType.renter,
      isVerified: (json['is_verified'] as bool?) ?? false,
      isBlocked: (json['is_blocked'] as bool?) ?? false,
      blockReason: json['block_reason']?.toString(),
      organisationName: json['organisation_name']?.toString(),
      designation: json['designation']?.toString(),
      departmentCode: json['department_code']?.toString(),
      staffRole: staffRoleRaw != null && staffRoleRaw.isNotEmpty
          ? StaffRoleName.fromWire(staffRoleRaw)
          : null,
      smsRoutingRoles: [
        for (final r in rawSmsRoles)
          if (r.toString().trim().isNotEmpty) r.toString().trim().toLowerCase(),
      ],
      assignedVenueIds: [
        for (final v in rawVenues) v.toString(),
      ],
      documents: [
        for (final d in rawDocs)
          if (d is Map)
            UserDocumentItem(
              id: (d['id'] ?? '').toString(),
              kind: DocumentKind.fromWire(
                (d['kind'] as String?) ?? 'other',
              ),
              fileName: (d['file_name'] ?? d['filename'] ?? 'document').toString(),
              status: DocumentStatus.fromWire(
                (d['status'] as String?) ?? 'pending',
              ),
            ),
      ],
      bookingsCount: (json['bookings_count'] as num?)?.toInt() ?? 0,
      totpEnabled: (json['totp_enabled'] as bool?) ?? false,
    );
  }

  final String id;
  final String name;
  final String email;
  final String phone;
  final UserRoleType roleType;
  final bool isVerified;
  final bool isBlocked;
  final String? blockReason;
  final String? organisationName;
  final String? designation;
  final String? departmentCode;
  final StaffRoleName? staffRole;
  final List<String> smsRoutingRoles; // 'principal' | 'management' | 'hod'
  final List<String> assignedVenueIds;
  final List<UserDocumentItem> documents;
  final int bookingsCount;
  final bool totpEnabled;

  String get effectiveDesignationLabel {
    final desig = (designation ?? '').trim();
    if (desig.isNotEmpty) return desig;
    if (staffRole != null) {
      return staffRole!.wireValue
          .replaceAll('_', ' ')
          .split(' ')
          .map(
            (w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}',
          )
          .join(' ');
    }
    return roleType == UserRoleType.staff ? 'Faculty / Staff' : 'Renter';
  }

  String get smsRoutingSummaryText {
    if (isBlocked) return 'Paused (account blocked)';
    if (smsRoutingRoles.isEmpty) return 'No automatic venue SMS alerts';
    final parts = <String>[];
    if (smsRoutingRoles.contains('principal')) {
      parts.add(
        'Principal alerts (Main Auditorium, CSE/ISE Seminar Halls, all venues & payments)',
      );
    }
    if (smsRoutingRoles.contains('management')) {
      parts.add(
        'Management alerts (Main Auditorium, all venues & payments)',
      );
    }
    if (smsRoutingRoles.contains('hod')) {
      final dept = (departmentCode ?? '').trim().toUpperCase();
      parts.add(
        dept.isNotEmpty
            ? '$dept HOD alerts ($dept Seminar Hall bookings only)'
            : 'Department HOD alerts (assign department code)',
      );
    }
    return parts.join(' · ');
  }

  AdminUserAccount copyWith({
    String? name,
    String? email,
    String? phone,
    bool? isVerified,
    bool? isBlocked,
    String? blockReason,
    String? organisationName,
    String? designation,
    bool clearDesignation = false,
    String? departmentCode,
    bool clearDepartmentCode = false,
    StaffRoleName? staffRole,
    List<String>? smsRoutingRoles,
    List<String>? assignedVenueIds,
    List<UserDocumentItem>? documents,
    bool? totpEnabled,
  }) {
    return AdminUserAccount(
      id: id,
      name: name ?? this.name,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      roleType: roleType,
      isVerified: isVerified ?? this.isVerified,
      isBlocked: isBlocked ?? this.isBlocked,
      blockReason: blockReason ?? this.blockReason,
      organisationName: organisationName ?? this.organisationName,
      designation: clearDesignation ? null : (designation ?? this.designation),
      departmentCode:
          clearDepartmentCode ? null : (departmentCode ?? this.departmentCode),
      staffRole: staffRole ?? this.staffRole,
      smsRoutingRoles: smsRoutingRoles ?? this.smsRoutingRoles,
      assignedVenueIds: assignedVenueIds ?? this.assignedVenueIds,
      documents: documents ?? this.documents,
      bookingsCount: bookingsCount,
      totpEnabled: totpEnabled ?? this.totpEnabled,
    );
  }
}

@immutable
class AdminBrandingConfig {
  const AdminBrandingConfig({
    required this.institutionName,
    required this.shortName,
    required this.address,
    required this.gstHeader,
    required this.gstFooter,
    required this.invoiceHeaderText,
    required this.accentPaletteKey,
    this.logoUrl,
  });

  final String institutionName;
  final String shortName;
  final String address;
  final String gstHeader;
  final String gstFooter;
  final String invoiceHeaderText;
  final String accentPaletteKey; // 'navy' | 'brass' | 'deep_navy'
  final String? logoUrl;

  AdminBrandingConfig copyWith({
    String? institutionName,
    String? shortName,
    String? address,
    String? gstHeader,
    String? gstFooter,
    String? invoiceHeaderText,
    String? accentPaletteKey,
    String? logoUrl,
  }) {
    return AdminBrandingConfig(
      institutionName: institutionName ?? this.institutionName,
      shortName: shortName ?? this.shortName,
      address: address ?? this.address,
      gstHeader: gstHeader ?? this.gstHeader,
      gstFooter: gstFooter ?? this.gstFooter,
      invoiceHeaderText: invoiceHeaderText ?? this.invoiceHeaderText,
      accentPaletteKey: accentPaletteKey ?? this.accentPaletteKey,
      logoUrl: logoUrl ?? this.logoUrl,
    );
  }
}

enum BroadcastAudience {
  allRenters('all_renters', 'All Renters'),
  allHods('hods', 'All Department HODs'),
  specificVenueHod('venue_hod', 'Specific Venue HOD'),
  customPhones('custom_phones', 'Custom Phone Numbers'),
  allStaff('all_staff', 'All Staff');

  const BroadcastAudience(this.wireValue, this.label);
  final String wireValue;
  final String label;

  static BroadcastAudience fromWire(String value) {
    if (value == 'all_hods') return BroadcastAudience.allHods;
    return values.firstWhere(
      (e) => e.wireValue == value,
      orElse: () => BroadcastAudience.allHods,
    );
  }
}

@immutable
class SmsPreviewDto {
  const SmsPreviewDto({
    required this.smsText,
    required this.charCount,
    required this.aiOptimized,
    this.withinLimit = true,
    this.segments = 1,
  });

  factory SmsPreviewDto.fromJson(Map<String, dynamic> json) {
    final text = (json['sms_text'] ??
            json['preview_text'] ??
            json['message'] ??
            json['body'] ??
            '')
        .toString();
    final chars = (json['char_count'] as num?)?.toInt() ??
        (json['length'] as num?)?.toInt() ??
        text.length;
    return SmsPreviewDto(
      smsText: text,
      charCount: chars,
      aiOptimized: (json['used_llm'] as bool?) ??
          (json['ai_optimized'] as bool?) ??
          (json['optimized'] as bool?) ??
          false,
      withinLimit: (json['within_limit'] as bool?) ?? chars <= 160,
      segments: (json['segments'] as num?)?.toInt() ??
          (chars <= 160 ? 1 : ((chars - 1) ~/ 153) + 1),
    );
  }

  final String smsText;
  final int charCount;
  final bool aiOptimized;
  final bool withinLimit;
  final int segments;
}

@immutable
class BroadcastRecord {
  const BroadcastRecord({
    required this.id,
    required this.title,
    required this.message,
    required this.audience,
    required this.inAppSentCount,
    required this.smsQueuedCount,
    required this.createdAtUtc,
    this.audienceLabel,
    this.smsBody,
    this.createdByName,
    this.confirmationMessage,
  });

  factory BroadcastRecord.fromJson(Map<String, dynamic> json) {
    final audience = (json['audience'] ?? 'hods').toString();
    final inApp = (json['in_app_sent_count'] as num?)?.toInt() ??
        (json['in_app_count'] as num?)?.toInt() ??
        (json['sent_in_app'] as num?)?.toInt() ??
        0;
    final smsQueued = (json['sms_queued_count'] as num?)?.toInt() ??
        (json['sms_count'] as num?)?.toInt() ??
        (json['queued_sms'] as num?)?.toInt() ??
        0;
    final parsedDate = DateTime.tryParse(
          (json['created_at'] ?? '').toString(),
        )?.toUtc() ??
        DateTime.now().toUtc();
    return BroadcastRecord(
      id: (json['id'] ?? json['broadcast_id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      message: (json['message'] ?? '').toString(),
      audience: audience,
      audienceLabel: json['audience_label']?.toString(),
      smsBody:
          (json['sms_body'] ?? json['sms_text'] ?? json['sms_preview'])
              ?.toString(),
      inAppSentCount: inApp,
      smsQueuedCount: smsQueued,
      createdByName:
          (json['created_by_name'] ?? json['actor_name'])?.toString(),
      createdAtUtc: parsedDate,
      confirmationMessage:
          (json['confirmation_message'] ?? json['summary'])?.toString(),
    );
  }

  final String id;
  final String title;
  final String message;
  final String audience;
  final String? audienceLabel;
  final String? smsBody;
  final int inAppSentCount;
  final int smsQueuedCount;
  final String? createdByName;
  final DateTime createdAtUtc;
  final String? confirmationMessage;

  String get displayAudience =>
      audienceLabel ?? BroadcastAudience.fromWire(audience).label;

  String get defaultBannerText =>
      confirmationMessage ??
      'Sent in-app to $inAppSentCount users and queued $smsQueuedCount SMS for 1-by-1 delivery';
}

@immutable
class SmsQueueItemDto {
  const SmsQueueItemDto({
    required this.id,
    required this.recipientLabel,
    required this.phone,
    required this.message,
    required this.charCount,
    required this.status,
    required this.createdAtUtc,
    this.sentAtUtc,
    this.errorMessage,
  });

  factory SmsQueueItemDto.fromJson(Map<String, dynamic> json) {
    final msg =
        (json['message'] ?? json['body'] ?? json['sms_text'] ?? '').toString();
    final chars = (json['char_count'] as num?)?.toInt() ?? msg.length;
    final created = DateTime.tryParse(
          (json['created_at'] ?? json['queued_at'] ?? '').toString(),
        )?.toUtc() ??
        DateTime.now().toUtc();
    final sentRaw = json['sent_at']?.toString();
    return SmsQueueItemDto(
      id: (json['id'] ?? '').toString(),
      recipientLabel: (json['recipient_label'] ??
              json['label'] ??
              json['department'] ??
              json['subject'] ??
              json['event'] ??
              'Recipient')
          .toString(),
      phone:
          (json['phone'] ?? json['recipient_phone'] ?? json['recipient'] ?? '')
              .toString(),
      message: msg,
      charCount: chars,
      status: (json['status'] ?? 'queued').toString().toLowerCase(),
      createdAtUtc: created,
      sentAtUtc: sentRaw == null ? null : DateTime.tryParse(sentRaw)?.toUtc(),
      errorMessage: (json['error_message'] ?? json['error'])?.toString(),
    );
  }

  final String id;
  final String recipientLabel;
  final String phone;
  final String message;
  final int charCount;
  final String status; // queued | sending | sent | failed
  final DateTime createdAtUtc;
  final DateTime? sentAtUtc;
  final String? errorMessage;

  SmsQueueItemDto copyWith({
    String? status,
    DateTime? sentAtUtc,
    String? errorMessage,
  }) {
    return SmsQueueItemDto(
      id: id,
      recipientLabel: recipientLabel,
      phone: phone,
      message: message,
      charCount: charCount,
      status: status ?? this.status,
      createdAtUtc: createdAtUtc,
      sentAtUtc: sentAtUtc ?? this.sentAtUtc,
      errorMessage: errorMessage ?? this.errorMessage,
    );
  }
}

@immutable
class SmsQueueStatusDto {
  const SmsQueueStatusDto({
    required this.gatewayStatus,
    required this.gatewayConnected,
    required this.sentToday,
    required this.dailyCap,
    required this.rateLimitSeconds,
    required this.pendingCount,
    required this.items,
    this.gatewayLabel,
  });

  factory SmsQueueStatusDto.fromJson(Map<String, dynamic> json) {
    final rawStatus =
        (json['gateway_status'] ?? json['status'] ?? 'not_configured')
            .toString()
            .toLowerCase();
    final connected = (json['gateway_healthy'] as bool?) ??
        (json['gateway_connected'] as bool?) ??
        (json['connected'] as bool?) ??
        (rawStatus == 'connected' ||
            rawStatus == 'ws_connected' ||
            rawStatus == 'healthy' ||
            rawStatus == 'console_dev' ||
            rawStatus == 'configured' ||
            rawStatus == 'ready' ||
            rawStatus == 'ok');
    final rawItems = (json['items'] as List?) ??
        (json['recent_items'] as List?) ??
        (json['queue'] as List?) ??
        const [];
    return SmsQueueStatusDto(
      gatewayStatus: rawStatus,
      gatewayConnected: connected,
      gatewayLabel:
          (json['gateway_label'] ?? json['provider_label'] ?? json['provider'])
              ?.toString(),
      sentToday: (json['daily_sent_count'] as num?)?.toInt() ??
          (json['sent_today'] as num?)?.toInt() ??
          (json['daily_sent'] as num?)?.toInt() ??
          0,
      dailyCap: (json['daily_cap'] as num?)?.toInt() ??
          (json['daily_limit'] as num?)?.toInt() ??
          90,
      rateLimitSeconds:
          (json['rate_limit_seconds'] as num?)?.toDouble() ??
              (json['interval_seconds'] as num?)?.toDouble() ??
              3.0,
      pendingCount: (json['pending_queue_depth'] as num?)?.toInt() ??
          (json['pending_count'] as num?)?.toInt() ??
          (json['queue_depth'] as num?)?.toInt() ??
          (json['queued_count'] as num?)?.toInt() ??
          0,
      items: [
        for (final row in rawItems)
          if (row is Map) SmsQueueItemDto.fromJson(row.cast<String, dynamic>()),
      ],
    );
  }

  final String gatewayStatus; // connected | console | not_configured | unreachable
  final bool gatewayConnected;
  final String? gatewayLabel;
  final int sentToday;
  final int dailyCap;
  final double rateLimitSeconds;
  final int pendingCount;
  final List<SmsQueueItemDto> items;
}

@immutable
class HodVenueEntryDto {
  const HodVenueEntryDto({
    required this.venueId,
    required this.slug,
    required this.name,
    this.departmentCode,
    this.hodName,
    this.hodPhone,
    this.hodEmail,
  });

  factory HodVenueEntryDto.fromJson(Map<String, dynamic> json) {
    return HodVenueEntryDto(
      venueId: (json['venue_id'] ?? json['id'] ?? '').toString(),
      slug: (json['slug'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      departmentCode: json['department_code']?.toString(),
      hodName: json['hod_name']?.toString(),
      hodPhone: json['hod_phone']?.toString(),
      hodEmail: json['hod_email']?.toString(),
    );
  }

  final String venueId;
  final String slug;
  final String name;
  final String? departmentCode;
  final String? hodName;
  final String? hodPhone;
  final String? hodEmail;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'venue_id': venueId,
        'slug': slug,
        'name': name,
        'department_code': _cleanNullable(departmentCode),
        'hod_name': _cleanNullable(hodName),
        'hod_phone': _cleanNullable(hodPhone),
        'hod_email': _cleanNullable(hodEmail),
      };

  static String? _cleanNullable(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }

  HodVenueEntryDto copyWith({
    String? venueId,
    String? slug,
    String? name,
    String? departmentCode,
    String? hodName,
    String? hodPhone,
    String? hodEmail,
  }) {
    return HodVenueEntryDto(
      venueId: venueId ?? this.venueId,
      slug: slug ?? this.slug,
      name: name ?? this.name,
      departmentCode: departmentCode ?? this.departmentCode,
      hodName: hodName ?? this.hodName,
      hodPhone: hodPhone ?? this.hodPhone,
      hodEmail: hodEmail ?? this.hodEmail,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HodVenueEntryDto &&
          venueId == other.venueId &&
          slug == other.slug &&
          name == other.name &&
          departmentCode == other.departmentCode &&
          hodName == other.hodName &&
          hodPhone == other.hodPhone &&
          hodEmail == other.hodEmail;

  @override
  int get hashCode => Object.hash(
        venueId,
        slug,
        name,
        departmentCode,
        hodName,
        hodPhone,
        hodEmail,
      );
}

@immutable
class DepartmentHodContactDto {
  const DepartmentHodContactDto({
    required this.departmentCode,
    required this.label,
    this.hodName,
    this.hodPhone,
    this.hodEmail,
  });

  factory DepartmentHodContactDto.fromJson(Map<String, dynamic> json) {
    final code = (json['department_code'] ?? json['code'] ?? '').toString();
    return DepartmentHodContactDto(
      departmentCode: code,
      label: (json['label'] ?? json['department_label'] ?? code).toString(),
      hodName: json['hod_name']?.toString(),
      hodPhone: json['hod_phone']?.toString(),
      hodEmail: json['hod_email']?.toString(),
    );
  }

  final String departmentCode;
  final String label;
  final String? hodName;
  final String? hodPhone;
  final String? hodEmail;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'department_code': departmentCode,
        'label': label,
        'hod_name': HodVenueEntryDto._cleanNullable(hodName),
        'hod_phone': HodVenueEntryDto._cleanNullable(hodPhone),
        'hod_email': HodVenueEntryDto._cleanNullable(hodEmail),
      };

  DepartmentHodContactDto copyWith({
    String? departmentCode,
    String? label,
    String? hodName,
    String? hodPhone,
    String? hodEmail,
  }) {
    return DepartmentHodContactDto(
      departmentCode: departmentCode ?? this.departmentCode,
      label: label ?? this.label,
      hodName: hodName ?? this.hodName,
      hodPhone: hodPhone ?? this.hodPhone,
      hodEmail: hodEmail ?? this.hodEmail,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DepartmentHodContactDto &&
          departmentCode == other.departmentCode &&
          label == other.label &&
          hodName == other.hodName &&
          hodPhone == other.hodPhone &&
          hodEmail == other.hodEmail;

  @override
  int get hashCode =>
      Object.hash(departmentCode, label, hodName, hodPhone, hodEmail);
}

@immutable
class SmsRoutingSummaryDto {
  const SmsRoutingSummaryDto({
    required this.ruleKey,
    required this.scopeLabel,
    required this.recipientsLabel,
    this.includesHod = false,
    this.includesPrincipal = true,
    this.includesManagement = true,
    this.excludesHodReason,
  });

  factory SmsRoutingSummaryDto.fromJson(Map<String, dynamic> json) {
    return SmsRoutingSummaryDto(
      ruleKey: (json['rule_key'] ?? json['key'] ?? '').toString(),
      scopeLabel: (json['scope_label'] ?? json['scope'] ?? '').toString(),
      recipientsLabel:
          (json['recipients_label'] ?? json['recipients'] ?? '').toString(),
      includesHod: json['includes_hod'] == true,
      includesPrincipal: json['includes_principal'] != false,
      includesManagement: json['includes_management'] != false,
      excludesHodReason: json['excludes_hod_reason']?.toString(),
    );
  }

  final String ruleKey;
  final String scopeLabel;
  final String recipientsLabel;
  final bool includesHod;
  final bool includesPrincipal;
  final bool includesManagement;
  final String? excludesHodReason;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'rule_key': ruleKey,
        'scope_label': scopeLabel,
        'recipients_label': recipientsLabel,
        'includes_hod': includesHod,
        'includes_principal': includesPrincipal,
        'includes_management': includesManagement,
        if (excludesHodReason != null) 'excludes_hod_reason': excludesHodReason,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SmsRoutingSummaryDto &&
          ruleKey == other.ruleKey &&
          scopeLabel == other.scopeLabel &&
          recipientsLabel == other.recipientsLabel &&
          includesHod == other.includesHod &&
          includesPrincipal == other.includesPrincipal &&
          includesManagement == other.includesManagement &&
          excludesHodReason == other.excludesHodReason;

  @override
  int get hashCode => Object.hash(
        ruleKey,
        scopeLabel,
        recipientsLabel,
        includesHod,
        includesPrincipal,
        includesManagement,
        excludesHodReason,
      );
}

@immutable
class HodDirectoryDto {
  const HodDirectoryDto({
    required this.venues,
    this.principalPhone,
    this.adminOfficePhone,
    this.principalPhones = const <String>[],
    this.managementPhones = const <String>[],
    this.departmentHods = const <DepartmentHodContactDto>[],
    this.routingSummary = const <SmsRoutingSummaryDto>[],
  });

  factory HodDirectoryDto.fromJson(Map<String, dynamic> json) {
    final rawVenues =
        (json['venues'] as List?) ?? (json['items'] as List?) ?? const [];
    final singlePrincipal = json['principal_phone']?.toString();
    final singleAdmin = json['admin_office_phone']?.toString();
    final parsedPrincipalPhones = _parseStringList(json['principal_phones']);
    if (parsedPrincipalPhones.isEmpty &&
        singlePrincipal != null &&
        singlePrincipal.trim().isNotEmpty) {
      parsedPrincipalPhones.add(singlePrincipal.trim());
    }
    final parsedManagementPhones = _parseStringList(
      json['management_phones'] ?? json['admin_office_phones'],
    );
    if (parsedManagementPhones.isEmpty &&
        singleAdmin != null &&
        singleAdmin.trim().isNotEmpty) {
      parsedManagementPhones.add(singleAdmin.trim());
    }
    final rawDepts = (json['department_hods'] as List?) ?? const [];
    final rawRouting = (json['routing_summary'] as List?) ??
        (json['sms_routing_summary'] as List?) ??
        (json['routing_matrix'] as List?) ??
        const [];

    return HodDirectoryDto(
      venues: [
        for (final row in rawVenues)
          if (row is Map)
            HodVenueEntryDto.fromJson(row.cast<String, dynamic>()),
      ],
      principalPhone: singlePrincipal ??
          (parsedPrincipalPhones.isNotEmpty
              ? parsedPrincipalPhones.first
              : null),
      adminOfficePhone: singleAdmin ??
          (parsedManagementPhones.isNotEmpty
              ? parsedManagementPhones.first
              : null),
      principalPhones: parsedPrincipalPhones,
      managementPhones: parsedManagementPhones,
      departmentHods: [
        for (final row in rawDepts)
          if (row is Map)
            DepartmentHodContactDto.fromJson(row.cast<String, dynamic>()),
      ],
      routingSummary: [
        for (final row in rawRouting)
          if (row is Map)
            SmsRoutingSummaryDto.fromJson(row.cast<String, dynamic>()),
      ],
    );
  }

  static List<String> _parseStringList(Object? raw) {
    if (raw is! List) return <String>[];
    return raw
        .map((e) => e?.toString().trim() ?? '')
        .where((s) => s.isNotEmpty)
        .toList();
  }

  final List<HodVenueEntryDto> venues;
  final String? principalPhone;
  final String? adminOfficePhone;
  final List<String> principalPhones;
  final List<String> managementPhones;
  final List<DepartmentHodContactDto> departmentHods;
  final List<SmsRoutingSummaryDto> routingSummary;

  List<String> get effectivePrincipalPhones {
    if (principalPhones.isNotEmpty) return principalPhones;
    final single = principalPhone?.trim();
    if (single != null && single.isNotEmpty) return [single];
    return const <String>[];
  }

  List<String> get effectiveManagementPhones {
    if (managementPhones.isNotEmpty) return managementPhones;
    final single = adminOfficePhone?.trim();
    if (single != null && single.isNotEmpty) return [single];
    return const <String>[];
  }

  Map<String, dynamic> toJson() {
    final pPhones = effectivePrincipalPhones;
    final mPhones = effectiveManagementPhones;
    return <String, dynamic>{
      'venues': [for (final v in venues) v.toJson()],
      'principal_phone': pPhones.isNotEmpty
          ? pPhones.first
          : HodVenueEntryDto._cleanNullable(principalPhone),
      'admin_office_phone': mPhones.isNotEmpty
          ? mPhones.first
          : HodVenueEntryDto._cleanNullable(adminOfficePhone),
      'principal_phones': pPhones,
      'management_phones': mPhones,
      'department_hods': [for (final d in departmentHods) d.toJson()],
      if (routingSummary.isNotEmpty)
        'routing_summary': [for (final r in routingSummary) r.toJson()],
    };
  }

  HodDirectoryDto copyWith({
    List<HodVenueEntryDto>? venues,
    String? principalPhone,
    String? adminOfficePhone,
    List<String>? principalPhones,
    List<String>? managementPhones,
    List<DepartmentHodContactDto>? departmentHods,
    List<SmsRoutingSummaryDto>? routingSummary,
  }) {
    return HodDirectoryDto(
      venues: venues ?? this.venues,
      principalPhone: principalPhone ?? this.principalPhone,
      adminOfficePhone: adminOfficePhone ?? this.adminOfficePhone,
      principalPhones: principalPhones ?? this.principalPhones,
      managementPhones: managementPhones ?? this.managementPhones,
      departmentHods: departmentHods ?? this.departmentHods,
      routingSummary: routingSummary ?? this.routingSummary,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HodDirectoryDto &&
          listEquals(venues, other.venues) &&
          principalPhone == other.principalPhone &&
          adminOfficePhone == other.adminOfficePhone &&
          listEquals(principalPhones, other.principalPhones) &&
          listEquals(managementPhones, other.managementPhones) &&
          listEquals(departmentHods, other.departmentHods) &&
          listEquals(routingSummary, other.routingSummary);

  @override
  int get hashCode => Object.hash(
        Object.hashAll(venues),
        principalPhone,
        adminOfficePhone,
        Object.hashAll(principalPhones),
        Object.hashAll(managementPhones),
        Object.hashAll(departmentHods),
        Object.hashAll(routingSummary),
      );
}
