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
    final variants = (json['variants'] as Map?)?.cast<String, dynamic>();
    final thumb = (variants?['thumb'] ?? json['thumb_url'] ?? json['url'] ?? '')
        .toString();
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
      variantStatus: (json['processing_status'] as String?) ?? 'ready',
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
  });

  factory AdminVenueItem.fromJson(Map<String, dynamic> json) {
    final mediaList = (json['media'] as List?) ?? const [];
    final facList = (json['facilities'] as List?) ?? const [];
    final rawHours = (json['hours'] as Map?)?.cast<String, dynamic>() ?? const {};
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

    final layouts = (json['seating_layouts'] as Map?)?.cast<String, dynamic>();
    final layoutLabel = layouts == null || layouts.isEmpty
        ? 'Theatre ${(json['capacity'] as num?)?.toInt() ?? 100}'
        : layouts.entries.map((e) => '${e.key}: ${e.value}').join(' · ');

    return AdminVenueItem(
      id: (json['id'] ?? '').toString(),
      slug: (json['slug'] as String?) ?? '',
      name: (json['name'] as String?) ?? '',
      category: (json['category'] as String?) ?? 'auditorium',
      capacity: (json['capacity'] as num?)?.toInt() ?? 100,
      locationText: (json['location_text'] as String?) ?? '',
      description: (json['description'] as String?) ?? '',
      rulesText: (json['rules_text'] as String?) ?? '',
      bookingMode: BookingMode.fromWire(
        (json['booking_mode'] as String?) ?? 'request',
      ),
      approvalPolicyId: json['approval_policy_id']?.toString(),
      status: VenueStatus.fromWire((json['status'] as String?) ?? 'active'),
      bufferMinutes: (json['buffer_minutes'] as num?)?.toInt() ?? 30,
      minLeadHours: (json['min_lead_hours'] as num?)?.toInt() ?? 24,
      maxAdvanceDays: (json['max_advance_days'] as num?)?.toInt() ?? 30,
      maxDurationHours: (json['max_duration_hours'] as num?)?.toInt() ?? 72,
      cleaningFeePaise: (json['cleaning_fee_paise'] as num?)?.toInt() ?? 200000,
      operatingDays: days,
      facilityIds: [
        for (final f in facList)
          if (f is Map) (f['id'] ?? f['facility_id'] ?? '').toString(),
      ],
      media: [
        for (final m in mediaList)
          if (m is Map) AdminVenueMediaItem.fromJson(m.cast<String, dynamic>()),
      ],
      addonOffers: const [],
      seatingLayoutsSummary: layoutLabel,
      hourlyRatePaise: hourly,
      halfDayRatePaise: halfDay,
      fullDayRatePaise: fullDay,
      publishedVersion: (json['published_version'] as num?)?.toInt() ?? 1,
      hasPendingDraft: (json['has_pending_draft'] as bool?) ?? false,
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
          openTime: (first['start'] as String?) ?? '08:00',
          closeTime: (first['end'] as String?) ?? '20:00',
        );
      }
      return VenueOperatingDayConfig(
        dayKey: key,
        dayLabel: label,
        isOpen: !closed && key != 'sun',
        openTime: '08:00',
        closeTime: '20:00',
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
    );
  }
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
        iconKey: (json['icon_key'] as String?) ?? 'check_circle',
        description: (json['description'] as String?) ?? '',
        sortOrder: (json['sort_order'] as num?)?.toInt() ?? 0,
        assignedVenueIds: [
          for (final id in (json['venue_ids'] as List?) ?? const [])
            id.toString(),
        ],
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
        iconKey: (json['icon_key'] as String?) ?? 'chair',
        imageUrl: json['image_url']?.toString(),
        defaultTags: [
          for (final t in (json['default_tags'] as List?) ?? const [])
            t.toString(),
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
    int? hourlyPaise,
    int? halfDayPaise,
    int? fullDayPaise,
    int? cleaningFeePaise,
  }) {
    return AdminRateCardItem(
      id: id,
      venueId: venueId,
      venueName: venueName,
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
  });

  final String key;
  final String title;
  final String category;
  final String bodyHtml;
  final int publishedVersion;
  final bool hasDraft;
  final String lastChangedBy;
  final String lastChangedRelative;
  final List<({String question, String answer, String group})> faqs;
  final List<({String title, String subtitle, String linkUrl, bool active})>
      banners;

  AdminCmsBlockItem copyWith({
    String? title,
    String? bodyHtml,
    int? publishedVersion,
    bool? hasDraft,
    String? lastChangedBy,
    String? lastChangedRelative,
    List<({String question, String answer, String group})>? faqs,
    List<({String title, String subtitle, String linkUrl, bool active})>?
        banners,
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
    );
  }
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
  });

  final String id;
  final String dayOfWeek;
  final String startTime;
  final String endTime;
  final int capacity;
  final bool isActive;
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
    this.staffRole,
    this.assignedVenueIds = const [],
    this.documents = const [],
    this.bookingsCount = 0,
    this.totpEnabled = true,
  });

  final String id;
  final String name;
  final String email;
  final String phone;
  final UserRoleType roleType;
  final bool isVerified;
  final bool isBlocked;
  final String? blockReason;
  final String? organisationName;
  final StaffRoleName? staffRole;
  final List<String> assignedVenueIds;
  final List<UserDocumentItem> documents;
  final int bookingsCount;
  final bool totpEnabled;

  AdminUserAccount copyWith({
    bool? isVerified,
    bool? isBlocked,
    String? blockReason,
    StaffRoleName? staffRole,
    List<String>? assignedVenueIds,
    List<UserDocumentItem>? documents,
    bool? totpEnabled,
  }) {
    return AdminUserAccount(
      id: id,
      name: name,
      email: email,
      phone: phone,
      roleType: roleType,
      isVerified: isVerified ?? this.isVerified,
      isBlocked: isBlocked ?? this.isBlocked,
      blockReason: blockReason ?? this.blockReason,
      organisationName: organisationName,
      staffRole: staffRole ?? this.staffRole,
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
