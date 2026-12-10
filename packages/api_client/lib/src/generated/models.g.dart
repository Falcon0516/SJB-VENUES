// GENERATED CODE - DO NOT MODIFY BY HAND.
// ignore_for_file: lines_longer_than_80_chars, sort_constructors_first, avoid_dynamic_calls, inference_failure_on_collection_literal

class AddonAssignRequest {
  const AddonAssignRequest({required this.assignments});

  factory AddonAssignRequest.fromJson(Map<String, dynamic> json) => AddonAssignRequest(
        assignments: ((json['assignments'] as List?)?.map((e) => AddonVenueAssignmentItem.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <AddonVenueAssignmentItem>[]),
      );

  final List<AddonVenueAssignmentItem> assignments;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'assignments': assignments.map((e) => e.toJson()).toList(),
      };
}

class AddonCreate {
  const AddonCreate({this.slug, required this.name, this.description, this.icon, this.photoUrl, this.unit, required this.pricePaise, this.minQty, this.maxQty, this.stock, this.defaultTags, this.isActive});

  factory AddonCreate.fromJson(Map<String, dynamic> json) => AddonCreate(
        slug: json['slug']?.toString(),
        name: (json['name']?.toString() ?? ''),
        description: json['description']?.toString(),
        icon: json['icon']?.toString(),
        photoUrl: json['photo_url']?.toString(),
        unit: (json['unit'] as Map?)?.cast<String, dynamic>(),
        pricePaise: (json['price_paise'] as num? ?? 0).toInt(),
        minQty: (json['min_qty'] as num?)?.toInt(),
        maxQty: (json['max_qty'] as num?)?.toInt(),
        stock: (json['stock'] as num?)?.toInt(),
        defaultTags: (json['default_tags'] as List?)?.map((e) => e.toString()).toList(),
        isActive: json['is_active'] as bool?,
      );

  final String? slug;
  final String name;
  final String? description;
  final String? icon;
  final String? photoUrl;
  final Map<String, dynamic>? unit;
  final int pricePaise;
  final int? minQty;
  final int? maxQty;
  final int? stock;
  final List<String>? defaultTags;
  final bool? isActive;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (slug != null) 'slug': slug,
        'name': name,
        if (description != null) 'description': description,
        if (icon != null) 'icon': icon,
        if (photoUrl != null) 'photo_url': photoUrl,
        if (unit != null) 'unit': unit,
        'price_paise': pricePaise,
        if (minQty != null) 'min_qty': minQty,
        if (maxQty != null) 'max_qty': maxQty,
        if (stock != null) 'stock': stock,
        if (defaultTags != null) 'default_tags': defaultTags,
        if (isActive != null) 'is_active': isActive,
      };
}

class AddonDraftResponse {
  const AddonDraftResponse({required this.addonId, required this.publishedVersion, required this.hasPendingDraft, required this.draft, required this.diffSummary, required this.confirmationToken});

  factory AddonDraftResponse.fromJson(Map<String, dynamic> json) => AddonDraftResponse(
        addonId: (json['addon_id']?.toString() ?? ''),
        publishedVersion: (json['published_version'] as num? ?? 0).toInt(),
        hasPendingDraft: (json['has_pending_draft'] as bool? ?? false),
        draft: ((json['draft'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        diffSummary: ((json['diff_summary'] as List?)?.map((e) => FieldDiff.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <FieldDiff>[]),
        confirmationToken: (json['confirmation_token']?.toString() ?? ''),
      );

  final String addonId;
  final int publishedVersion;
  final bool hasPendingDraft;
  final Map<String, dynamic> draft;
  final List<FieldDiff> diffSummary;
  final String confirmationToken;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'addon_id': addonId,
        'published_version': publishedVersion,
        'has_pending_draft': hasPendingDraft,
        'draft': draft,
        'diff_summary': diffSummary.map((e) => e.toJson()).toList(),
        'confirmation_token': confirmationToken,
      };
}

class AddonRead {
  const AddonRead({required this.id, required this.slug, required this.name, this.description, this.icon, this.photoUrl, required this.unit, required this.pricePaise, required this.minQty, required this.maxQty, this.stock, required this.defaultTags, required this.isActive, this.archivedAt, required this.createdAt, required this.updatedAt});

  factory AddonRead.fromJson(Map<String, dynamic> json) => AddonRead(
        id: (json['id']?.toString() ?? ''),
        slug: (json['slug']?.toString() ?? ''),
        name: (json['name']?.toString() ?? ''),
        description: json['description']?.toString(),
        icon: json['icon']?.toString(),
        photoUrl: json['photo_url']?.toString(),
        unit: (json['unit']?.toString() ?? ''),
        pricePaise: (json['price_paise'] as num? ?? 0).toInt(),
        minQty: (json['min_qty'] as num? ?? 0).toInt(),
        maxQty: (json['max_qty'] as num? ?? 0).toInt(),
        stock: (json['stock'] as num?)?.toInt(),
        defaultTags: ((json['default_tags'] as List?)?.map((e) => e.toString()).toList() ?? <String>[]),
        isActive: (json['is_active'] as bool? ?? false),
        archivedAt: json['archived_at']?.toString(),
        createdAt: (json['created_at']?.toString() ?? ''),
        updatedAt: (json['updated_at']?.toString() ?? ''),
      );

  final String id;
  final String slug;
  final String name;
  final String? description;
  final String? icon;
  final String? photoUrl;
  final String unit;
  final int pricePaise;
  final int minQty;
  final int maxQty;
  final int? stock;
  final List<String> defaultTags;
  final bool isActive;
  final String? archivedAt;
  final String createdAt;
  final String updatedAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'slug': slug,
        'name': name,
        if (description != null) 'description': description,
        if (icon != null) 'icon': icon,
        if (photoUrl != null) 'photo_url': photoUrl,
        'unit': unit,
        'price_paise': pricePaise,
        'min_qty': minQty,
        'max_qty': maxQty,
        if (stock != null) 'stock': stock,
        'default_tags': defaultTags,
        'is_active': isActive,
        if (archivedAt != null) 'archived_at': archivedAt,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };
}

class AddonSelectionSchema {
  const AddonSelectionSchema({required this.addonId, required this.qty});

  factory AddonSelectionSchema.fromJson(Map<String, dynamic> json) => AddonSelectionSchema(
        addonId: (json['addon_id']?.toString() ?? ''),
        qty: (json['qty'] as num? ?? 0).toInt(),
      );

  final String addonId;
  final int qty;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'addon_id': addonId,
        'qty': qty,
      };
}

class AddonUpdate {
  const AddonUpdate({this.slug, this.name, this.description, this.icon, this.photoUrl, this.unit, this.pricePaise, this.minQty, this.maxQty, this.stock, this.defaultTags, this.isActive});

  factory AddonUpdate.fromJson(Map<String, dynamic> json) => AddonUpdate(
        slug: json['slug']?.toString(),
        name: json['name']?.toString(),
        description: json['description']?.toString(),
        icon: json['icon']?.toString(),
        photoUrl: json['photo_url']?.toString(),
        unit: (json['unit'] as Map?)?.cast<String, dynamic>(),
        pricePaise: (json['price_paise'] as num?)?.toInt(),
        minQty: (json['min_qty'] as num?)?.toInt(),
        maxQty: (json['max_qty'] as num?)?.toInt(),
        stock: (json['stock'] as num?)?.toInt(),
        defaultTags: (json['default_tags'] as List?)?.map((e) => e.toString()).toList(),
        isActive: json['is_active'] as bool?,
      );

  final String? slug;
  final String? name;
  final String? description;
  final String? icon;
  final String? photoUrl;
  final Map<String, dynamic>? unit;
  final int? pricePaise;
  final int? minQty;
  final int? maxQty;
  final int? stock;
  final List<String>? defaultTags;
  final bool? isActive;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (slug != null) 'slug': slug,
        if (name != null) 'name': name,
        if (description != null) 'description': description,
        if (icon != null) 'icon': icon,
        if (photoUrl != null) 'photo_url': photoUrl,
        if (unit != null) 'unit': unit,
        if (pricePaise != null) 'price_paise': pricePaise,
        if (minQty != null) 'min_qty': minQty,
        if (maxQty != null) 'max_qty': maxQty,
        if (stock != null) 'stock': stock,
        if (defaultTags != null) 'default_tags': defaultTags,
        if (isActive != null) 'is_active': isActive,
      };
}

class AddonVenueAssignmentItem {
  const AddonVenueAssignmentItem({required this.venueId, this.priceOverridePaise, this.maxQtyOverride, this.isIncluded});

  factory AddonVenueAssignmentItem.fromJson(Map<String, dynamic> json) => AddonVenueAssignmentItem(
        venueId: (json['venue_id']?.toString() ?? ''),
        priceOverridePaise: (json['price_override_paise'] as num?)?.toInt(),
        maxQtyOverride: (json['max_qty_override'] as num?)?.toInt(),
        isIncluded: json['is_included'] as bool?,
      );

  final String venueId;
  final int? priceOverridePaise;
  final int? maxQtyOverride;
  final bool? isIncluded;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'venue_id': venueId,
        if (priceOverridePaise != null) 'price_override_paise': priceOverridePaise,
        if (maxQtyOverride != null) 'max_qty_override': maxQtyOverride,
        if (isIncluded != null) 'is_included': isIncluded,
      };
}

class AdminJobsResponse {
  const AdminJobsResponse({required this.metrics, this.cronSchedules, this.deadLetters});

  factory AdminJobsResponse.fromJson(Map<String, dynamic> json) => AdminJobsResponse(
        metrics: ((json['metrics'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        cronSchedules: (json['cron_schedules'] as List?)?.map((e) => CronScheduleInfo.fromJson((e as Map).cast<String, dynamic>())).toList(),
        deadLetters: (json['dead_letters'] as List?)?.map((e) => JobDeadLetterEntry.fromJson((e as Map).cast<String, dynamic>())).toList(),
      );

  final Map<String, dynamic> metrics;
  final List<CronScheduleInfo>? cronSchedules;
  final List<JobDeadLetterEntry>? deadLetters;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'metrics': metrics,
        if (cronSchedules != null) 'cron_schedules': cronSchedules?.map((e) => e.toJson()).toList(),
        if (deadLetters != null) 'dead_letters': deadLetters?.map((e) => e.toJson()).toList(),
      };
}

class AdminVenueRead {
  const AdminVenueRead({required this.id, required this.slug, required this.name, this.category, required this.description, required this.capacity, this.seatingLayouts, required this.locationText, required this.bookingMode, this.approvalPolicyId, required this.status, required this.bufferMinutes, required this.minLeadHours, required this.maxAdvanceDays, this.maxDurationHours, required this.hours, required this.tags, this.rulesText, required this.cleaningFeePaise, required this.sortOrder, this.videoUrl, this.tour360Url, this.floorplanMedia, this.media, this.facilities, this.addons, this.rateCards, this.startingPricePaise, this.ratingAvg, this.reviewCount, this.miniAvailability, this.cancellationOverride, this.depositOverride, required this.createdAt, required this.updatedAt, this.assignedCoordinatorIds, this.publishedVersion, this.hasPendingDraft, this.archivedAt});

  factory AdminVenueRead.fromJson(Map<String, dynamic> json) => AdminVenueRead(
        id: (json['id']?.toString() ?? ''),
        slug: (json['slug']?.toString() ?? ''),
        name: (json['name']?.toString() ?? ''),
        category: json['category']?.toString(),
        description: (json['description']?.toString() ?? ''),
        capacity: (json['capacity'] as num? ?? 0).toInt(),
        seatingLayouts: (json['seating_layouts'] as Map?)?.cast<String, dynamic>(),
        locationText: (json['location_text']?.toString() ?? ''),
        bookingMode: (json['booking_mode']?.toString() ?? ''),
        approvalPolicyId: json['approval_policy_id']?.toString(),
        status: (json['status']?.toString() ?? ''),
        bufferMinutes: (json['buffer_minutes'] as num? ?? 0).toInt(),
        minLeadHours: (json['min_lead_hours'] as num? ?? 0).toInt(),
        maxAdvanceDays: (json['max_advance_days'] as num? ?? 0).toInt(),
        maxDurationHours: (json['max_duration_hours'] as num?)?.toInt(),
        hours: ((json['hours'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        tags: ((json['tags'] as List?)?.map((e) => e.toString()).toList() ?? <String>[]),
        rulesText: json['rules_text']?.toString(),
        cleaningFeePaise: (json['cleaning_fee_paise'] as num? ?? 0).toInt(),
        sortOrder: (json['sort_order'] as num? ?? 0).toInt(),
        videoUrl: json['video_url']?.toString(),
        tour360Url: json['tour_360_url']?.toString(),
        floorplanMedia: json['floorplan_media'] is Map ? VenueMediaRead.fromJson((json['floorplan_media'] as Map).cast<String, dynamic>()) : null,
        media: (json['media'] as List?)?.map((e) => VenueMediaRead.fromJson((e as Map).cast<String, dynamic>())).toList(),
        facilities: (json['facilities'] as List?)?.map((e) => VenueFacilityRead.fromJson((e as Map).cast<String, dynamic>())).toList(),
        addons: (json['addons'] as List?)?.map((e) => VenueAddonRead.fromJson((e as Map).cast<String, dynamic>())).toList(),
        rateCards: (json['rate_cards'] as List?)?.map((e) => RateCardRead.fromJson((e as Map).cast<String, dynamic>())).toList(),
        startingPricePaise: (json['starting_price_paise'] as num?)?.toInt(),
        ratingAvg: (json['rating_avg'] as num?)?.toDouble(),
        reviewCount: (json['review_count'] as num?)?.toInt(),
        miniAvailability: (json['mini_availability'] as List?)?.map((e) => MiniAvailabilityDay.fromJson((e as Map).cast<String, dynamic>())).toList(),
        cancellationOverride: (json['cancellation_override'] as Map?)?.cast<String, dynamic>(),
        depositOverride: (json['deposit_override'] as Map?)?.cast<String, dynamic>(),
        createdAt: (json['created_at']?.toString() ?? ''),
        updatedAt: (json['updated_at']?.toString() ?? ''),
        assignedCoordinatorIds: (json['assigned_coordinator_ids'] as List?)?.map((e) => e.toString()).toList(),
        publishedVersion: (json['published_version'] as num?)?.toInt(),
        hasPendingDraft: json['has_pending_draft'] as bool?,
        archivedAt: json['archived_at']?.toString(),
      );

  final String id;
  final String slug;
  final String name;
  final String? category;
  final String description;
  final int capacity;
  final Map<String, dynamic>? seatingLayouts;
  final String locationText;
  final String bookingMode;
  final String? approvalPolicyId;
  final String status;
  final int bufferMinutes;
  final int minLeadHours;
  final int maxAdvanceDays;
  final int? maxDurationHours;
  final Map<String, dynamic> hours;
  final List<String> tags;
  final String? rulesText;
  final int cleaningFeePaise;
  final int sortOrder;
  final String? videoUrl;
  final String? tour360Url;
  final VenueMediaRead? floorplanMedia;
  final List<VenueMediaRead>? media;
  final List<VenueFacilityRead>? facilities;
  final List<VenueAddonRead>? addons;
  final List<RateCardRead>? rateCards;
  final int? startingPricePaise;
  final double? ratingAvg;
  final int? reviewCount;
  final List<MiniAvailabilityDay>? miniAvailability;
  final Map<String, dynamic>? cancellationOverride;
  final Map<String, dynamic>? depositOverride;
  final String createdAt;
  final String updatedAt;
  final List<String>? assignedCoordinatorIds;
  final int? publishedVersion;
  final bool? hasPendingDraft;
  final String? archivedAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'slug': slug,
        'name': name,
        if (category != null) 'category': category,
        'description': description,
        'capacity': capacity,
        if (seatingLayouts != null) 'seating_layouts': seatingLayouts,
        'location_text': locationText,
        'booking_mode': bookingMode,
        if (approvalPolicyId != null) 'approval_policy_id': approvalPolicyId,
        'status': status,
        'buffer_minutes': bufferMinutes,
        'min_lead_hours': minLeadHours,
        'max_advance_days': maxAdvanceDays,
        if (maxDurationHours != null) 'max_duration_hours': maxDurationHours,
        'hours': hours,
        'tags': tags,
        if (rulesText != null) 'rules_text': rulesText,
        'cleaning_fee_paise': cleaningFeePaise,
        'sort_order': sortOrder,
        if (videoUrl != null) 'video_url': videoUrl,
        if (tour360Url != null) 'tour_360_url': tour360Url,
        if (floorplanMedia != null) 'floorplan_media': floorplanMedia?.toJson(),
        if (media != null) 'media': media?.map((e) => e.toJson()).toList(),
        if (facilities != null) 'facilities': facilities?.map((e) => e.toJson()).toList(),
        if (addons != null) 'addons': addons?.map((e) => e.toJson()).toList(),
        if (rateCards != null) 'rate_cards': rateCards?.map((e) => e.toJson()).toList(),
        if (startingPricePaise != null) 'starting_price_paise': startingPricePaise,
        if (ratingAvg != null) 'rating_avg': ratingAvg,
        if (reviewCount != null) 'review_count': reviewCount,
        if (miniAvailability != null) 'mini_availability': miniAvailability?.map((e) => e.toJson()).toList(),
        if (cancellationOverride != null) 'cancellation_override': cancellationOverride,
        if (depositOverride != null) 'deposit_override': depositOverride,
        'created_at': createdAt,
        'updated_at': updatedAt,
        if (assignedCoordinatorIds != null) 'assigned_coordinator_ids': assignedCoordinatorIds,
        if (publishedVersion != null) 'published_version': publishedVersion,
        if (hasPendingDraft != null) 'has_pending_draft': hasPendingDraft,
        if (archivedAt != null) 'archived_at': archivedAt,
      };
}

class AffectedBookingRead {
  const AffectedBookingRead({required this.bookingId, required this.reference, required this.userId, required this.renterName, this.renterEmail, required this.startsAt, required this.endsAt, required this.status, required this.refundPercent, required this.options});

  factory AffectedBookingRead.fromJson(Map<String, dynamic> json) => AffectedBookingRead(
        bookingId: (json['booking_id']?.toString() ?? ''),
        reference: (json['reference']?.toString() ?? ''),
        userId: (json['user_id']?.toString() ?? ''),
        renterName: (json['renter_name']?.toString() ?? ''),
        renterEmail: json['renter_email']?.toString(),
        startsAt: (json['starts_at']?.toString() ?? ''),
        endsAt: (json['ends_at']?.toString() ?? ''),
        status: (json['status']?.toString() ?? ''),
        refundPercent: (json['refund_percent'] as num? ?? 0).toInt(),
        options: ((json['options'] as List?)?.map((e) => e.toString()).toList() ?? <String>[]),
      );

  final String bookingId;
  final String reference;
  final String userId;
  final String renterName;
  final String? renterEmail;
  final String startsAt;
  final String endsAt;
  final String status;
  final int refundPercent;
  final List<String> options;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'booking_id': bookingId,
        'reference': reference,
        'user_id': userId,
        'renter_name': renterName,
        if (renterEmail != null) 'renter_email': renterEmail,
        'starts_at': startsAt,
        'ends_at': endsAt,
        'status': status,
        'refund_percent': refundPercent,
        'options': options,
      };
}

class ApprovalPolicyCreate {
  const ApprovalPolicyCreate({required this.name, this.description, required this.mode, required this.steps, this.rejectByAny, this.slaHours, this.autoExpireHours, this.paymentDeadlineHours, this.isDefault, this.isActive});

  factory ApprovalPolicyCreate.fromJson(Map<String, dynamic> json) => ApprovalPolicyCreate(
        name: (json['name']?.toString() ?? ''),
        description: json['description']?.toString(),
        mode: ((json['mode'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        steps: ((json['steps'] as List?)?.map((e) => ApprovalPolicyStepSchema.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <ApprovalPolicyStepSchema>[]),
        rejectByAny: json['reject_by_any'] as bool?,
        slaHours: (json['sla_hours'] as num?)?.toInt(),
        autoExpireHours: (json['auto_expire_hours'] as num?)?.toInt(),
        paymentDeadlineHours: (json['payment_deadline_hours'] as num?)?.toInt(),
        isDefault: json['is_default'] as bool?,
        isActive: json['is_active'] as bool?,
      );

  final String name;
  final String? description;
  final Map<String, dynamic> mode;
  final List<ApprovalPolicyStepSchema> steps;
  final bool? rejectByAny;
  final int? slaHours;
  final int? autoExpireHours;
  final int? paymentDeadlineHours;
  final bool? isDefault;
  final bool? isActive;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'name': name,
        if (description != null) 'description': description,
        'mode': mode,
        'steps': steps.map((e) => e.toJson()).toList(),
        if (rejectByAny != null) 'reject_by_any': rejectByAny,
        if (slaHours != null) 'sla_hours': slaHours,
        if (autoExpireHours != null) 'auto_expire_hours': autoExpireHours,
        if (paymentDeadlineHours != null) 'payment_deadline_hours': paymentDeadlineHours,
        if (isDefault != null) 'is_default': isDefault,
        if (isActive != null) 'is_active': isActive,
      };
}

class ApprovalPolicyRead {
  const ApprovalPolicyRead({required this.id, required this.name, this.description, required this.mode, required this.steps, required this.rejectByAny, required this.slaHours, required this.autoExpireHours, required this.paymentDeadlineHours, required this.isDefault, required this.isActive, required this.createdAt, required this.updatedAt});

  factory ApprovalPolicyRead.fromJson(Map<String, dynamic> json) => ApprovalPolicyRead(
        id: (json['id']?.toString() ?? ''),
        name: (json['name']?.toString() ?? ''),
        description: json['description']?.toString(),
        mode: (json['mode']?.toString() ?? ''),
        steps: ((json['steps'] as List?)?.map((e) => (e as Map).cast<String, dynamic>()).toList() ?? <Map<String, dynamic>>[]),
        rejectByAny: (json['reject_by_any'] as bool? ?? false),
        slaHours: (json['sla_hours'] as num? ?? 0).toInt(),
        autoExpireHours: (json['auto_expire_hours'] as num? ?? 0).toInt(),
        paymentDeadlineHours: (json['payment_deadline_hours'] as num? ?? 0).toInt(),
        isDefault: (json['is_default'] as bool? ?? false),
        isActive: (json['is_active'] as bool? ?? false),
        createdAt: (json['created_at']?.toString() ?? ''),
        updatedAt: (json['updated_at']?.toString() ?? ''),
      );

  final String id;
  final String name;
  final String? description;
  final String mode;
  final List<Map<String, dynamic>> steps;
  final bool rejectByAny;
  final int slaHours;
  final int autoExpireHours;
  final int paymentDeadlineHours;
  final bool isDefault;
  final bool isActive;
  final String createdAt;
  final String updatedAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        if (description != null) 'description': description,
        'mode': mode,
        'steps': steps,
        'reject_by_any': rejectByAny,
        'sla_hours': slaHours,
        'auto_expire_hours': autoExpireHours,
        'payment_deadline_hours': paymentDeadlineHours,
        'is_default': isDefault,
        'is_active': isActive,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };
}

class ApprovalPolicyStepSchema {
  const ApprovalPolicyStepSchema({required this.order, required this.role});

  factory ApprovalPolicyStepSchema.fromJson(Map<String, dynamic> json) => ApprovalPolicyStepSchema(
        order: (json['order'] as num? ?? 0).toInt(),
        role: (json['role']?.toString() ?? ''),
      );

  final int order;
  final String role;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'order': order,
        'role': role,
      };
}

class ApprovalPolicyUpdate {
  const ApprovalPolicyUpdate({this.name, this.description, this.mode, this.steps, this.rejectByAny, this.slaHours, this.autoExpireHours, this.paymentDeadlineHours, this.isDefault, this.isActive});

  factory ApprovalPolicyUpdate.fromJson(Map<String, dynamic> json) => ApprovalPolicyUpdate(
        name: json['name']?.toString(),
        description: json['description']?.toString(),
        mode: (json['mode'] as Map?)?.cast<String, dynamic>(),
        steps: (json['steps'] as List?)?.map((e) => ApprovalPolicyStepSchema.fromJson((e as Map).cast<String, dynamic>())).toList(),
        rejectByAny: json['reject_by_any'] as bool?,
        slaHours: (json['sla_hours'] as num?)?.toInt(),
        autoExpireHours: (json['auto_expire_hours'] as num?)?.toInt(),
        paymentDeadlineHours: (json['payment_deadline_hours'] as num?)?.toInt(),
        isDefault: json['is_default'] as bool?,
        isActive: json['is_active'] as bool?,
      );

  final String? name;
  final String? description;
  final Map<String, dynamic>? mode;
  final List<ApprovalPolicyStepSchema>? steps;
  final bool? rejectByAny;
  final int? slaHours;
  final int? autoExpireHours;
  final int? paymentDeadlineHours;
  final bool? isDefault;
  final bool? isActive;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (name != null) 'name': name,
        if (description != null) 'description': description,
        if (mode != null) 'mode': mode,
        if (steps != null) 'steps': steps?.map((e) => e.toJson()).toList(),
        if (rejectByAny != null) 'reject_by_any': rejectByAny,
        if (slaHours != null) 'sla_hours': slaHours,
        if (autoExpireHours != null) 'auto_expire_hours': autoExpireHours,
        if (paymentDeadlineHours != null) 'payment_deadline_hours': paymentDeadlineHours,
        if (isDefault != null) 'is_default': isDefault,
        if (isActive != null) 'is_active': isActive,
      };
}

class ApprovalProgressRead {
  const ApprovalProgressRead({this.policyId, required this.policyName, required this.mode, required this.totalSteps, required this.completedSteps, required this.steps, required this.allowedRolesNow, this.assignedToRole, this.blockAdminOnly, required this.isSatisfied, required this.isRejected, this.nextActor, required this.summaryText});

  factory ApprovalProgressRead.fromJson(Map<String, dynamic> json) => ApprovalProgressRead(
        policyId: json['policy_id']?.toString(),
        policyName: (json['policy_name']?.toString() ?? ''),
        mode: (json['mode']?.toString() ?? ''),
        totalSteps: (json['total_steps'] as num? ?? 0).toInt(),
        completedSteps: (json['completed_steps'] as num? ?? 0).toInt(),
        steps: ((json['steps'] as List?)?.map((e) => ApprovalStepProgressRead.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <ApprovalStepProgressRead>[]),
        allowedRolesNow: ((json['allowed_roles_now'] as List?)?.map((e) => e.toString()).toList() ?? <String>[]),
        assignedToRole: json['assigned_to_role']?.toString(),
        blockAdminOnly: json['block_admin_only'] as bool?,
        isSatisfied: (json['is_satisfied'] as bool? ?? false),
        isRejected: (json['is_rejected'] as bool? ?? false),
        nextActor: json['next_actor']?.toString(),
        summaryText: (json['summary_text']?.toString() ?? ''),
      );

  final String? policyId;
  final String policyName;
  final String mode;
  final int totalSteps;
  final int completedSteps;
  final List<ApprovalStepProgressRead> steps;
  final List<String> allowedRolesNow;
  final String? assignedToRole;
  final bool? blockAdminOnly;
  final bool isSatisfied;
  final bool isRejected;
  final String? nextActor;
  final String summaryText;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (policyId != null) 'policy_id': policyId,
        'policy_name': policyName,
        'mode': mode,
        'total_steps': totalSteps,
        'completed_steps': completedSteps,
        'steps': steps.map((e) => e.toJson()).toList(),
        'allowed_roles_now': allowedRolesNow,
        if (assignedToRole != null) 'assigned_to_role': assignedToRole,
        if (blockAdminOnly != null) 'block_admin_only': blockAdminOnly,
        'is_satisfied': isSatisfied,
        'is_rejected': isRejected,
        if (nextActor != null) 'next_actor': nextActor,
        'summary_text': summaryText,
      };
}

class ApprovalStepProgressRead {
  const ApprovalStepProgressRead({this.id, required this.stepOrder, required this.requiredRole, required this.status, this.decidedBy, this.decidedByName, this.role, this.decision, this.reason, this.conditions, this.decidedAt});

  factory ApprovalStepProgressRead.fromJson(Map<String, dynamic> json) => ApprovalStepProgressRead(
        id: json['id']?.toString(),
        stepOrder: (json['step_order'] as num? ?? 0).toInt(),
        requiredRole: (json['required_role']?.toString() ?? ''),
        status: (json['status']?.toString() ?? ''),
        decidedBy: json['decided_by']?.toString(),
        decidedByName: json['decided_by_name']?.toString(),
        role: json['role']?.toString(),
        decision: json['decision']?.toString(),
        reason: json['reason']?.toString(),
        conditions: (json['conditions'] as List?)?.map((e) => e.toString()).toList(),
        decidedAt: json['decided_at']?.toString(),
      );

  final String? id;
  final int stepOrder;
  final String requiredRole;
  final String status;
  final String? decidedBy;
  final String? decidedByName;
  final String? role;
  final String? decision;
  final String? reason;
  final List<String>? conditions;
  final String? decidedAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (id != null) 'id': id,
        'step_order': stepOrder,
        'required_role': requiredRole,
        'status': status,
        if (decidedBy != null) 'decided_by': decidedBy,
        if (decidedByName != null) 'decided_by_name': decidedByName,
        if (role != null) 'role': role,
        if (decision != null) 'decision': decision,
        if (reason != null) 'reason': reason,
        if (conditions != null) 'conditions': conditions,
        if (decidedAt != null) 'decided_at': decidedAt,
      };
}

class ArchiveOrDeleteResult {
  const ArchiveOrDeleteResult({required this.status, required this.entity, required this.entityId, required this.referenceCount, this.archivedAt});

  factory ArchiveOrDeleteResult.fromJson(Map<String, dynamic> json) => ArchiveOrDeleteResult(
        status: (json['status']?.toString() ?? ''),
        entity: (json['entity']?.toString() ?? ''),
        entityId: (json['entity_id']?.toString() ?? ''),
        referenceCount: (json['reference_count'] as num? ?? 0).toInt(),
        archivedAt: json['archived_at']?.toString(),
      );

  final String status;
  final String entity;
  final String entityId;
  final int referenceCount;
  final String? archivedAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'status': status,
        'entity': entity,
        'entity_id': entityId,
        'reference_count': referenceCount,
        if (archivedAt != null) 'archived_at': archivedAt,
      };
}

class AuditFieldDiff {
  const AuditFieldDiff({required this.field, this.changeType, this.before, this.after});

  factory AuditFieldDiff.fromJson(Map<String, dynamic> json) => AuditFieldDiff(
        field: (json['field']?.toString() ?? ''),
        changeType: json['change_type']?.toString(),
        before: json['before'],
        after: json['after'],
      );

  final String field;
  final String? changeType;
  final dynamic before;
  final dynamic after;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'field': field,
        if (changeType != null) 'change_type': changeType,
        'before': before,
        'after': after,
      };
}

class AuditLogRead {
  const AuditLogRead({required this.id, this.actorId, this.actorRole, required this.action, required this.entity, this.entityId, this.before, this.after, this.diff, this.summary, this.ip, this.requestId, required this.createdAt});

  factory AuditLogRead.fromJson(Map<String, dynamic> json) => AuditLogRead(
        id: (json['id']?.toString() ?? ''),
        actorId: json['actor_id']?.toString(),
        actorRole: json['actor_role']?.toString(),
        action: (json['action']?.toString() ?? ''),
        entity: (json['entity']?.toString() ?? ''),
        entityId: json['entity_id']?.toString(),
        before: (json['before'] as Map?)?.cast<String, dynamic>(),
        after: (json['after'] as Map?)?.cast<String, dynamic>(),
        diff: (json['diff'] as List?)?.map((e) => AuditFieldDiff.fromJson((e as Map).cast<String, dynamic>())).toList(),
        summary: json['summary']?.toString(),
        ip: json['ip']?.toString(),
        requestId: json['request_id']?.toString(),
        createdAt: (json['created_at']?.toString() ?? ''),
      );

  final String id;
  final String? actorId;
  final String? actorRole;
  final String action;
  final String entity;
  final String? entityId;
  final Map<String, dynamic>? before;
  final Map<String, dynamic>? after;
  final List<AuditFieldDiff>? diff;
  final String? summary;
  final String? ip;
  final String? requestId;
  final String createdAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        if (actorId != null) 'actor_id': actorId,
        if (actorRole != null) 'actor_role': actorRole,
        'action': action,
        'entity': entity,
        if (entityId != null) 'entity_id': entityId,
        if (before != null) 'before': before,
        if (after != null) 'after': after,
        if (diff != null) 'diff': diff?.map((e) => e.toJson()).toList(),
        if (summary != null) 'summary': summary,
        if (ip != null) 'ip': ip,
        if (requestId != null) 'request_id': requestId,
        'created_at': createdAt,
      };
}

class AuthUserSummary {
  const AuthUserSummary({required this.id, required this.name, this.email, this.phone, required this.roleType, this.renterType, required this.isVerified, required this.locale});

  factory AuthUserSummary.fromJson(Map<String, dynamic> json) => AuthUserSummary(
        id: (json['id']?.toString() ?? ''),
        name: (json['name']?.toString() ?? ''),
        email: json['email']?.toString(),
        phone: json['phone']?.toString(),
        roleType: (json['role_type']?.toString() ?? ''),
        renterType: json['renter_type']?.toString(),
        isVerified: (json['is_verified'] as bool? ?? false),
        locale: (json['locale']?.toString() ?? ''),
      );

  final String id;
  final String name;
  final String? email;
  final String? phone;
  final String roleType;
  final String? renterType;
  final bool isVerified;
  final String locale;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        if (email != null) 'email': email,
        if (phone != null) 'phone': phone,
        'role_type': roleType,
        if (renterType != null) 'renter_type': renterType,
        'is_verified': isVerified,
        'locale': locale,
      };
}

class AutomaticCheckRead {
  const AutomaticCheckRead({required this.key, required this.status, required this.title, required this.explanation, this.detail});

  factory AutomaticCheckRead.fromJson(Map<String, dynamic> json) => AutomaticCheckRead(
        key: (json['key']?.toString() ?? ''),
        status: (json['status']?.toString() ?? ''),
        title: (json['title']?.toString() ?? ''),
        explanation: (json['explanation']?.toString() ?? ''),
        detail: (json['detail'] as Map?)?.cast<String, dynamic>(),
      );

  final String key;
  final String status;
  final String title;
  final String explanation;
  final Map<String, dynamic>? detail;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'key': key,
        'status': status,
        'title': title,
        'explanation': explanation,
        if (detail != null) 'detail': detail,
      };
}

class AvailabilityHint {
  const AvailabilityHint({required this.date, required this.status, required this.freeHours});

  factory AvailabilityHint.fromJson(Map<String, dynamic> json) => AvailabilityHint(
        date: (json['date']?.toString() ?? ''),
        status: (json['status']?.toString() ?? ''),
        freeHours: (json['free_hours'] as num? ?? 0).toDouble(),
      );

  final String date;
  final String status;
  final double freeHours;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'date': date,
        'status': status,
        'free_hours': freeHours,
      };
}

class AvailabilitySearchResponse {
  const AvailabilitySearchResponse({required this.startsAt, required this.endsAt, required this.availableVenueIds, this.unavailable});

  factory AvailabilitySearchResponse.fromJson(Map<String, dynamic> json) => AvailabilitySearchResponse(
        startsAt: (json['starts_at']?.toString() ?? ''),
        endsAt: (json['ends_at']?.toString() ?? ''),
        availableVenueIds: ((json['available_venue_ids'] as List?)?.map((e) => e.toString()).toList() ?? <String>[]),
        unavailable: (json['unavailable'] as List?)?.map((e) => UnavailableVenueReason.fromJson((e as Map).cast<String, dynamic>())).toList(),
      );

  final String startsAt;
  final String endsAt;
  final List<String> availableVenueIds;
  final List<UnavailableVenueReason>? unavailable;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'starts_at': startsAt,
        'ends_at': endsAt,
        'available_venue_ids': availableVenueIds,
        if (unavailable != null) 'unavailable': unavailable?.map((e) => e.toJson()).toList(),
      };
}

class BillToOverride {
  const BillToOverride({this.name, this.organisation, this.address, this.gstin, this.stateCode, this.stateName});

  factory BillToOverride.fromJson(Map<String, dynamic> json) => BillToOverride(
        name: json['name']?.toString(),
        organisation: json['organisation']?.toString(),
        address: json['address']?.toString(),
        gstin: json['gstin']?.toString(),
        stateCode: json['state_code']?.toString(),
        stateName: json['state_name']?.toString(),
      );

  final String? name;
  final String? organisation;
  final String? address;
  final String? gstin;
  final String? stateCode;
  final String? stateName;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (name != null) 'name': name,
        if (organisation != null) 'organisation': organisation,
        if (address != null) 'address': address,
        if (gstin != null) 'gstin': gstin,
        if (stateCode != null) 'state_code': stateCode,
        if (stateName != null) 'state_name': stateName,
      };
}

class BlackoutCreateRequest {
  const BlackoutCreateRequest({required this.date, required this.title, this.notes, this.venueIds});

  factory BlackoutCreateRequest.fromJson(Map<String, dynamic> json) => BlackoutCreateRequest(
        date: (json['date']?.toString() ?? ''),
        title: (json['title']?.toString() ?? ''),
        notes: json['notes']?.toString(),
        venueIds: (json['venue_ids'] as List?)?.map((e) => e.toString()).toList(),
      );

  final String date;
  final String title;
  final String? notes;
  final List<String>? venueIds;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'date': date,
        'title': title,
        if (notes != null) 'notes': notes,
        if (venueIds != null) 'venue_ids': venueIds,
      };
}

class BlackoutRead {
  const BlackoutRead({required this.id, required this.venueId, required this.startsAt, required this.endsAt, required this.reason, this.title, this.notes, required this.isActive, required this.createdAt, this.meta});

  factory BlackoutRead.fromJson(Map<String, dynamic> json) => BlackoutRead(
        id: (json['id']?.toString() ?? ''),
        venueId: (json['venue_id']?.toString() ?? ''),
        startsAt: (json['starts_at']?.toString() ?? ''),
        endsAt: (json['ends_at']?.toString() ?? ''),
        reason: (json['reason']?.toString() ?? ''),
        title: json['title']?.toString(),
        notes: json['notes']?.toString(),
        isActive: (json['is_active'] as bool? ?? false),
        createdAt: (json['created_at']?.toString() ?? ''),
        meta: (json['meta'] as Map?)?.cast<String, dynamic>(),
      );

  final String id;
  final String venueId;
  final String startsAt;
  final String endsAt;
  final String reason;
  final String? title;
  final String? notes;
  final bool isActive;
  final String createdAt;
  final Map<String, dynamic>? meta;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'venue_id': venueId,
        'starts_at': startsAt,
        'ends_at': endsAt,
        'reason': reason,
        if (title != null) 'title': title,
        if (notes != null) 'notes': notes,
        'is_active': isActive,
        'created_at': createdAt,
        if (meta != null) 'meta': meta,
      };
}

class BlockConflictRead {
  const BlockConflictRead({required this.bookingId, required this.reference, required this.startsAt, required this.endsAt, required this.status, required this.userId, this.renterName, required this.options});

  factory BlockConflictRead.fromJson(Map<String, dynamic> json) => BlockConflictRead(
        bookingId: (json['booking_id']?.toString() ?? ''),
        reference: (json['reference']?.toString() ?? ''),
        startsAt: (json['starts_at']?.toString() ?? ''),
        endsAt: (json['ends_at']?.toString() ?? ''),
        status: (json['status']?.toString() ?? ''),
        userId: (json['user_id']?.toString() ?? ''),
        renterName: json['renter_name']?.toString(),
        options: ((json['options'] as List?)?.map((e) => e.toString()).toList() ?? <String>[]),
      );

  final String bookingId;
  final String reference;
  final String startsAt;
  final String endsAt;
  final String status;
  final String userId;
  final String? renterName;
  final List<String> options;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'booking_id': bookingId,
        'reference': reference,
        'starts_at': startsAt,
        'ends_at': endsAt,
        'status': status,
        'user_id': userId,
        if (renterName != null) 'renter_name': renterName,
        'options': options,
      };
}

class BlockCreateRequest {
  const BlockCreateRequest({required this.venueId, required this.startsAt, required this.endsAt, required this.reason, this.title, this.notes, this.recurringWeeklyCount, this.allowConflicts});

  factory BlockCreateRequest.fromJson(Map<String, dynamic> json) => BlockCreateRequest(
        venueId: (json['venue_id']?.toString() ?? ''),
        startsAt: (json['starts_at']?.toString() ?? ''),
        endsAt: (json['ends_at']?.toString() ?? ''),
        reason: ((json['reason'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        title: json['title']?.toString(),
        notes: json['notes']?.toString(),
        recurringWeeklyCount: (json['recurring_weekly_count'] as num?)?.toInt(),
        allowConflicts: json['allow_conflicts'] as bool?,
      );

  final String venueId;
  final String startsAt;
  final String endsAt;
  final Map<String, dynamic> reason;
  final String? title;
  final String? notes;
  final int? recurringWeeklyCount;
  final bool? allowConflicts;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'venue_id': venueId,
        'starts_at': startsAt,
        'ends_at': endsAt,
        'reason': reason,
        if (title != null) 'title': title,
        if (notes != null) 'notes': notes,
        if (recurringWeeklyCount != null) 'recurring_weekly_count': recurringWeeklyCount,
        if (allowConflicts != null) 'allow_conflicts': allowConflicts,
      };
}

class BlockCreateResponse {
  const BlockCreateResponse({required this.blocks, this.conflicts});

  factory BlockCreateResponse.fromJson(Map<String, dynamic> json) => BlockCreateResponse(
        blocks: ((json['blocks'] as List?)?.map((e) => BlockRead.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <BlockRead>[]),
        conflicts: (json['conflicts'] as List?)?.map((e) => BlockConflictRead.fromJson((e as Map).cast<String, dynamic>())).toList(),
      );

  final List<BlockRead> blocks;
  final List<BlockConflictRead>? conflicts;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'blocks': blocks.map((e) => e.toJson()).toList(),
        if (conflicts != null) 'conflicts': conflicts?.map((e) => e.toJson()).toList(),
      };
}

class BlockRead {
  const BlockRead({required this.id, required this.venueId, required this.startsAt, required this.endsAt, required this.reason, this.title, this.notes, this.createdBy, required this.isActive, required this.createdAt});

  factory BlockRead.fromJson(Map<String, dynamic> json) => BlockRead(
        id: (json['id']?.toString() ?? ''),
        venueId: (json['venue_id']?.toString() ?? ''),
        startsAt: (json['starts_at']?.toString() ?? ''),
        endsAt: (json['ends_at']?.toString() ?? ''),
        reason: (json['reason']?.toString() ?? ''),
        title: json['title']?.toString(),
        notes: json['notes']?.toString(),
        createdBy: json['created_by']?.toString(),
        isActive: (json['is_active'] as bool? ?? false),
        createdAt: (json['created_at']?.toString() ?? ''),
      );

  final String id;
  final String venueId;
  final String startsAt;
  final String endsAt;
  final String reason;
  final String? title;
  final String? notes;
  final String? createdBy;
  final bool isActive;
  final String createdAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'venue_id': venueId,
        'starts_at': startsAt,
        'ends_at': endsAt,
        'reason': reason,
        if (title != null) 'title': title,
        if (notes != null) 'notes': notes,
        if (createdBy != null) 'created_by': createdBy,
        'is_active': isActive,
        'created_at': createdAt,
      };
}

class BookedRangeRead {
  const BookedRangeRead({required this.startsAt, required this.endsAt, required this.blockedStartsAt, required this.blockedEndsAt, this.kind, this.label});

  factory BookedRangeRead.fromJson(Map<String, dynamic> json) => BookedRangeRead(
        startsAt: (json['starts_at']?.toString() ?? ''),
        endsAt: (json['ends_at']?.toString() ?? ''),
        blockedStartsAt: (json['blocked_starts_at']?.toString() ?? ''),
        blockedEndsAt: (json['blocked_ends_at']?.toString() ?? ''),
        kind: json['kind']?.toString(),
        label: json['label']?.toString(),
      );

  final String startsAt;
  final String endsAt;
  final String blockedStartsAt;
  final String blockedEndsAt;
  final String? kind;
  final String? label;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'starts_at': startsAt,
        'ends_at': endsAt,
        'blocked_starts_at': blockedStartsAt,
        'blocked_ends_at': blockedEndsAt,
        if (kind != null) 'kind': kind,
        if (label != null) 'label': label,
      };
}

class BookingAddonRead {
  const BookingAddonRead({required this.addonId, required this.name, required this.unit, required this.qty, required this.unitPricePaise, required this.totalPaise});

  factory BookingAddonRead.fromJson(Map<String, dynamic> json) => BookingAddonRead(
        addonId: (json['addon_id']?.toString() ?? ''),
        name: (json['name']?.toString() ?? ''),
        unit: (json['unit']?.toString() ?? ''),
        qty: (json['qty'] as num? ?? 0).toInt(),
        unitPricePaise: (json['unit_price_paise'] as num? ?? 0).toInt(),
        totalPaise: (json['total_paise'] as num? ?? 0).toInt(),
      );

  final String addonId;
  final String name;
  final String unit;
  final int qty;
  final int unitPricePaise;
  final int totalPaise;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'addon_id': addonId,
        'name': name,
        'unit': unit,
        'qty': qty,
        'unit_price_paise': unitPricePaise,
        'total_paise': totalPaise,
      };
}

class BookingCallLogRequest {
  const BookingCallLogRequest({required this.outcome, this.notes, this.durationMinutes, this.contactPhone});

  factory BookingCallLogRequest.fromJson(Map<String, dynamic> json) => BookingCallLogRequest(
        outcome: (json['outcome']?.toString() ?? ''),
        notes: json['notes']?.toString(),
        durationMinutes: (json['duration_minutes'] as num?)?.toInt(),
        contactPhone: json['contact_phone']?.toString(),
      );

  final String outcome;
  final String? notes;
  final int? durationMinutes;
  final String? contactPhone;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'outcome': outcome,
        if (notes != null) 'notes': notes,
        if (durationMinutes != null) 'duration_minutes': durationMinutes,
        if (contactPhone != null) 'contact_phone': contactPhone,
      };
}

class BookingCancelRequest {
  const BookingCancelRequest({this.reason, this.expectedVersion});

  factory BookingCancelRequest.fromJson(Map<String, dynamic> json) => BookingCancelRequest(
        reason: json['reason']?.toString(),
        expectedVersion: (json['expected_version'] as num?)?.toInt(),
      );

  final String? reason;
  final int? expectedVersion;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (reason != null) 'reason': reason,
        if (expectedVersion != null) 'expected_version': expectedVersion,
      };
}

class BookingCancelResponse {
  const BookingCancelResponse({required this.bookingId, required this.reference, required this.status, required this.version, required this.refundPaise, required this.depositRefundPaise, this.refundId});

  factory BookingCancelResponse.fromJson(Map<String, dynamic> json) => BookingCancelResponse(
        bookingId: (json['booking_id']?.toString() ?? ''),
        reference: (json['reference']?.toString() ?? ''),
        status: (json['status']?.toString() ?? ''),
        version: (json['version'] as num? ?? 0).toInt(),
        refundPaise: (json['refund_paise'] as num? ?? 0).toInt(),
        depositRefundPaise: (json['deposit_refund_paise'] as num? ?? 0).toInt(),
        refundId: json['refund_id']?.toString(),
      );

  final String bookingId;
  final String reference;
  final String status;
  final int version;
  final int refundPaise;
  final int depositRefundPaise;
  final String? refundId;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'booking_id': bookingId,
        'reference': reference,
        'status': status,
        'version': version,
        'refund_paise': refundPaise,
        'deposit_refund_paise': depositRefundPaise,
        if (refundId != null) 'refund_id': refundId,
      };
}

class BookingCreateRequest {
  const BookingCreateRequest({required this.venueId, required this.startsAt, required this.endsAt, this.attendees, this.eventDetails, this.addons, this.documentIds, this.quoteHash, this.saveAsDraft});

  factory BookingCreateRequest.fromJson(Map<String, dynamic> json) => BookingCreateRequest(
        venueId: (json['venue_id']?.toString() ?? ''),
        startsAt: (json['starts_at']?.toString() ?? ''),
        endsAt: (json['ends_at']?.toString() ?? ''),
        attendees: (json['attendees'] as num?)?.toInt(),
        eventDetails: (json['event_details'] as Map?)?.cast<String, dynamic>(),
        addons: (json['addons'] as List?)?.map((e) => AddonSelectionSchema.fromJson((e as Map).cast<String, dynamic>())).toList(),
        documentIds: (json['document_ids'] as List?)?.map((e) => e.toString()).toList(),
        quoteHash: json['quote_hash']?.toString(),
        saveAsDraft: json['save_as_draft'] as bool?,
      );

  final String venueId;
  final String startsAt;
  final String endsAt;
  final int? attendees;
  final Map<String, dynamic>? eventDetails;
  final List<AddonSelectionSchema>? addons;
  final List<String>? documentIds;
  final String? quoteHash;
  final bool? saveAsDraft;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'venue_id': venueId,
        'starts_at': startsAt,
        'ends_at': endsAt,
        if (attendees != null) 'attendees': attendees,
        if (eventDetails != null) 'event_details': eventDetails,
        if (addons != null) 'addons': addons?.map((e) => e.toJson()).toList(),
        if (documentIds != null) 'document_ids': documentIds,
        if (quoteHash != null) 'quote_hash': quoteHash,
        if (saveAsDraft != null) 'save_as_draft': saveAsDraft,
      };
}

class BookingDecisionRequest {
  const BookingDecisionRequest({required this.action, this.reason, this.conditions, this.paymentDeadlineHours, this.note, required this.expectedVersion});

  factory BookingDecisionRequest.fromJson(Map<String, dynamic> json) => BookingDecisionRequest(
        action: ((json['action'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        reason: json['reason']?.toString(),
        conditions: (json['conditions'] as List?)?.map((e) => e.toString()).toList(),
        paymentDeadlineHours: (json['payment_deadline_hours'] as num?)?.toInt(),
        note: json['note']?.toString(),
        expectedVersion: (json['expected_version'] as num? ?? 0).toInt(),
      );

  final Map<String, dynamic> action;
  final String? reason;
  final List<String>? conditions;
  final int? paymentDeadlineHours;
  final String? note;
  final int expectedVersion;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'action': action,
        if (reason != null) 'reason': reason,
        if (conditions != null) 'conditions': conditions,
        if (paymentDeadlineHours != null) 'payment_deadline_hours': paymentDeadlineHours,
        if (note != null) 'note': note,
        'expected_version': expectedVersion,
      };
}

class BookingDecisionResponse {
  const BookingDecisionResponse({required this.bookingId, required this.reference, required this.status, required this.version, this.nextActor, this.assignedToRole, this.paymentDeadline, this.conditions, required this.approvalProgress, this.undoToken, this.undoExpiresAt});

  factory BookingDecisionResponse.fromJson(Map<String, dynamic> json) => BookingDecisionResponse(
        bookingId: (json['booking_id']?.toString() ?? ''),
        reference: (json['reference']?.toString() ?? ''),
        status: (json['status']?.toString() ?? ''),
        version: (json['version'] as num? ?? 0).toInt(),
        nextActor: json['next_actor']?.toString(),
        assignedToRole: json['assigned_to_role']?.toString(),
        paymentDeadline: json['payment_deadline']?.toString(),
        conditions: (json['conditions'] as List?)?.map((e) => e.toString()).toList(),
        approvalProgress: ApprovalProgressRead.fromJson((json['approval_progress'] as Map? ?? const <String, dynamic>{}).cast<String, dynamic>()),
        undoToken: json['undo_token']?.toString(),
        undoExpiresAt: json['undo_expires_at']?.toString(),
      );

  final String bookingId;
  final String reference;
  final String status;
  final int version;
  final String? nextActor;
  final String? assignedToRole;
  final String? paymentDeadline;
  final List<String>? conditions;
  final ApprovalProgressRead approvalProgress;
  final String? undoToken;
  final String? undoExpiresAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'booking_id': bookingId,
        'reference': reference,
        'status': status,
        'version': version,
        if (nextActor != null) 'next_actor': nextActor,
        if (assignedToRole != null) 'assigned_to_role': assignedToRole,
        if (paymentDeadline != null) 'payment_deadline': paymentDeadline,
        if (conditions != null) 'conditions': conditions,
        'approval_progress': approvalProgress.toJson(),
        if (undoToken != null) 'undo_token': undoToken,
        if (undoExpiresAt != null) 'undo_expires_at': undoExpiresAt,
      };
}

class BookingInvoiceBundleResponse {
  const BookingInvoiceBundleResponse({required this.invoice, this.creditNotes});

  factory BookingInvoiceBundleResponse.fromJson(Map<String, dynamic> json) => BookingInvoiceBundleResponse(
        invoice: InvoiceRead.fromJson((json['invoice'] as Map? ?? const <String, dynamic>{}).cast<String, dynamic>()),
        creditNotes: (json['credit_notes'] as List?)?.map((e) => InvoiceRead.fromJson((e as Map).cast<String, dynamic>())).toList(),
      );

  final InvoiceRead invoice;
  final List<InvoiceRead>? creditNotes;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'invoice': invoice.toJson(),
        if (creditNotes != null) 'credit_notes': creditNotes?.map((e) => e.toJson()).toList(),
      };
}

class BookingNoteRequest {
  const BookingNoteRequest({required this.note});

  factory BookingNoteRequest.fromJson(Map<String, dynamic> json) => BookingNoteRequest(
        note: (json['note']?.toString() ?? ''),
      );

  final String note;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'note': note,
      };
}

class BookingOverrideRequest {
  const BookingOverrideRequest({required this.action, required this.reason, this.startsAt, this.endsAt, this.expectedVersion});

  factory BookingOverrideRequest.fromJson(Map<String, dynamic> json) => BookingOverrideRequest(
        action: (json['action']?.toString() ?? ''),
        reason: (json['reason']?.toString() ?? ''),
        startsAt: json['starts_at']?.toString(),
        endsAt: json['ends_at']?.toString(),
        expectedVersion: (json['expected_version'] as num?)?.toInt(),
      );

  final String action;
  final String reason;
  final String? startsAt;
  final String? endsAt;
  final int? expectedVersion;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'action': action,
        'reason': reason,
        if (startsAt != null) 'starts_at': startsAt,
        if (endsAt != null) 'ends_at': endsAt,
        if (expectedVersion != null) 'expected_version': expectedVersion,
      };
}

class BookingPassRead {
  const BookingPassRead({required this.token, required this.qrPayload, required this.bookingId, required this.reference, required this.venueId, required this.venueName, required this.renterName, required this.startsAt, required this.endsAt, required this.attendees, required this.status});

  factory BookingPassRead.fromJson(Map<String, dynamic> json) => BookingPassRead(
        token: (json['token']?.toString() ?? ''),
        qrPayload: (json['qr_payload']?.toString() ?? ''),
        bookingId: (json['booking_id']?.toString() ?? ''),
        reference: (json['reference']?.toString() ?? ''),
        venueId: (json['venue_id']?.toString() ?? ''),
        venueName: (json['venue_name']?.toString() ?? ''),
        renterName: (json['renter_name']?.toString() ?? ''),
        startsAt: (json['starts_at']?.toString() ?? ''),
        endsAt: (json['ends_at']?.toString() ?? ''),
        attendees: (json['attendees'] as num? ?? 0).toInt(),
        status: (json['status']?.toString() ?? ''),
      );

  final String token;
  final String qrPayload;
  final String bookingId;
  final String reference;
  final String venueId;
  final String venueName;
  final String renterName;
  final String startsAt;
  final String endsAt;
  final int attendees;
  final String status;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'token': token,
        'qr_payload': qrPayload,
        'booking_id': bookingId,
        'reference': reference,
        'venue_id': venueId,
        'venue_name': venueName,
        'renter_name': renterName,
        'starts_at': startsAt,
        'ends_at': endsAt,
        'attendees': attendees,
        'status': status,
      };
}

class BookingPrefill {
  const BookingPrefill({required this.venueId, required this.attendees, this.range, this.addons, required this.layout, this.eventType});

  factory BookingPrefill.fromJson(Map<String, dynamic> json) => BookingPrefill(
        venueId: (json['venue_id']?.toString() ?? ''),
        attendees: (json['attendees'] as num? ?? 0).toInt(),
        range: json['range'] is Map ? DateRangePrefill.fromJson((json['range'] as Map).cast<String, dynamic>()) : null,
        addons: (json['addons'] as List?)?.map((e) => BookingPrefillAddon.fromJson((e as Map).cast<String, dynamic>())).toList(),
        layout: (json['layout']?.toString() ?? ''),
        eventType: json['event_type']?.toString(),
      );

  final String venueId;
  final int attendees;
  final DateRangePrefill? range;
  final List<BookingPrefillAddon>? addons;
  final String layout;
  final String? eventType;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'venue_id': venueId,
        'attendees': attendees,
        if (range != null) 'range': range?.toJson(),
        if (addons != null) 'addons': addons?.map((e) => e.toJson()).toList(),
        'layout': layout,
        if (eventType != null) 'event_type': eventType,
      };
}

class BookingPrefillAddon {
  const BookingPrefillAddon({required this.addonId, required this.qty});

  factory BookingPrefillAddon.fromJson(Map<String, dynamic> json) => BookingPrefillAddon(
        addonId: (json['addon_id']?.toString() ?? ''),
        qty: (json['qty'] as num? ?? 0).toInt(),
      );

  final String addonId;
  final int qty;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'addon_id': addonId,
        'qty': qty,
      };
}

class BookingRescheduleRequest {
  const BookingRescheduleRequest({required this.startsAt, required this.endsAt, this.reason, this.expectedVersion});

  factory BookingRescheduleRequest.fromJson(Map<String, dynamic> json) => BookingRescheduleRequest(
        startsAt: (json['starts_at']?.toString() ?? ''),
        endsAt: (json['ends_at']?.toString() ?? ''),
        reason: json['reason']?.toString(),
        expectedVersion: (json['expected_version'] as num?)?.toInt(),
      );

  final String startsAt;
  final String endsAt;
  final String? reason;
  final int? expectedVersion;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'starts_at': startsAt,
        'ends_at': endsAt,
        if (reason != null) 'reason': reason,
        if (expectedVersion != null) 'expected_version': expectedVersion,
      };
}

class BookingRescheduleResponse {
  const BookingRescheduleResponse({required this.bookingId, required this.reference, required this.status, required this.version, required this.startsAt, required this.endsAt, required this.oldTotalPaise, required this.newTotalPaise, required this.rescheduleFeePaise, required this.priceDiffPaise, required this.additionalPaymentDuePaise, required this.refundIssuedPaise, this.refundId, required this.priceSnapshot});

  factory BookingRescheduleResponse.fromJson(Map<String, dynamic> json) => BookingRescheduleResponse(
        bookingId: (json['booking_id']?.toString() ?? ''),
        reference: (json['reference']?.toString() ?? ''),
        status: (json['status']?.toString() ?? ''),
        version: (json['version'] as num? ?? 0).toInt(),
        startsAt: (json['starts_at']?.toString() ?? ''),
        endsAt: (json['ends_at']?.toString() ?? ''),
        oldTotalPaise: (json['old_total_paise'] as num? ?? 0).toInt(),
        newTotalPaise: (json['new_total_paise'] as num? ?? 0).toInt(),
        rescheduleFeePaise: (json['reschedule_fee_paise'] as num? ?? 0).toInt(),
        priceDiffPaise: (json['price_diff_paise'] as num? ?? 0).toInt(),
        additionalPaymentDuePaise: (json['additional_payment_due_paise'] as num? ?? 0).toInt(),
        refundIssuedPaise: (json['refund_issued_paise'] as num? ?? 0).toInt(),
        refundId: json['refund_id']?.toString(),
        priceSnapshot: ((json['price_snapshot'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
      );

  final String bookingId;
  final String reference;
  final String status;
  final int version;
  final String startsAt;
  final String endsAt;
  final int oldTotalPaise;
  final int newTotalPaise;
  final int rescheduleFeePaise;
  final int priceDiffPaise;
  final int additionalPaymentDuePaise;
  final int refundIssuedPaise;
  final String? refundId;
  final Map<String, dynamic> priceSnapshot;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'booking_id': bookingId,
        'reference': reference,
        'status': status,
        'version': version,
        'starts_at': startsAt,
        'ends_at': endsAt,
        'old_total_paise': oldTotalPaise,
        'new_total_paise': newTotalPaise,
        'reschedule_fee_paise': rescheduleFeePaise,
        'price_diff_paise': priceDiffPaise,
        'additional_payment_due_paise': additionalPaymentDuePaise,
        'refund_issued_paise': refundIssuedPaise,
        if (refundId != null) 'refund_id': refundId,
        'price_snapshot': priceSnapshot,
      };
}

class BookingSubmitRequest {
  const BookingSubmitRequest({this.quoteHash, this.expectedVersion});

  factory BookingSubmitRequest.fromJson(Map<String, dynamic> json) => BookingSubmitRequest(
        quoteHash: json['quote_hash']?.toString(),
        expectedVersion: (json['expected_version'] as num?)?.toInt(),
      );

  final String? quoteHash;
  final int? expectedVersion;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (quoteHash != null) 'quote_hash': quoteHash,
        if (expectedVersion != null) 'expected_version': expectedVersion,
      };
}

class BookingTimelineEventRead {
  const BookingTimelineEventRead({required this.id, required this.typeValue, this.fromStatus, this.toStatus, this.note, this.metadata, required this.createdAt});

  factory BookingTimelineEventRead.fromJson(Map<String, dynamic> json) => BookingTimelineEventRead(
        id: (json['id']?.toString() ?? ''),
        typeValue: (json['type']?.toString() ?? ''),
        fromStatus: json['from_status']?.toString(),
        toStatus: json['to_status']?.toString(),
        note: json['note']?.toString(),
        metadata: (json['metadata'] as Map?)?.cast<String, dynamic>(),
        createdAt: (json['created_at']?.toString() ?? ''),
      );

  final String id;
  final String typeValue;
  final String? fromStatus;
  final String? toStatus;
  final String? note;
  final Map<String, dynamic>? metadata;
  final String createdAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'type': typeValue,
        if (fromStatus != null) 'from_status': fromStatus,
        if (toStatus != null) 'to_status': toStatus,
        if (note != null) 'note': note,
        if (metadata != null) 'metadata': metadata,
        'created_at': createdAt,
      };
}

class BookingUpdateRequest {
  const BookingUpdateRequest({this.startsAt, this.endsAt, this.attendees, this.eventDetails, this.addons, this.documentIds, this.expectedVersion});

  factory BookingUpdateRequest.fromJson(Map<String, dynamic> json) => BookingUpdateRequest(
        startsAt: json['starts_at']?.toString(),
        endsAt: json['ends_at']?.toString(),
        attendees: (json['attendees'] as num?)?.toInt(),
        eventDetails: (json['event_details'] as Map?)?.cast<String, dynamic>(),
        addons: (json['addons'] as List?)?.map((e) => AddonSelectionSchema.fromJson((e as Map).cast<String, dynamic>())).toList(),
        documentIds: (json['document_ids'] as List?)?.map((e) => e.toString()).toList(),
        expectedVersion: (json['expected_version'] as num?)?.toInt(),
      );

  final String? startsAt;
  final String? endsAt;
  final int? attendees;
  final Map<String, dynamic>? eventDetails;
  final List<AddonSelectionSchema>? addons;
  final List<String>? documentIds;
  final int? expectedVersion;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (startsAt != null) 'starts_at': startsAt,
        if (endsAt != null) 'ends_at': endsAt,
        if (attendees != null) 'attendees': attendees,
        if (eventDetails != null) 'event_details': eventDetails,
        if (addons != null) 'addons': addons?.map((e) => e.toJson()).toList(),
        if (documentIds != null) 'document_ids': documentIds,
        if (expectedVersion != null) 'expected_version': expectedVersion,
      };
}

class BulkDecisionItem {
  const BulkDecisionItem({required this.bookingId, required this.expectedVersion});

  factory BulkDecisionItem.fromJson(Map<String, dynamic> json) => BulkDecisionItem(
        bookingId: (json['booking_id']?.toString() ?? ''),
        expectedVersion: (json['expected_version'] as num? ?? 0).toInt(),
      );

  final String bookingId;
  final int expectedVersion;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'booking_id': bookingId,
        'expected_version': expectedVersion,
      };
}

class BulkDecisionItemResult {
  const BulkDecisionItemResult({required this.bookingId, required this.ok, this.status, this.version, this.errorCode, this.message});

  factory BulkDecisionItemResult.fromJson(Map<String, dynamic> json) => BulkDecisionItemResult(
        bookingId: (json['booking_id']?.toString() ?? ''),
        ok: (json['ok'] as bool? ?? false),
        status: json['status']?.toString(),
        version: (json['version'] as num?)?.toInt(),
        errorCode: json['error_code']?.toString(),
        message: json['message']?.toString(),
      );

  final String bookingId;
  final bool ok;
  final String? status;
  final int? version;
  final String? errorCode;
  final String? message;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'booking_id': bookingId,
        'ok': ok,
        if (status != null) 'status': status,
        if (version != null) 'version': version,
        if (errorCode != null) 'error_code': errorCode,
        if (message != null) 'message': message,
      };
}

class BulkDecisionRequest {
  const BulkDecisionRequest({required this.items, required this.action, this.reason, this.paymentDeadlineHours});

  factory BulkDecisionRequest.fromJson(Map<String, dynamic> json) => BulkDecisionRequest(
        items: ((json['items'] as List?)?.map((e) => BulkDecisionItem.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <BulkDecisionItem>[]),
        action: (json['action']?.toString() ?? ''),
        reason: json['reason']?.toString(),
        paymentDeadlineHours: (json['payment_deadline_hours'] as num?)?.toInt(),
      );

  final List<BulkDecisionItem> items;
  final String action;
  final String? reason;
  final int? paymentDeadlineHours;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'items': items.map((e) => e.toJson()).toList(),
        'action': action,
        if (reason != null) 'reason': reason,
        if (paymentDeadlineHours != null) 'payment_deadline_hours': paymentDeadlineHours,
      };
}

class BulkDecisionResponse {
  const BulkDecisionResponse({required this.succeeded, required this.failed, required this.results});

  factory BulkDecisionResponse.fromJson(Map<String, dynamic> json) => BulkDecisionResponse(
        succeeded: (json['succeeded'] as num? ?? 0).toInt(),
        failed: (json['failed'] as num? ?? 0).toInt(),
        results: ((json['results'] as List?)?.map((e) => BulkDecisionItemResult.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <BulkDecisionItemResult>[]),
      );

  final int succeeded;
  final int failed;
  final List<BulkDecisionItemResult> results;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'succeeded': succeeded,
        'failed': failed,
        'results': results.map((e) => e.toJson()).toList(),
      };
}

class CalendarEventRead {
  const CalendarEventRead({required this.id, required this.kind, required this.venueId, required this.venueName, required this.startsAt, required this.endsAt, required this.blockedStartsAt, required this.blockedEndsAt, required this.colorKey, required this.title, this.reference, this.status, this.renterName, this.needsPrincipal, this.reason});

  factory CalendarEventRead.fromJson(Map<String, dynamic> json) => CalendarEventRead(
        id: (json['id']?.toString() ?? ''),
        kind: (json['kind']?.toString() ?? ''),
        venueId: (json['venue_id']?.toString() ?? ''),
        venueName: (json['venue_name']?.toString() ?? ''),
        startsAt: (json['starts_at']?.toString() ?? ''),
        endsAt: (json['ends_at']?.toString() ?? ''),
        blockedStartsAt: (json['blocked_starts_at']?.toString() ?? ''),
        blockedEndsAt: (json['blocked_ends_at']?.toString() ?? ''),
        colorKey: (json['color_key']?.toString() ?? ''),
        title: (json['title']?.toString() ?? ''),
        reference: json['reference']?.toString(),
        status: json['status']?.toString(),
        renterName: json['renter_name']?.toString(),
        needsPrincipal: json['needs_principal'] as bool?,
        reason: json['reason']?.toString(),
      );

  final String id;
  final String kind;
  final String venueId;
  final String venueName;
  final String startsAt;
  final String endsAt;
  final String blockedStartsAt;
  final String blockedEndsAt;
  final String colorKey;
  final String title;
  final String? reference;
  final String? status;
  final String? renterName;
  final bool? needsPrincipal;
  final String? reason;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'kind': kind,
        'venue_id': venueId,
        'venue_name': venueName,
        'starts_at': startsAt,
        'ends_at': endsAt,
        'blocked_starts_at': blockedStartsAt,
        'blocked_ends_at': blockedEndsAt,
        'color_key': colorKey,
        'title': title,
        if (reference != null) 'reference': reference,
        if (status != null) 'status': status,
        if (renterName != null) 'renter_name': renterName,
        if (needsPrincipal != null) 'needs_principal': needsPrincipal,
        if (reason != null) 'reason': reason,
      };
}

class CallbackRequestUpdate {
  const CallbackRequestUpdate({this.status, this.assignedTo, this.meetingLink, this.notes});

  factory CallbackRequestUpdate.fromJson(Map<String, dynamic> json) => CallbackRequestUpdate(
        status: (json['status'] as Map?)?.cast<String, dynamic>(),
        assignedTo: json['assigned_to']?.toString(),
        meetingLink: json['meeting_link']?.toString(),
        notes: json['notes']?.toString(),
      );

  final Map<String, dynamic>? status;
  final String? assignedTo;
  final String? meetingLink;
  final String? notes;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (status != null) 'status': status,
        if (assignedTo != null) 'assigned_to': assignedTo,
        if (meetingLink != null) 'meeting_link': meetingLink,
        if (notes != null) 'notes': notes,
      };
}

class CancelPreviewResponse {
  const CancelPreviewResponse({required this.bookingId, required this.reference, required this.hoursBeforeStart, required this.refundPercent, required this.paidPaise, required this.eligibleBasePaise, required this.nonRefundableFeesPaise, required this.feeRefundPaise, required this.depositRefundPaise, required this.totalRefundPaise, this.currency});

  factory CancelPreviewResponse.fromJson(Map<String, dynamic> json) => CancelPreviewResponse(
        bookingId: (json['booking_id']?.toString() ?? ''),
        reference: (json['reference']?.toString() ?? ''),
        hoursBeforeStart: (json['hours_before_start'] as num? ?? 0).toDouble(),
        refundPercent: (json['refund_percent'] as num? ?? 0).toInt(),
        paidPaise: (json['paid_paise'] as num? ?? 0).toInt(),
        eligibleBasePaise: (json['eligible_base_paise'] as num? ?? 0).toInt(),
        nonRefundableFeesPaise: (json['non_refundable_fees_paise'] as num? ?? 0).toInt(),
        feeRefundPaise: (json['fee_refund_paise'] as num? ?? 0).toInt(),
        depositRefundPaise: (json['deposit_refund_paise'] as num? ?? 0).toInt(),
        totalRefundPaise: (json['total_refund_paise'] as num? ?? 0).toInt(),
        currency: json['currency']?.toString(),
      );

  final String bookingId;
  final String reference;
  final double hoursBeforeStart;
  final int refundPercent;
  final int paidPaise;
  final int eligibleBasePaise;
  final int nonRefundableFeesPaise;
  final int feeRefundPaise;
  final int depositRefundPaise;
  final int totalRefundPaise;
  final String? currency;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'booking_id': bookingId,
        'reference': reference,
        'hours_before_start': hoursBeforeStart,
        'refund_percent': refundPercent,
        'paid_paise': paidPaise,
        'eligible_base_paise': eligibleBasePaise,
        'non_refundable_fees_paise': nonRefundableFeesPaise,
        'fee_refund_paise': feeRefundPaise,
        'deposit_refund_paise': depositRefundPaise,
        'total_refund_paise': totalRefundPaise,
        if (currency != null) 'currency': currency,
      };
}

class CancellationPreviewRequest {
  const CancellationPreviewRequest({required this.bookingAmountPaise, required this.hoursBefore, this.venueId, this.initiatedBy, this.rentalPaise, this.addonsPaise, this.cleaningPaise});

  factory CancellationPreviewRequest.fromJson(Map<String, dynamic> json) => CancellationPreviewRequest(
        bookingAmountPaise: (json['booking_amount_paise'] as num? ?? 0).toInt(),
        hoursBefore: (json['hours_before'] as num? ?? 0).toInt(),
        venueId: json['venue_id']?.toString(),
        initiatedBy: json['initiated_by']?.toString(),
        rentalPaise: (json['rental_paise'] as num?)?.toInt(),
        addonsPaise: (json['addons_paise'] as num?)?.toInt(),
        cleaningPaise: (json['cleaning_paise'] as num?)?.toInt(),
      );

  final int bookingAmountPaise;
  final int hoursBefore;
  final String? venueId;
  final String? initiatedBy;
  final int? rentalPaise;
  final int? addonsPaise;
  final int? cleaningPaise;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'booking_amount_paise': bookingAmountPaise,
        'hours_before': hoursBefore,
        if (venueId != null) 'venue_id': venueId,
        if (initiatedBy != null) 'initiated_by': initiatedBy,
        if (rentalPaise != null) 'rental_paise': rentalPaise,
        if (addonsPaise != null) 'addons_paise': addonsPaise,
        if (cleaningPaise != null) 'cleaning_paise': cleaningPaise,
      };
}

class CancellationPreviewResponse {
  const CancellationPreviewResponse({required this.bookingAmountPaise, required this.eligibleAmountPaise, required this.hoursBefore, required this.initiatedBy, required this.refundPercent, required this.nonRefundableFeesPaise, required this.refundPaise, required this.retainedPaise, required this.explanation});

  factory CancellationPreviewResponse.fromJson(Map<String, dynamic> json) => CancellationPreviewResponse(
        bookingAmountPaise: (json['booking_amount_paise'] as num? ?? 0).toInt(),
        eligibleAmountPaise: (json['eligible_amount_paise'] as num? ?? 0).toInt(),
        hoursBefore: (json['hours_before'] as num? ?? 0).toInt(),
        initiatedBy: (json['initiated_by']?.toString() ?? ''),
        refundPercent: (json['refund_percent'] as num? ?? 0).toInt(),
        nonRefundableFeesPaise: (json['non_refundable_fees_paise'] as num? ?? 0).toInt(),
        refundPaise: (json['refund_paise'] as num? ?? 0).toInt(),
        retainedPaise: (json['retained_paise'] as num? ?? 0).toInt(),
        explanation: (json['explanation']?.toString() ?? ''),
      );

  final int bookingAmountPaise;
  final int eligibleAmountPaise;
  final int hoursBefore;
  final String initiatedBy;
  final int refundPercent;
  final int nonRefundableFeesPaise;
  final int refundPaise;
  final int retainedPaise;
  final String explanation;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'booking_amount_paise': bookingAmountPaise,
        'eligible_amount_paise': eligibleAmountPaise,
        'hours_before': hoursBefore,
        'initiated_by': initiatedBy,
        'refund_percent': refundPercent,
        'non_refundable_fees_paise': nonRefundableFeesPaise,
        'refund_paise': refundPaise,
        'retained_paise': retainedPaise,
        'explanation': explanation,
      };
}

class CheckoutPayload {
  const CheckoutPayload({required this.provider, required this.orderId, required this.keyId, required this.amountPaise, required this.currency, required this.receipt, this.checkoutUrl, this.prefill});

  factory CheckoutPayload.fromJson(Map<String, dynamic> json) => CheckoutPayload(
        provider: (json['provider']?.toString() ?? ''),
        orderId: (json['order_id']?.toString() ?? ''),
        keyId: (json['key_id']?.toString() ?? ''),
        amountPaise: (json['amount_paise'] as num? ?? 0).toInt(),
        currency: (json['currency']?.toString() ?? ''),
        receipt: (json['receipt']?.toString() ?? ''),
        checkoutUrl: json['checkout_url']?.toString(),
        prefill: (json['prefill'] as Map?)?.cast<String, dynamic>(),
      );

  final String provider;
  final String orderId;
  final String keyId;
  final int amountPaise;
  final String currency;
  final String receipt;
  final String? checkoutUrl;
  final Map<String, dynamic>? prefill;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'provider': provider,
        'order_id': orderId,
        'key_id': keyId,
        'amount_paise': amountPaise,
        'currency': currency,
        'receipt': receipt,
        if (checkoutUrl != null) 'checkout_url': checkoutUrl,
        if (prefill != null) 'prefill': prefill,
      };
}

class ChipsFormField {
  const ChipsFormField({required this.key, required this.label, this.help, this.requiredValue, this.order, this.section, this.visibleIf, this.mapsTo, required this.options, this.typeValue, this.multi, this.defaultValue});

  factory ChipsFormField.fromJson(Map<String, dynamic> json) => ChipsFormField(
        key: (json['key']?.toString() ?? ''),
        label: (json['label']?.toString() ?? ''),
        help: json['help']?.toString(),
        requiredValue: json['required'] as bool?,
        order: (json['order'] as num?)?.toInt(),
        section: json['section']?.toString(),
        visibleIf: json['visible_if'] is Map ? VisibleIfCondition.fromJson((json['visible_if'] as Map).cast<String, dynamic>()) : null,
        mapsTo: json['maps_to']?.toString(),
        options: ((json['options'] as List?)?.map((e) => FormFieldOption.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <FormFieldOption>[]),
        typeValue: json['type']?.toString(),
        multi: json['multi'] as bool?,
        defaultValue: (json['default'] as List?)?.map((e) => e.toString()).toList(),
      );

  final String key;
  final String label;
  final String? help;
  final bool? requiredValue;
  final int? order;
  final String? section;
  final VisibleIfCondition? visibleIf;
  final String? mapsTo;
  final List<FormFieldOption> options;
  final String? typeValue;
  final bool? multi;
  final List<String>? defaultValue;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'key': key,
        'label': label,
        if (help != null) 'help': help,
        if (requiredValue != null) 'required': requiredValue,
        if (order != null) 'order': order,
        if (section != null) 'section': section,
        if (visibleIf != null) 'visible_if': visibleIf?.toJson(),
        if (mapsTo != null) 'maps_to': mapsTo,
        'options': options.map((e) => e.toJson()).toList(),
        if (typeValue != null) 'type': typeValue,
        if (multi != null) 'multi': multi,
        if (defaultValue != null) 'default': defaultValue,
      };
}

class CmsBlockAdminSummary {
  const CmsBlockAdminSummary({required this.key, required this.locale, required this.publishedVersion, required this.hasPendingDraft, this.publishedAt, this.updatedAt});

  factory CmsBlockAdminSummary.fromJson(Map<String, dynamic> json) => CmsBlockAdminSummary(
        key: (json['key']?.toString() ?? ''),
        locale: (json['locale']?.toString() ?? ''),
        publishedVersion: (json['published_version'] as num? ?? 0).toInt(),
        hasPendingDraft: (json['has_pending_draft'] as bool? ?? false),
        publishedAt: json['published_at']?.toString(),
        updatedAt: json['updated_at']?.toString(),
      );

  final String key;
  final String locale;
  final int publishedVersion;
  final bool hasPendingDraft;
  final String? publishedAt;
  final String? updatedAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'key': key,
        'locale': locale,
        'published_version': publishedVersion,
        'has_pending_draft': hasPendingDraft,
        if (publishedAt != null) 'published_at': publishedAt,
        if (updatedAt != null) 'updated_at': updatedAt,
      };
}

class CmsBlockDraftUpdate {
  const CmsBlockDraftUpdate({required this.content, this.locale});

  factory CmsBlockDraftUpdate.fromJson(Map<String, dynamic> json) => CmsBlockDraftUpdate(
        content: ((json['content'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        locale: json['locale']?.toString(),
      );

  final Map<String, dynamic> content;
  final String? locale;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'content': content,
        if (locale != null) 'locale': locale,
      };
}

class CmsBlockPreviewResponse {
  const CmsBlockPreviewResponse({required this.key, required this.locale, required this.publishedVersion, required this.hasPendingDraft, required this.preview, required this.diffSummary, required this.confirmationToken});

  factory CmsBlockPreviewResponse.fromJson(Map<String, dynamic> json) => CmsBlockPreviewResponse(
        key: (json['key']?.toString() ?? ''),
        locale: (json['locale']?.toString() ?? ''),
        publishedVersion: (json['published_version'] as num? ?? 0).toInt(),
        hasPendingDraft: (json['has_pending_draft'] as bool? ?? false),
        preview: CmsBlockPublicRead.fromJson((json['preview'] as Map? ?? const <String, dynamic>{}).cast<String, dynamic>()),
        diffSummary: ((json['diff_summary'] as List?)?.map((e) => FieldDiff.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <FieldDiff>[]),
        confirmationToken: (json['confirmation_token']?.toString() ?? ''),
      );

  final String key;
  final String locale;
  final int publishedVersion;
  final bool hasPendingDraft;
  final CmsBlockPublicRead preview;
  final List<FieldDiff> diffSummary;
  final String confirmationToken;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'key': key,
        'locale': locale,
        'published_version': publishedVersion,
        'has_pending_draft': hasPendingDraft,
        'preview': preview.toJson(),
        'diff_summary': diffSummary.map((e) => e.toJson()).toList(),
        'confirmation_token': confirmationToken,
      };
}

class CmsBlockPublicRead {
  const CmsBlockPublicRead({required this.key, required this.locale, required this.version, required this.status, required this.content, this.publishedAt, this.liveCancellationPolicy});

  factory CmsBlockPublicRead.fromJson(Map<String, dynamic> json) => CmsBlockPublicRead(
        key: (json['key']?.toString() ?? ''),
        locale: (json['locale']?.toString() ?? ''),
        version: (json['version'] as num? ?? 0).toInt(),
        status: (json['status']?.toString() ?? ''),
        content: ((json['content'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        publishedAt: json['published_at']?.toString(),
        liveCancellationPolicy: (json['live_cancellation_policy'] as Map?)?.cast<String, dynamic>(),
      );

  final String key;
  final String locale;
  final int version;
  final String status;
  final Map<String, dynamic> content;
  final String? publishedAt;
  final Map<String, dynamic>? liveCancellationPolicy;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'key': key,
        'locale': locale,
        'version': version,
        'status': status,
        'content': content,
        if (publishedAt != null) 'published_at': publishedAt,
        if (liveCancellationPolicy != null) 'live_cancellation_policy': liveCancellationPolicy,
      };
}

class CmsPublishRequest {
  const CmsPublishRequest({required this.confirmationToken, this.changeNote, this.locale});

  factory CmsPublishRequest.fromJson(Map<String, dynamic> json) => CmsPublishRequest(
        confirmationToken: (json['confirmation_token']?.toString() ?? ''),
        changeNote: json['change_note']?.toString(),
        locale: json['locale']?.toString(),
      );

  final String confirmationToken;
  final String? changeNote;
  final String? locale;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'confirmation_token': confirmationToken,
        if (changeNote != null) 'change_note': changeNote,
        if (locale != null) 'locale': locale,
      };
}

class CmsVersionItem {
  const CmsVersionItem({required this.version, required this.locale, required this.status, this.changeNote, this.createdBy, required this.createdAt, required this.content});

  factory CmsVersionItem.fromJson(Map<String, dynamic> json) => CmsVersionItem(
        version: (json['version'] as num? ?? 0).toInt(),
        locale: (json['locale']?.toString() ?? ''),
        status: (json['status']?.toString() ?? ''),
        changeNote: json['change_note']?.toString(),
        createdBy: json['created_by']?.toString(),
        createdAt: (json['created_at']?.toString() ?? ''),
        content: ((json['content'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
      );

  final int version;
  final String locale;
  final String status;
  final String? changeNote;
  final String? createdBy;
  final String createdAt;
  final Map<String, dynamic> content;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'version': version,
        'locale': locale,
        'status': status,
        if (changeNote != null) 'change_note': changeNote,
        if (createdBy != null) 'created_by': createdBy,
        'created_at': createdAt,
        'content': content,
      };
}

class CreateOrderRequest {
  const CreateOrderRequest({required this.bookingId});

  factory CreateOrderRequest.fromJson(Map<String, dynamic> json) => CreateOrderRequest(
        bookingId: (json['booking_id']?.toString() ?? ''),
      );

  final String bookingId;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'booking_id': bookingId,
      };
}

class CreateOrderResponse {
  const CreateOrderResponse({required this.paymentId, required this.bookingId, required this.status, required this.checkout});

  factory CreateOrderResponse.fromJson(Map<String, dynamic> json) => CreateOrderResponse(
        paymentId: (json['payment_id']?.toString() ?? ''),
        bookingId: (json['booking_id']?.toString() ?? ''),
        status: (json['status']?.toString() ?? ''),
        checkout: CheckoutPayload.fromJson((json['checkout'] as Map? ?? const <String, dynamic>{}).cast<String, dynamic>()),
      );

  final String paymentId;
  final String bookingId;
  final String status;
  final CheckoutPayload checkout;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'payment_id': paymentId,
        'booking_id': bookingId,
        'status': status,
        'checkout': checkout.toJson(),
      };
}

class CronScheduleInfo {
  const CronScheduleInfo({required this.name, required this.schedule, required this.description});

  factory CronScheduleInfo.fromJson(Map<String, dynamic> json) => CronScheduleInfo(
        name: (json['name']?.toString() ?? ''),
        schedule: (json['schedule']?.toString() ?? ''),
        description: (json['description']?.toString() ?? ''),
      );

  final String name;
  final String schedule;
  final String description;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'name': name,
        'schedule': schedule,
        'description': description,
      };
}

class CursorPageAuditLogRead {
  const CursorPageAuditLogRead({required this.items, this.nextCursor});

  factory CursorPageAuditLogRead.fromJson(Map<String, dynamic> json) => CursorPageAuditLogRead(
        items: ((json['items'] as List?)?.map((e) => AuditLogRead.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <AuditLogRead>[]),
        nextCursor: json['next_cursor']?.toString(),
      );

  final List<AuditLogRead> items;
  final String? nextCursor;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'items': items.map((e) => e.toJson()).toList(),
        if (nextCursor != null) 'next_cursor': nextCursor,
      };
}

class CursorPageDepositRead {
  const CursorPageDepositRead({required this.items, this.nextCursor});

  factory CursorPageDepositRead.fromJson(Map<String, dynamic> json) => CursorPageDepositRead(
        items: ((json['items'] as List?)?.map((e) => DepositRead.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <DepositRead>[]),
        nextCursor: json['next_cursor']?.toString(),
      );

  final List<DepositRead> items;
  final String? nextCursor;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'items': items.map((e) => e.toJson()).toList(),
        if (nextCursor != null) 'next_cursor': nextCursor,
      };
}

class CursorPageInvoiceSummaryRead {
  const CursorPageInvoiceSummaryRead({required this.items, this.nextCursor});

  factory CursorPageInvoiceSummaryRead.fromJson(Map<String, dynamic> json) => CursorPageInvoiceSummaryRead(
        items: ((json['items'] as List?)?.map((e) => InvoiceSummaryRead.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <InvoiceSummaryRead>[]),
        nextCursor: json['next_cursor']?.toString(),
      );

  final List<InvoiceSummaryRead> items;
  final String? nextCursor;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'items': items.map((e) => e.toJson()).toList(),
        if (nextCursor != null) 'next_cursor': nextCursor,
      };
}

class CursorPageMePaymentHistoryItem {
  const CursorPageMePaymentHistoryItem({required this.items, this.nextCursor});

  factory CursorPageMePaymentHistoryItem.fromJson(Map<String, dynamic> json) => CursorPageMePaymentHistoryItem(
        items: ((json['items'] as List?)?.map((e) => MePaymentHistoryItem.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <MePaymentHistoryItem>[]),
        nextCursor: json['next_cursor']?.toString(),
      );

  final List<MePaymentHistoryItem> items;
  final String? nextCursor;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'items': items.map((e) => e.toJson()).toList(),
        if (nextCursor != null) 'next_cursor': nextCursor,
      };
}

class CursorPageNotificationLogRead {
  const CursorPageNotificationLogRead({required this.items, this.nextCursor});

  factory CursorPageNotificationLogRead.fromJson(Map<String, dynamic> json) => CursorPageNotificationLogRead(
        items: ((json['items'] as List?)?.map((e) => NotificationLogRead.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <NotificationLogRead>[]),
        nextCursor: json['next_cursor']?.toString(),
      );

  final List<NotificationLogRead> items;
  final String? nextCursor;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'items': items.map((e) => e.toJson()).toList(),
        if (nextCursor != null) 'next_cursor': nextCursor,
      };
}

class CursorPagePaymentRead {
  const CursorPagePaymentRead({required this.items, this.nextCursor});

  factory CursorPagePaymentRead.fromJson(Map<String, dynamic> json) => CursorPagePaymentRead(
        items: ((json['items'] as List?)?.map((e) => PaymentRead.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <PaymentRead>[]),
        nextCursor: json['next_cursor']?.toString(),
      );

  final List<PaymentRead> items;
  final String? nextCursor;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'items': items.map((e) => e.toJson()).toList(),
        if (nextCursor != null) 'next_cursor': nextCursor,
      };
}

class CursorPageRenterBookingSummaryRead {
  const CursorPageRenterBookingSummaryRead({required this.items, this.nextCursor});

  factory CursorPageRenterBookingSummaryRead.fromJson(Map<String, dynamic> json) => CursorPageRenterBookingSummaryRead(
        items: ((json['items'] as List?)?.map((e) => RenterBookingSummaryRead.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <RenterBookingSummaryRead>[]),
        nextCursor: json['next_cursor']?.toString(),
      );

  final List<RenterBookingSummaryRead> items;
  final String? nextCursor;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'items': items.map((e) => e.toJson()).toList(),
        if (nextCursor != null) 'next_cursor': nextCursor,
      };
}

class CursorPageStaffBookingSummaryRead {
  const CursorPageStaffBookingSummaryRead({required this.items, this.nextCursor});

  factory CursorPageStaffBookingSummaryRead.fromJson(Map<String, dynamic> json) => CursorPageStaffBookingSummaryRead(
        items: ((json['items'] as List?)?.map((e) => StaffBookingSummaryRead.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <StaffBookingSummaryRead>[]),
        nextCursor: json['next_cursor']?.toString(),
      );

  final List<StaffBookingSummaryRead> items;
  final String? nextCursor;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'items': items.map((e) => e.toJson()).toList(),
        if (nextCursor != null) 'next_cursor': nextCursor,
      };
}

class CursorPageVenueSummaryRead {
  const CursorPageVenueSummaryRead({required this.items, this.nextCursor});

  factory CursorPageVenueSummaryRead.fromJson(Map<String, dynamic> json) => CursorPageVenueSummaryRead(
        items: ((json['items'] as List?)?.map((e) => VenueSummaryRead.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <VenueSummaryRead>[]),
        nextCursor: json['next_cursor']?.toString(),
      );

  final List<VenueSummaryRead> items;
  final String? nextCursor;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'items': items.map((e) => e.toJson()).toList(),
        if (nextCursor != null) 'next_cursor': nextCursor,
      };
}

class CustomiserHistoryDeleteResponse {
  const CustomiserHistoryDeleteResponse({required this.deletedCount, required this.message});

  factory CustomiserHistoryDeleteResponse.fromJson(Map<String, dynamic> json) => CustomiserHistoryDeleteResponse(
        deletedCount: (json['deleted_count'] as num? ?? 0).toInt(),
        message: (json['message']?.toString() ?? ''),
      );

  final int deletedCount;
  final String message;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'deleted_count': deletedCount,
        'message': message,
      };
}

class CustomiserParseRequest {
  const CustomiserParseRequest({required this.text, this.mode});

  factory CustomiserParseRequest.fromJson(Map<String, dynamic> json) => CustomiserParseRequest(
        text: (json['text']?.toString() ?? ''),
        mode: json['mode']?.toString(),
      );

  final String text;
  final String? mode;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'text': text,
        if (mode != null) 'mode': mode,
      };
}

class CustomiserParseResponse {
  const CustomiserParseResponse({this.fields, this.chips, this.missing, required this.source});

  factory CustomiserParseResponse.fromJson(Map<String, dynamic> json) => CustomiserParseResponse(
        fields: (json['fields'] as Map?)?.cast<String, dynamic>(),
        chips: (json['chips'] as List?)?.map((e) => ParsedChip.fromJson((e as Map).cast<String, dynamic>())).toList(),
        missing: (json['missing'] as List?)?.map((e) => MissingFieldPrompt.fromJson((e as Map).cast<String, dynamic>())).toList(),
        source: (json['source']?.toString() ?? ''),
      );

  final Map<String, dynamic>? fields;
  final List<ParsedChip>? chips;
  final List<MissingFieldPrompt>? missing;
  final String source;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (fields != null) 'fields': fields,
        if (chips != null) 'chips': chips?.map((e) => e.toJson()).toList(),
        if (missing != null) 'missing': missing?.map((e) => e.toJson()).toList(),
        'source': source,
      };
}

class CustomiserRecommendRequest {
  const CustomiserRecommendRequest({this.answers, this.mode, this.rawText, this.includeAlternatives});

  factory CustomiserRecommendRequest.fromJson(Map<String, dynamic> json) => CustomiserRecommendRequest(
        answers: (json['answers'] as Map?)?.cast<String, dynamic>(),
        mode: json['mode']?.toString(),
        rawText: json['raw_text']?.toString(),
        includeAlternatives: json['include_alternatives'] as bool?,
      );

  final Map<String, dynamic>? answers;
  final String? mode;
  final String? rawText;
  final bool? includeAlternatives;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (answers != null) 'answers': answers,
        if (mode != null) 'mode': mode,
        if (rawText != null) 'raw_text': rawText,
        if (includeAlternatives != null) 'include_alternatives': includeAlternatives,
      };
}

class CustomiserRecommendResponse {
  const CustomiserRecommendResponse({this.results, this.alternativesNote, this.appliedWeights});

  factory CustomiserRecommendResponse.fromJson(Map<String, dynamic> json) => CustomiserRecommendResponse(
        results: (json['results'] as List?)?.map((e) => VenueRecommendation.fromJson((e as Map).cast<String, dynamic>())).toList(),
        alternativesNote: json['alternatives_note']?.toString(),
        appliedWeights: (json['applied_weights'] as Map?)?.cast<String, dynamic>(),
      );

  final List<VenueRecommendation>? results;
  final String? alternativesNote;
  final Map<String, dynamic>? appliedWeights;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (results != null) 'results': results?.map((e) => e.toJson()).toList(),
        if (alternativesNote != null) 'alternatives_note': alternativesNote,
        if (appliedWeights != null) 'applied_weights': appliedWeights,
      };
}

class DashboardResponse {
  const DashboardResponse({required this.generatedAt, required this.kpis, this.waitingLongerThanSla, this.todaysSchedule, this.upcoming7Days, this.recentActivity});

  factory DashboardResponse.fromJson(Map<String, dynamic> json) => DashboardResponse(
        generatedAt: (json['generated_at']?.toString() ?? ''),
        kpis: ((json['kpis'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        waitingLongerThanSla: (json['waiting_longer_than_sla'] as List?)?.map((e) => SlaWaitingItem.fromJson((e as Map).cast<String, dynamic>())).toList(),
        todaysSchedule: (json['todays_schedule'] as List?)?.map((e) => ScheduleBookingItem.fromJson((e as Map).cast<String, dynamic>())).toList(),
        upcoming7Days: (json['upcoming_7_days'] as List?)?.map((e) => ScheduleBookingItem.fromJson((e as Map).cast<String, dynamic>())).toList(),
        recentActivity: (json['recent_activity'] as List?)?.map((e) => RecentActivityItem.fromJson((e as Map).cast<String, dynamic>())).toList(),
      );

  final String generatedAt;
  final Map<String, dynamic> kpis;
  final List<SlaWaitingItem>? waitingLongerThanSla;
  final List<ScheduleBookingItem>? todaysSchedule;
  final List<ScheduleBookingItem>? upcoming7Days;
  final List<RecentActivityItem>? recentActivity;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'generated_at': generatedAt,
        'kpis': kpis,
        if (waitingLongerThanSla != null) 'waiting_longer_than_sla': waitingLongerThanSla?.map((e) => e.toJson()).toList(),
        if (todaysSchedule != null) 'todays_schedule': todaysSchedule?.map((e) => e.toJson()).toList(),
        if (upcoming7Days != null) 'upcoming_7_days': upcoming7Days?.map((e) => e.toJson()).toList(),
        if (recentActivity != null) 'recent_activity': recentActivity?.map((e) => e.toJson()).toList(),
      };
}

class DateRangePrefill {
  const DateRangePrefill({required this.startsAt, required this.endsAt});

  factory DateRangePrefill.fromJson(Map<String, dynamic> json) => DateRangePrefill(
        startsAt: (json['starts_at']?.toString() ?? ''),
        endsAt: (json['ends_at']?.toString() ?? ''),
      );

  final String startsAt;
  final String endsAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'starts_at': startsAt,
        'ends_at': endsAt,
      };
}

class DayAvailabilityRead {
  const DayAvailabilityRead({required this.date, required this.status, required this.operatingHours, this.bookedRanges, this.hourlySlots});

  factory DayAvailabilityRead.fromJson(Map<String, dynamic> json) => DayAvailabilityRead(
        date: (json['date']?.toString() ?? ''),
        status: (json['status']?.toString() ?? ''),
        operatingHours: OperatingDayHoursRead.fromJson((json['operating_hours'] as Map? ?? const <String, dynamic>{}).cast<String, dynamic>()),
        bookedRanges: (json['booked_ranges'] as List?)?.map((e) => BookedRangeRead.fromJson((e as Map).cast<String, dynamic>())).toList(),
        hourlySlots: (json['hourly_slots'] as List?)?.map((e) => HourlySlotRead.fromJson((e as Map).cast<String, dynamic>())).toList(),
      );

  final String date;
  final String status;
  final OperatingDayHoursRead operatingHours;
  final List<BookedRangeRead>? bookedRanges;
  final List<HourlySlotRead>? hourlySlots;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'date': date,
        'status': status,
        'operating_hours': operatingHours.toJson(),
        if (bookedRanges != null) 'booked_ranges': bookedRanges?.map((e) => e.toJson()).toList(),
        if (hourlySlots != null) 'hourly_slots': hourlySlots?.map((e) => e.toJson()).toList(),
      };
}

class DepositDeductionItem {
  const DepositDeductionItem({required this.reason, required this.amountPaise});

  factory DepositDeductionItem.fromJson(Map<String, dynamic> json) => DepositDeductionItem(
        reason: (json['reason']?.toString() ?? ''),
        amountPaise: (json['amount_paise'] as num? ?? 0).toInt(),
      );

  final String reason;
  final int amountPaise;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'reason': reason,
        'amount_paise': amountPaise,
      };
}

class DepositForfeitRequest {
  const DepositForfeitRequest({required this.reason});

  factory DepositForfeitRequest.fromJson(Map<String, dynamic> json) => DepositForfeitRequest(
        reason: (json['reason']?.toString() ?? ''),
      );

  final String reason;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'reason': reason,
      };
}

class DepositRead {
  const DepositRead({required this.id, required this.bookingId, this.bookingReference, this.venueName, this.renterName, this.eventEndsAt, this.eligibleAt, this.isDue, required this.amountPaise, required this.status, required this.releasedAmountPaise, required this.deductions, this.releasedBy, this.releasedAt, this.refundId, required this.createdAt});

  factory DepositRead.fromJson(Map<String, dynamic> json) => DepositRead(
        id: (json['id']?.toString() ?? ''),
        bookingId: (json['booking_id']?.toString() ?? ''),
        bookingReference: json['booking_reference']?.toString(),
        venueName: json['venue_name']?.toString(),
        renterName: json['renter_name']?.toString(),
        eventEndsAt: json['event_ends_at']?.toString(),
        eligibleAt: json['eligible_at']?.toString(),
        isDue: json['is_due'] as bool?,
        amountPaise: (json['amount_paise'] as num? ?? 0).toInt(),
        status: (json['status']?.toString() ?? ''),
        releasedAmountPaise: (json['released_amount_paise'] as num? ?? 0).toInt(),
        deductions: ((json['deductions'] as List?)?.map((e) => (e as Map).cast<String, dynamic>()).toList() ?? <Map<String, dynamic>>[]),
        releasedBy: json['released_by']?.toString(),
        releasedAt: json['released_at']?.toString(),
        refundId: json['refund_id']?.toString(),
        createdAt: (json['created_at']?.toString() ?? ''),
      );

  final String id;
  final String bookingId;
  final String? bookingReference;
  final String? venueName;
  final String? renterName;
  final String? eventEndsAt;
  final String? eligibleAt;
  final bool? isDue;
  final int amountPaise;
  final String status;
  final int releasedAmountPaise;
  final List<Map<String, dynamic>> deductions;
  final String? releasedBy;
  final String? releasedAt;
  final String? refundId;
  final String createdAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'booking_id': bookingId,
        if (bookingReference != null) 'booking_reference': bookingReference,
        if (venueName != null) 'venue_name': venueName,
        if (renterName != null) 'renter_name': renterName,
        if (eventEndsAt != null) 'event_ends_at': eventEndsAt,
        if (eligibleAt != null) 'eligible_at': eligibleAt,
        if (isDue != null) 'is_due': isDue,
        'amount_paise': amountPaise,
        'status': status,
        'released_amount_paise': releasedAmountPaise,
        'deductions': deductions,
        if (releasedBy != null) 'released_by': releasedBy,
        if (releasedAt != null) 'released_at': releasedAt,
        if (refundId != null) 'refund_id': refundId,
        'created_at': createdAt,
      };
}

class DepositReleaseRequest {
  const DepositReleaseRequest({this.deductions, this.notes});

  factory DepositReleaseRequest.fromJson(Map<String, dynamic> json) => DepositReleaseRequest(
        deductions: (json['deductions'] as List?)?.map((e) => DepositDeductionItem.fromJson((e as Map).cast<String, dynamic>())).toList(),
        notes: json['notes']?.toString(),
      );

  final List<DepositDeductionItem>? deductions;
  final String? notes;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (deductions != null) 'deductions': deductions?.map((e) => e.toJson()).toList(),
        if (notes != null) 'notes': notes,
      };
}

class DevFirebaseTokenRequest {
  const DevFirebaseTokenRequest({required this.provider, required this.identifier});

  factory DevFirebaseTokenRequest.fromJson(Map<String, dynamic> json) => DevFirebaseTokenRequest(
        provider: (json['provider']?.toString() ?? ''),
        identifier: (json['identifier']?.toString() ?? ''),
      );

  final String provider;
  final String identifier;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'provider': provider,
        'identifier': identifier,
      };
}

class DevFirebaseTokenResponse {
  const DevFirebaseTokenResponse({required this.idToken});

  factory DevFirebaseTokenResponse.fromJson(Map<String, dynamic> json) => DevFirebaseTokenResponse(
        idToken: (json['id_token']?.toString() ?? ''),
      );

  final String idToken;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id_token': idToken,
      };
}

class DeviceRead {
  const DeviceRead({required this.token, required this.platform, this.deviceName, required this.registeredAt});

  factory DeviceRead.fromJson(Map<String, dynamic> json) => DeviceRead(
        token: (json['token']?.toString() ?? ''),
        platform: (json['platform']?.toString() ?? ''),
        deviceName: json['device_name']?.toString(),
        registeredAt: (json['registered_at']?.toString() ?? ''),
      );

  final String token;
  final String platform;
  final String? deviceName;
  final String registeredAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'token': token,
        'platform': platform,
        if (deviceName != null) 'device_name': deviceName,
        'registered_at': registeredAt,
      };
}

class DeviceRegisterRequest {
  const DeviceRegisterRequest({required this.token, required this.platform, this.deviceName});

  factory DeviceRegisterRequest.fromJson(Map<String, dynamic> json) => DeviceRegisterRequest(
        token: (json['token']?.toString() ?? ''),
        platform: (json['platform']?.toString() ?? ''),
        deviceName: json['device_name']?.toString(),
      );

  final String token;
  final String platform;
  final String? deviceName;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'token': token,
        'platform': platform,
        if (deviceName != null) 'device_name': deviceName,
      };
}

class DropdownFormField {
  const DropdownFormField({required this.key, required this.label, this.help, this.requiredValue, this.order, this.section, this.visibleIf, this.mapsTo, required this.options, this.typeValue, this.defaultValue});

  factory DropdownFormField.fromJson(Map<String, dynamic> json) => DropdownFormField(
        key: (json['key']?.toString() ?? ''),
        label: (json['label']?.toString() ?? ''),
        help: json['help']?.toString(),
        requiredValue: json['required'] as bool?,
        order: (json['order'] as num?)?.toInt(),
        section: json['section']?.toString(),
        visibleIf: json['visible_if'] is Map ? VisibleIfCondition.fromJson((json['visible_if'] as Map).cast<String, dynamic>()) : null,
        mapsTo: json['maps_to']?.toString(),
        options: ((json['options'] as List?)?.map((e) => FormFieldOption.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <FormFieldOption>[]),
        typeValue: json['type']?.toString(),
        defaultValue: json['default']?.toString(),
      );

  final String key;
  final String label;
  final String? help;
  final bool? requiredValue;
  final int? order;
  final String? section;
  final VisibleIfCondition? visibleIf;
  final String? mapsTo;
  final List<FormFieldOption> options;
  final String? typeValue;
  final String? defaultValue;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'key': key,
        'label': label,
        if (help != null) 'help': help,
        if (requiredValue != null) 'required': requiredValue,
        if (order != null) 'order': order,
        if (section != null) 'section': section,
        if (visibleIf != null) 'visible_if': visibleIf?.toJson(),
        if (mapsTo != null) 'maps_to': mapsTo,
        'options': options.map((e) => e.toJson()).toList(),
        if (typeValue != null) 'type': typeValue,
        if (defaultValue != null) 'default': defaultValue,
      };
}

class EmailOtpRequest {
  const EmailOtpRequest({required this.email});

  factory EmailOtpRequest.fromJson(Map<String, dynamic> json) => EmailOtpRequest(
        email: (json['email']?.toString() ?? ''),
      );

  final String email;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'email': email,
      };
}

class EmailOtpVerifyRequest {
  const EmailOtpVerifyRequest({required this.email, required this.code, this.name, this.renterType});

  factory EmailOtpVerifyRequest.fromJson(Map<String, dynamic> json) => EmailOtpVerifyRequest(
        email: (json['email']?.toString() ?? ''),
        code: (json['code']?.toString() ?? ''),
        name: json['name']?.toString(),
        renterType: (json['renter_type'] as Map?)?.cast<String, dynamic>(),
      );

  final String email;
  final String code;
  final String? name;
  final Map<String, dynamic>? renterType;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'email': email,
        'code': code,
        if (name != null) 'name': name,
        if (renterType != null) 'renter_type': renterType,
      };
}

class ErrorResponse {
  const ErrorResponse({required this.code, required this.message, required this.details});

  factory ErrorResponse.fromJson(Map<String, dynamic> json) => ErrorResponse(
        code: (json['code']?.toString() ?? ''),
        message: (json['message']?.toString() ?? ''),
        details: ((json['details'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
      );

  final String code;
  final String message;
  final Map<String, dynamic> details;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'code': code,
        'message': message,
        'details': details,
      };
}

class EscalationConditionSchema {
  const EscalationConditionSchema({required this.field, required this.op, this.value});

  factory EscalationConditionSchema.fromJson(Map<String, dynamic> json) => EscalationConditionSchema(
        field: ((json['field'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        op: ((json['op'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        value: json['value'],
      );

  final Map<String, dynamic> field;
  final Map<String, dynamic> op;
  final dynamic value;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'field': field,
        'op': op,
        'value': value,
      };
}

class EscalationEffectSchema {
  const EscalationEffectSchema({this.requiresRole, this.blockAdminOnly, this.forcePolicyId});

  factory EscalationEffectSchema.fromJson(Map<String, dynamic> json) => EscalationEffectSchema(
        requiresRole: json['requires_role']?.toString(),
        blockAdminOnly: json['block_admin_only'] as bool?,
        forcePolicyId: json['force_policy_id']?.toString(),
      );

  final String? requiresRole;
  final bool? blockAdminOnly;
  final String? forcePolicyId;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (requiresRole != null) 'requires_role': requiresRole,
        if (blockAdminOnly != null) 'block_admin_only': blockAdminOnly,
        if (forcePolicyId != null) 'force_policy_id': forcePolicyId,
      };
}

class EscalationMatchRead {
  const EscalationMatchRead({required this.ruleId, required this.ruleName, required this.priority, required this.effect, required this.explanation});

  factory EscalationMatchRead.fromJson(Map<String, dynamic> json) => EscalationMatchRead(
        ruleId: (json['rule_id']?.toString() ?? ''),
        ruleName: (json['rule_name']?.toString() ?? ''),
        priority: (json['priority'] as num? ?? 0).toInt(),
        effect: ((json['effect'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        explanation: (json['explanation']?.toString() ?? ''),
      );

  final String ruleId;
  final String ruleName;
  final int priority;
  final Map<String, dynamic> effect;
  final String explanation;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'rule_id': ruleId,
        'rule_name': ruleName,
        'priority': priority,
        'effect': effect,
        'explanation': explanation,
      };
}

class EscalationRuleCreate {
  const EscalationRuleCreate({required this.name, this.match, required this.conditions, this.effect, this.priority, this.isActive});

  factory EscalationRuleCreate.fromJson(Map<String, dynamic> json) => EscalationRuleCreate(
        name: (json['name']?.toString() ?? ''),
        match: (json['match'] as Map?)?.cast<String, dynamic>(),
        conditions: ((json['conditions'] as List?)?.map((e) => EscalationConditionSchema.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <EscalationConditionSchema>[]),
        effect: json['effect'] is Map ? EscalationEffectSchema.fromJson((json['effect'] as Map).cast<String, dynamic>()) : null,
        priority: (json['priority'] as num?)?.toInt(),
        isActive: json['is_active'] as bool?,
      );

  final String name;
  final Map<String, dynamic>? match;
  final List<EscalationConditionSchema> conditions;
  final EscalationEffectSchema? effect;
  final int? priority;
  final bool? isActive;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'name': name,
        if (match != null) 'match': match,
        'conditions': conditions.map((e) => e.toJson()).toList(),
        if (effect != null) 'effect': effect?.toJson(),
        if (priority != null) 'priority': priority,
        if (isActive != null) 'is_active': isActive,
      };
}

class EscalationRuleRead {
  const EscalationRuleRead({required this.id, required this.name, required this.match, required this.conditions, required this.effect, required this.priority, required this.isActive, required this.version, required this.summary, required this.createdAt, required this.updatedAt});

  factory EscalationRuleRead.fromJson(Map<String, dynamic> json) => EscalationRuleRead(
        id: (json['id']?.toString() ?? ''),
        name: (json['name']?.toString() ?? ''),
        match: (json['match']?.toString() ?? ''),
        conditions: ((json['conditions'] as List?)?.map((e) => (e as Map).cast<String, dynamic>()).toList() ?? <Map<String, dynamic>>[]),
        effect: ((json['effect'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        priority: (json['priority'] as num? ?? 0).toInt(),
        isActive: (json['is_active'] as bool? ?? false),
        version: (json['version'] as num? ?? 0).toInt(),
        summary: (json['summary']?.toString() ?? ''),
        createdAt: (json['created_at']?.toString() ?? ''),
        updatedAt: (json['updated_at']?.toString() ?? ''),
      );

  final String id;
  final String name;
  final String match;
  final List<Map<String, dynamic>> conditions;
  final Map<String, dynamic> effect;
  final int priority;
  final bool isActive;
  final int version;
  final String summary;
  final String createdAt;
  final String updatedAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'match': match,
        'conditions': conditions,
        'effect': effect,
        'priority': priority,
        'is_active': isActive,
        'version': version,
        'summary': summary,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };
}

class EscalationRuleUpdate {
  const EscalationRuleUpdate({this.name, this.match, this.conditions, this.effect, this.priority, this.isActive});

  factory EscalationRuleUpdate.fromJson(Map<String, dynamic> json) => EscalationRuleUpdate(
        name: json['name']?.toString(),
        match: (json['match'] as Map?)?.cast<String, dynamic>(),
        conditions: (json['conditions'] as List?)?.map((e) => EscalationConditionSchema.fromJson((e as Map).cast<String, dynamic>())).toList(),
        effect: json['effect'] is Map ? EscalationEffectSchema.fromJson((json['effect'] as Map).cast<String, dynamic>()) : null,
        priority: (json['priority'] as num?)?.toInt(),
        isActive: json['is_active'] as bool?,
      );

  final String? name;
  final Map<String, dynamic>? match;
  final List<EscalationConditionSchema>? conditions;
  final EscalationEffectSchema? effect;
  final int? priority;
  final bool? isActive;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (name != null) 'name': name,
        if (match != null) 'match': match,
        if (conditions != null) 'conditions': conditions?.map((e) => e.toJson()).toList(),
        if (effect != null) 'effect': effect?.toJson(),
        if (priority != null) 'priority': priority,
        if (isActive != null) 'is_active': isActive,
      };
}

class EscalationTestRequest {
  const EscalationTestRequest({this.venueId, this.venueTags, this.renterType, this.attendees, this.startsAt, this.endsAt, this.durationHours, this.durationDays, this.totalPaise, this.addonsTotalPaise, this.daysAhead, this.isWeekend, this.eventType, this.basePolicyId});

  factory EscalationTestRequest.fromJson(Map<String, dynamic> json) => EscalationTestRequest(
        venueId: json['venue_id']?.toString(),
        venueTags: (json['venue_tags'] as List?)?.map((e) => e.toString()).toList(),
        renterType: json['renter_type']?.toString(),
        attendees: (json['attendees'] as num?)?.toInt(),
        startsAt: json['starts_at']?.toString(),
        endsAt: json['ends_at']?.toString(),
        durationHours: (json['duration_hours'] as num?)?.toDouble(),
        durationDays: (json['duration_days'] as num?)?.toDouble(),
        totalPaise: (json['total_paise'] as num?)?.toInt(),
        addonsTotalPaise: (json['addons_total_paise'] as num?)?.toInt(),
        daysAhead: (json['days_ahead'] as num?)?.toDouble(),
        isWeekend: json['is_weekend'] as bool?,
        eventType: json['event_type']?.toString(),
        basePolicyId: json['base_policy_id']?.toString(),
      );

  final String? venueId;
  final List<String>? venueTags;
  final String? renterType;
  final int? attendees;
  final String? startsAt;
  final String? endsAt;
  final double? durationHours;
  final double? durationDays;
  final int? totalPaise;
  final int? addonsTotalPaise;
  final double? daysAhead;
  final bool? isWeekend;
  final String? eventType;
  final String? basePolicyId;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (venueId != null) 'venue_id': venueId,
        if (venueTags != null) 'venue_tags': venueTags,
        if (renterType != null) 'renter_type': renterType,
        if (attendees != null) 'attendees': attendees,
        if (startsAt != null) 'starts_at': startsAt,
        if (endsAt != null) 'ends_at': endsAt,
        if (durationHours != null) 'duration_hours': durationHours,
        if (durationDays != null) 'duration_days': durationDays,
        if (totalPaise != null) 'total_paise': totalPaise,
        if (addonsTotalPaise != null) 'addons_total_paise': addonsTotalPaise,
        if (daysAhead != null) 'days_ahead': daysAhead,
        if (isWeekend != null) 'is_weekend': isWeekend,
        if (eventType != null) 'event_type': eventType,
        if (basePolicyId != null) 'base_policy_id': basePolicyId,
      };
}

class EscalationTestResponse {
  const EscalationTestResponse({required this.needsPrincipal, required this.blockAdminOnly, this.forcedPolicyId, this.resultingPolicyId, this.resultingPolicyName, required this.matchedRules, required this.plainLanguageOutcome});

  factory EscalationTestResponse.fromJson(Map<String, dynamic> json) => EscalationTestResponse(
        needsPrincipal: (json['needs_principal'] as bool? ?? false),
        blockAdminOnly: (json['block_admin_only'] as bool? ?? false),
        forcedPolicyId: json['forced_policy_id']?.toString(),
        resultingPolicyId: json['resulting_policy_id']?.toString(),
        resultingPolicyName: json['resulting_policy_name']?.toString(),
        matchedRules: ((json['matched_rules'] as List?)?.map((e) => EscalationMatchRead.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <EscalationMatchRead>[]),
        plainLanguageOutcome: (json['plain_language_outcome']?.toString() ?? ''),
      );

  final bool needsPrincipal;
  final bool blockAdminOnly;
  final String? forcedPolicyId;
  final String? resultingPolicyId;
  final String? resultingPolicyName;
  final List<EscalationMatchRead> matchedRules;
  final String plainLanguageOutcome;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'needs_principal': needsPrincipal,
        'block_admin_only': blockAdminOnly,
        if (forcedPolicyId != null) 'forced_policy_id': forcedPolicyId,
        if (resultingPolicyId != null) 'resulting_policy_id': resultingPolicyId,
        if (resultingPolicyName != null) 'resulting_policy_name': resultingPolicyName,
        'matched_rules': matchedRules.map((e) => e.toJson()).toList(),
        'plain_language_outcome': plainLanguageOutcome,
      };
}

class ExportJobAcceptedResponse {
  const ExportJobAcceptedResponse({required this.jobId, required this.status, required this.format, required this.pollUrl});

  factory ExportJobAcceptedResponse.fromJson(Map<String, dynamic> json) => ExportJobAcceptedResponse(
        jobId: (json['job_id']?.toString() ?? ''),
        status: (json['status']?.toString() ?? ''),
        format: ((json['format'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        pollUrl: (json['poll_url']?.toString() ?? ''),
      );

  final String jobId;
  final String status;
  final Map<String, dynamic> format;
  final String pollUrl;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'job_id': jobId,
        'status': status,
        'format': format,
        'poll_url': pollUrl,
      };
}

class ExportJobStatusResponse {
  const ExportJobStatusResponse({required this.jobId, required this.reportType, required this.format, required this.status, this.filename, this.downloadUrl, this.error, required this.createdAt, this.completedAt});

  factory ExportJobStatusResponse.fromJson(Map<String, dynamic> json) => ExportJobStatusResponse(
        jobId: (json['job_id']?.toString() ?? ''),
        reportType: (json['report_type']?.toString() ?? ''),
        format: ((json['format'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        status: (json['status']?.toString() ?? ''),
        filename: json['filename']?.toString(),
        downloadUrl: json['download_url']?.toString(),
        error: json['error']?.toString(),
        createdAt: (json['created_at']?.toString() ?? ''),
        completedAt: json['completed_at']?.toString(),
      );

  final String jobId;
  final String reportType;
  final Map<String, dynamic> format;
  final String status;
  final String? filename;
  final String? downloadUrl;
  final String? error;
  final String createdAt;
  final String? completedAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'job_id': jobId,
        'report_type': reportType,
        'format': format,
        'status': status,
        if (filename != null) 'filename': filename,
        if (downloadUrl != null) 'download_url': downloadUrl,
        if (error != null) 'error': error,
        'created_at': createdAt,
        if (completedAt != null) 'completed_at': completedAt,
      };
}

class FacilityAssignRequest {
  const FacilityAssignRequest({required this.venueIds, this.notes});

  factory FacilityAssignRequest.fromJson(Map<String, dynamic> json) => FacilityAssignRequest(
        venueIds: ((json['venue_ids'] as List?)?.map((e) => e.toString()).toList() ?? <String>[]),
        notes: json['notes']?.toString(),
      );

  final List<String> venueIds;
  final String? notes;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'venue_ids': venueIds,
        if (notes != null) 'notes': notes,
      };
}

class FacilityCreate {
  const FacilityCreate({this.slug, required this.name, required this.icon, this.description, this.sortOrder});

  factory FacilityCreate.fromJson(Map<String, dynamic> json) => FacilityCreate(
        slug: json['slug']?.toString(),
        name: (json['name']?.toString() ?? ''),
        icon: (json['icon']?.toString() ?? ''),
        description: json['description']?.toString(),
        sortOrder: (json['sort_order'] as num?)?.toInt(),
      );

  final String? slug;
  final String name;
  final String icon;
  final String? description;
  final int? sortOrder;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (slug != null) 'slug': slug,
        'name': name,
        'icon': icon,
        if (description != null) 'description': description,
        if (sortOrder != null) 'sort_order': sortOrder,
      };
}

class FacilityRead {
  const FacilityRead({required this.id, required this.slug, required this.name, required this.icon, this.description, required this.sortOrder, this.archivedAt, required this.createdAt, required this.updatedAt});

  factory FacilityRead.fromJson(Map<String, dynamic> json) => FacilityRead(
        id: (json['id']?.toString() ?? ''),
        slug: (json['slug']?.toString() ?? ''),
        name: (json['name']?.toString() ?? ''),
        icon: (json['icon']?.toString() ?? ''),
        description: json['description']?.toString(),
        sortOrder: (json['sort_order'] as num? ?? 0).toInt(),
        archivedAt: json['archived_at']?.toString(),
        createdAt: (json['created_at']?.toString() ?? ''),
        updatedAt: (json['updated_at']?.toString() ?? ''),
      );

  final String id;
  final String slug;
  final String name;
  final String icon;
  final String? description;
  final int sortOrder;
  final String? archivedAt;
  final String createdAt;
  final String updatedAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'slug': slug,
        'name': name,
        'icon': icon,
        if (description != null) 'description': description,
        'sort_order': sortOrder,
        if (archivedAt != null) 'archived_at': archivedAt,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };
}

class FacilityUpdate {
  const FacilityUpdate({this.slug, this.name, this.icon, this.description, this.sortOrder});

  factory FacilityUpdate.fromJson(Map<String, dynamic> json) => FacilityUpdate(
        slug: json['slug']?.toString(),
        name: json['name']?.toString(),
        icon: json['icon']?.toString(),
        description: json['description']?.toString(),
        sortOrder: (json['sort_order'] as num?)?.toInt(),
      );

  final String? slug;
  final String? name;
  final String? icon;
  final String? description;
  final int? sortOrder;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (slug != null) 'slug': slug,
        if (name != null) 'name': name,
        if (icon != null) 'icon': icon,
        if (description != null) 'description': description,
        if (sortOrder != null) 'sort_order': sortOrder,
      };
}

class FieldDiff {
  const FieldDiff({required this.field, required this.changeType, this.before, this.after});

  factory FieldDiff.fromJson(Map<String, dynamic> json) => FieldDiff(
        field: (json['field']?.toString() ?? ''),
        changeType: (json['change_type']?.toString() ?? ''),
        before: json['before'],
        after: json['after'],
      );

  final String field;
  final String changeType;
  final dynamic before;
  final dynamic after;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'field': field,
        'change_type': changeType,
        'before': before,
        'after': after,
      };
}

class FirebaseAuthRequest {
  const FirebaseAuthRequest({required this.idToken, this.renterType, this.name});

  factory FirebaseAuthRequest.fromJson(Map<String, dynamic> json) => FirebaseAuthRequest(
        idToken: (json['id_token']?.toString() ?? ''),
        renterType: (json['renter_type'] as Map?)?.cast<String, dynamic>(),
        name: json['name']?.toString(),
      );

  final String idToken;
  final Map<String, dynamic>? renterType;
  final String? name;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id_token': idToken,
        if (renterType != null) 'renter_type': renterType,
        if (name != null) 'name': name,
      };
}

class FormDefinitionRead {
  const FormDefinitionRead({required this.key, required this.version, required this.status, required this.schema, this.publishedAt});

  factory FormDefinitionRead.fromJson(Map<String, dynamic> json) => FormDefinitionRead(
        key: ((json['key'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        version: (json['version'] as num? ?? 0).toInt(),
        status: (json['status']?.toString() ?? ''),
        schema: ((json['schema'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        publishedAt: json['published_at']?.toString(),
      );

  final Map<String, dynamic> key;
  final int version;
  final String status;
  final Map<String, dynamic> schema;
  final String? publishedAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'key': key,
        'version': version,
        'status': status,
        'schema': schema,
        if (publishedAt != null) 'published_at': publishedAt,
      };
}

class FormDraftRequest {
  const FormDraftRequest({required this.schema});

  factory FormDraftRequest.fromJson(Map<String, dynamic> json) => FormDraftRequest(
        schema: FormSchemaDocument.fromJson((json['schema'] as Map? ?? const <String, dynamic>{}).cast<String, dynamic>()),
      );

  final FormSchemaDocument schema;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'schema': schema.toJson(),
      };
}

class FormFieldOption {
  const FormFieldOption({required this.value, required this.label, this.icon});

  factory FormFieldOption.fromJson(Map<String, dynamic> json) => FormFieldOption(
        value: (json['value']?.toString() ?? ''),
        label: (json['label']?.toString() ?? ''),
        icon: json['icon']?.toString(),
      );

  final String value;
  final String label;
  final String? icon;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'value': value,
        'label': label,
        if (icon != null) 'icon': icon,
      };
}

class FormPreviewResponse {
  const FormPreviewResponse({required this.key, required this.publishedVersion, required this.hasPendingDraft, required this.preview, required this.diffSummary, required this.confirmationToken});

  factory FormPreviewResponse.fromJson(Map<String, dynamic> json) => FormPreviewResponse(
        key: ((json['key'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        publishedVersion: (json['published_version'] as num? ?? 0).toInt(),
        hasPendingDraft: (json['has_pending_draft'] as bool? ?? false),
        preview: FormDefinitionRead.fromJson((json['preview'] as Map? ?? const <String, dynamic>{}).cast<String, dynamic>()),
        diffSummary: ((json['diff_summary'] as List?)?.map((e) => FieldDiff.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <FieldDiff>[]),
        confirmationToken: (json['confirmation_token']?.toString() ?? ''),
      );

  final Map<String, dynamic> key;
  final int publishedVersion;
  final bool hasPendingDraft;
  final FormDefinitionRead preview;
  final List<FieldDiff> diffSummary;
  final String confirmationToken;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'key': key,
        'published_version': publishedVersion,
        'has_pending_draft': hasPendingDraft,
        'preview': preview.toJson(),
        'diff_summary': diffSummary.map((e) => e.toJson()).toList(),
        'confirmation_token': confirmationToken,
      };
}

class FormPublishRequest {
  const FormPublishRequest({required this.confirmationToken, this.changeNote});

  factory FormPublishRequest.fromJson(Map<String, dynamic> json) => FormPublishRequest(
        confirmationToken: (json['confirmation_token']?.toString() ?? ''),
        changeNote: json['change_note']?.toString(),
      );

  final String confirmationToken;
  final String? changeNote;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'confirmation_token': confirmationToken,
        if (changeNote != null) 'change_note': changeNote,
      };
}

class FormSchemaDocument {
  const FormSchemaDocument({required this.title, this.description, this.sections, required this.fields});

  factory FormSchemaDocument.fromJson(Map<String, dynamic> json) => FormSchemaDocument(
        title: (json['title']?.toString() ?? ''),
        description: json['description']?.toString(),
        sections: (json['sections'] as List?)?.map((e) => FormSectionSchema.fromJson((e as Map).cast<String, dynamic>())).toList(),
        fields: ((json['fields'] as List?)?.map((e) => e).toList() ?? <dynamic>[]),
      );

  final String title;
  final String? description;
  final List<FormSectionSchema>? sections;
  final List<dynamic> fields;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'title': title,
        if (description != null) 'description': description,
        if (sections != null) 'sections': sections?.map((e) => e.toJson()).toList(),
        'fields': fields,
      };
}

class FormSectionSchema {
  const FormSectionSchema({required this.key, required this.title, this.description, this.order});

  factory FormSectionSchema.fromJson(Map<String, dynamic> json) => FormSectionSchema(
        key: (json['key']?.toString() ?? ''),
        title: (json['title']?.toString() ?? ''),
        description: json['description']?.toString(),
        order: (json['order'] as num?)?.toInt(),
      );

  final String key;
  final String title;
  final String? description;
  final int? order;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'key': key,
        'title': title,
        if (description != null) 'description': description,
        if (order != null) 'order': order,
      };
}

class FormVersionItem {
  const FormVersionItem({required this.version, required this.status, this.changeNote, this.createdBy, required this.createdAt, required this.schema});

  factory FormVersionItem.fromJson(Map<String, dynamic> json) => FormVersionItem(
        version: (json['version'] as num? ?? 0).toInt(),
        status: (json['status']?.toString() ?? ''),
        changeNote: json['change_note']?.toString(),
        createdBy: json['created_by']?.toString(),
        createdAt: (json['created_at']?.toString() ?? ''),
        schema: ((json['schema'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
      );

  final int version;
  final String status;
  final String? changeNote;
  final String? createdBy;
  final String createdAt;
  final Map<String, dynamic> schema;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'version': version,
        'status': status,
        if (changeNote != null) 'change_note': changeNote,
        if (createdBy != null) 'created_by': createdBy,
        'created_at': createdAt,
        'schema': schema,
      };
}

class GenericMediaCompleteRequest {
  const GenericMediaCompleteRequest({required this.storageKey, this.purpose, this.altText});

  factory GenericMediaCompleteRequest.fromJson(Map<String, dynamic> json) => GenericMediaCompleteRequest(
        storageKey: (json['storage_key']?.toString() ?? ''),
        purpose: json['purpose']?.toString(),
        altText: json['alt_text']?.toString(),
      );

  final String storageKey;
  final String? purpose;
  final String? altText;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'storage_key': storageKey,
        if (purpose != null) 'purpose': purpose,
        if (altText != null) 'alt_text': altText,
      };
}

class GenericMediaCompleteResponse {
  const GenericMediaCompleteResponse({required this.storageKey, required this.purpose, required this.width, required this.height, required this.sizeBytes, required this.mime, required this.blurhash, required this.dominantColor, required this.urlVariants});

  factory GenericMediaCompleteResponse.fromJson(Map<String, dynamic> json) => GenericMediaCompleteResponse(
        storageKey: (json['storage_key']?.toString() ?? ''),
        purpose: (json['purpose']?.toString() ?? ''),
        width: (json['width'] as num? ?? 0).toInt(),
        height: (json['height'] as num? ?? 0).toInt(),
        sizeBytes: (json['size_bytes'] as num? ?? 0).toInt(),
        mime: (json['mime']?.toString() ?? ''),
        blurhash: (json['blurhash']?.toString() ?? ''),
        dominantColor: (json['dominant_color']?.toString() ?? ''),
        urlVariants: ((json['url_variants'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
      );

  final String storageKey;
  final String purpose;
  final int width;
  final int height;
  final int sizeBytes;
  final String mime;
  final String blurhash;
  final String dominantColor;
  final Map<String, dynamic> urlVariants;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'storage_key': storageKey,
        'purpose': purpose,
        'width': width,
        'height': height,
        'size_bytes': sizeBytes,
        'mime': mime,
        'blurhash': blurhash,
        'dominant_color': dominantColor,
        'url_variants': urlVariants,
      };
}

class HTTPValidationError {
  const HTTPValidationError({this.detail});

  factory HTTPValidationError.fromJson(Map<String, dynamic> json) => HTTPValidationError(
        detail: (json['detail'] as List?)?.map((e) => ValidationError.fromJson((e as Map).cast<String, dynamic>())).toList(),
      );

  final List<ValidationError>? detail;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (detail != null) 'detail': detail?.map((e) => e.toJson()).toList(),
      };
}

class HoldCreateRequest {
  const HoldCreateRequest({required this.venueId, required this.startsAt, required this.endsAt});

  factory HoldCreateRequest.fromJson(Map<String, dynamic> json) => HoldCreateRequest(
        venueId: (json['venue_id']?.toString() ?? ''),
        startsAt: (json['starts_at']?.toString() ?? ''),
        endsAt: (json['ends_at']?.toString() ?? ''),
      );

  final String venueId;
  final String startsAt;
  final String endsAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'venue_id': venueId,
        'starts_at': startsAt,
        'ends_at': endsAt,
      };
}

class HoldRead {
  const HoldRead({required this.holdId, required this.venueId, required this.userId, required this.startsAt, required this.endsAt, required this.bufferMinutes, required this.expiresAt});

  factory HoldRead.fromJson(Map<String, dynamic> json) => HoldRead(
        holdId: (json['hold_id']?.toString() ?? ''),
        venueId: (json['venue_id']?.toString() ?? ''),
        userId: (json['user_id']?.toString() ?? ''),
        startsAt: (json['starts_at']?.toString() ?? ''),
        endsAt: (json['ends_at']?.toString() ?? ''),
        bufferMinutes: (json['buffer_minutes'] as num? ?? 0).toInt(),
        expiresAt: (json['expires_at']?.toString() ?? ''),
      );

  final String holdId;
  final String venueId;
  final String userId;
  final String startsAt;
  final String endsAt;
  final int bufferMinutes;
  final String expiresAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'hold_id': holdId,
        'venue_id': venueId,
        'user_id': userId,
        'starts_at': startsAt,
        'ends_at': endsAt,
        'buffer_minutes': bufferMinutes,
        'expires_at': expiresAt,
      };
}

class HourlySlotRead {
  const HourlySlotRead({required this.startsAt, required this.endsAt, required this.status});

  factory HourlySlotRead.fromJson(Map<String, dynamic> json) => HourlySlotRead(
        startsAt: (json['starts_at']?.toString() ?? ''),
        endsAt: (json['ends_at']?.toString() ?? ''),
        status: (json['status']?.toString() ?? ''),
      );

  final String startsAt;
  final String endsAt;
  final String status;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'starts_at': startsAt,
        'ends_at': endsAt,
        'status': status,
      };
}

class ImageUploadFormField {
  const ImageUploadFormField({required this.key, required this.label, this.help, this.requiredValue, this.order, this.section, this.visibleIf, this.mapsTo, this.typeValue, this.maxFiles, this.acceptedMime});

  factory ImageUploadFormField.fromJson(Map<String, dynamic> json) => ImageUploadFormField(
        key: (json['key']?.toString() ?? ''),
        label: (json['label']?.toString() ?? ''),
        help: json['help']?.toString(),
        requiredValue: json['required'] as bool?,
        order: (json['order'] as num?)?.toInt(),
        section: json['section']?.toString(),
        visibleIf: json['visible_if'] is Map ? VisibleIfCondition.fromJson((json['visible_if'] as Map).cast<String, dynamic>()) : null,
        mapsTo: json['maps_to']?.toString(),
        typeValue: json['type']?.toString(),
        maxFiles: (json['max_files'] as num?)?.toInt(),
        acceptedMime: (json['accepted_mime'] as List?)?.map((e) => e.toString()).toList(),
      );

  final String key;
  final String label;
  final String? help;
  final bool? requiredValue;
  final int? order;
  final String? section;
  final VisibleIfCondition? visibleIf;
  final String? mapsTo;
  final String? typeValue;
  final int? maxFiles;
  final List<String>? acceptedMime;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'key': key,
        'label': label,
        if (help != null) 'help': help,
        if (requiredValue != null) 'required': requiredValue,
        if (order != null) 'order': order,
        if (section != null) 'section': section,
        if (visibleIf != null) 'visible_if': visibleIf?.toJson(),
        if (mapsTo != null) 'maps_to': mapsTo,
        if (typeValue != null) 'type': typeValue,
        if (maxFiles != null) 'max_files': maxFiles,
        if (acceptedMime != null) 'accepted_mime': acceptedMime,
      };
}

class InternalBookingCreateRequest {
  const InternalBookingCreateRequest({required this.venueId, required this.startsAt, required this.endsAt, required this.title, this.attendees, this.eventDetails, this.internalNotes});

  factory InternalBookingCreateRequest.fromJson(Map<String, dynamic> json) => InternalBookingCreateRequest(
        venueId: (json['venue_id']?.toString() ?? ''),
        startsAt: (json['starts_at']?.toString() ?? ''),
        endsAt: (json['ends_at']?.toString() ?? ''),
        title: (json['title']?.toString() ?? ''),
        attendees: (json['attendees'] as num?)?.toInt(),
        eventDetails: (json['event_details'] as Map?)?.cast<String, dynamic>(),
        internalNotes: json['internal_notes']?.toString(),
      );

  final String venueId;
  final String startsAt;
  final String endsAt;
  final String title;
  final int? attendees;
  final Map<String, dynamic>? eventDetails;
  final String? internalNotes;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'venue_id': venueId,
        'starts_at': startsAt,
        'ends_at': endsAt,
        'title': title,
        if (attendees != null) 'attendees': attendees,
        if (eventDetails != null) 'event_details': eventDetails,
        if (internalNotes != null) 'internal_notes': internalNotes,
      };
}

class InvoiceRead {
  const InvoiceRead({required this.id, required this.number, required this.bookingId, this.paymentId, this.refundId, required this.kind, required this.templateVersion, required this.totals, required this.issuedAt, this.pdfUrl, this.verificationUrl, required this.dataSnapshot});

  factory InvoiceRead.fromJson(Map<String, dynamic> json) => InvoiceRead(
        id: (json['id']?.toString() ?? ''),
        number: (json['number']?.toString() ?? ''),
        bookingId: (json['booking_id']?.toString() ?? ''),
        paymentId: json['payment_id']?.toString(),
        refundId: json['refund_id']?.toString(),
        kind: (json['kind']?.toString() ?? ''),
        templateVersion: (json['template_version'] as num? ?? 0).toInt(),
        totals: ((json['totals'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        issuedAt: (json['issued_at']?.toString() ?? ''),
        pdfUrl: json['pdf_url']?.toString(),
        verificationUrl: json['verification_url']?.toString(),
        dataSnapshot: ((json['data_snapshot'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
      );

  final String id;
  final String number;
  final String bookingId;
  final String? paymentId;
  final String? refundId;
  final String kind;
  final int templateVersion;
  final Map<String, dynamic> totals;
  final String issuedAt;
  final String? pdfUrl;
  final String? verificationUrl;
  final Map<String, dynamic> dataSnapshot;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'number': number,
        'booking_id': bookingId,
        if (paymentId != null) 'payment_id': paymentId,
        if (refundId != null) 'refund_id': refundId,
        'kind': kind,
        'template_version': templateVersion,
        'totals': totals,
        'issued_at': issuedAt,
        if (pdfUrl != null) 'pdf_url': pdfUrl,
        if (verificationUrl != null) 'verification_url': verificationUrl,
        'data_snapshot': dataSnapshot,
      };
}

class InvoiceReissueRequest {
  const InvoiceReissueRequest({required this.reason, this.billToOverride});

  factory InvoiceReissueRequest.fromJson(Map<String, dynamic> json) => InvoiceReissueRequest(
        reason: (json['reason']?.toString() ?? ''),
        billToOverride: json['bill_to_override'] is Map ? BillToOverride.fromJson((json['bill_to_override'] as Map).cast<String, dynamic>()) : null,
      );

  final String reason;
  final BillToOverride? billToOverride;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'reason': reason,
        if (billToOverride != null) 'bill_to_override': billToOverride?.toJson(),
      };
}

class InvoiceSummaryRead {
  const InvoiceSummaryRead({required this.id, required this.number, required this.bookingId, this.paymentId, this.refundId, required this.kind, required this.templateVersion, required this.totals, required this.issuedAt});

  factory InvoiceSummaryRead.fromJson(Map<String, dynamic> json) => InvoiceSummaryRead(
        id: (json['id']?.toString() ?? ''),
        number: (json['number']?.toString() ?? ''),
        bookingId: (json['booking_id']?.toString() ?? ''),
        paymentId: json['payment_id']?.toString(),
        refundId: json['refund_id']?.toString(),
        kind: (json['kind']?.toString() ?? ''),
        templateVersion: (json['template_version'] as num? ?? 0).toInt(),
        totals: ((json['totals'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        issuedAt: (json['issued_at']?.toString() ?? ''),
      );

  final String id;
  final String number;
  final String bookingId;
  final String? paymentId;
  final String? refundId;
  final String kind;
  final int templateVersion;
  final Map<String, dynamic> totals;
  final String issuedAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'number': number,
        'booking_id': bookingId,
        if (paymentId != null) 'payment_id': paymentId,
        if (refundId != null) 'refund_id': refundId,
        'kind': kind,
        'template_version': templateVersion,
        'totals': totals,
        'issued_at': issuedAt,
      };
}

class InvoiceTemplatePreviewRequest {
  const InvoiceTemplatePreviewRequest({required this.definition, this.includePng});

  factory InvoiceTemplatePreviewRequest.fromJson(Map<String, dynamic> json) => InvoiceTemplatePreviewRequest(
        definition: ((json['definition'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        includePng: json['include_png'] as bool?,
      );

  final Map<String, dynamic> definition;
  final bool? includePng;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'definition': definition,
        if (includePng != null) 'include_png': includePng,
      };
}

class InvoiceTemplatePreviewResponse {
  const InvoiceTemplatePreviewResponse({required this.pageCount, required this.pdfBase64, this.pngPage1Base64, this.mimePdf, this.mimePng});

  factory InvoiceTemplatePreviewResponse.fromJson(Map<String, dynamic> json) => InvoiceTemplatePreviewResponse(
        pageCount: (json['page_count'] as num? ?? 0).toInt(),
        pdfBase64: (json['pdf_base64']?.toString() ?? ''),
        pngPage1Base64: json['png_page1_base64']?.toString(),
        mimePdf: json['mime_pdf']?.toString(),
        mimePng: json['mime_png']?.toString(),
      );

  final int pageCount;
  final String pdfBase64;
  final String? pngPage1Base64;
  final String? mimePdf;
  final String? mimePng;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'page_count': pageCount,
        'pdf_base64': pdfBase64,
        if (pngPage1Base64 != null) 'png_page1_base64': pngPage1Base64,
        if (mimePdf != null) 'mime_pdf': mimePdf,
        if (mimePng != null) 'mime_png': mimePng,
      };
}

class InvoiceTemplateRead {
  const InvoiceTemplateRead({required this.id, required this.key, required this.version, required this.status, required this.definition, this.createdBy, this.publishedAt, required this.createdAt, required this.updatedAt});

  factory InvoiceTemplateRead.fromJson(Map<String, dynamic> json) => InvoiceTemplateRead(
        id: (json['id']?.toString() ?? ''),
        key: (json['key']?.toString() ?? ''),
        version: (json['version'] as num? ?? 0).toInt(),
        status: (json['status']?.toString() ?? ''),
        definition: ((json['definition'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        createdBy: json['created_by']?.toString(),
        publishedAt: json['published_at']?.toString(),
        createdAt: (json['created_at']?.toString() ?? ''),
        updatedAt: (json['updated_at']?.toString() ?? ''),
      );

  final String id;
  final String key;
  final int version;
  final String status;
  final Map<String, dynamic> definition;
  final String? createdBy;
  final String? publishedAt;
  final String createdAt;
  final String updatedAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'key': key,
        'version': version,
        'status': status,
        'definition': definition,
        if (createdBy != null) 'created_by': createdBy,
        if (publishedAt != null) 'published_at': publishedAt,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };
}

class InvoiceTemplateSaveDraftRequest {
  const InvoiceTemplateSaveDraftRequest({this.key, required this.definition});

  factory InvoiceTemplateSaveDraftRequest.fromJson(Map<String, dynamic> json) => InvoiceTemplateSaveDraftRequest(
        key: json['key']?.toString(),
        definition: ((json['definition'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
      );

  final String? key;
  final Map<String, dynamic> definition;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (key != null) 'key': key,
        'definition': definition,
      };
}

class InvoiceVerifyResponse {
  const InvoiceVerifyResponse({required this.valid, required this.number, required this.kind, required this.issuedAt, required this.institutionName, required this.bookingReference, required this.totals});

  factory InvoiceVerifyResponse.fromJson(Map<String, dynamic> json) => InvoiceVerifyResponse(
        valid: (json['valid'] as bool? ?? false),
        number: (json['number']?.toString() ?? ''),
        kind: (json['kind']?.toString() ?? ''),
        issuedAt: (json['issued_at']?.toString() ?? ''),
        institutionName: (json['institution_name']?.toString() ?? ''),
        bookingReference: (json['booking_reference']?.toString() ?? ''),
        totals: ((json['totals'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
      );

  final bool valid;
  final String number;
  final String kind;
  final String issuedAt;
  final String institutionName;
  final String bookingReference;
  final Map<String, dynamic> totals;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'valid': valid,
        'number': number,
        'kind': kind,
        'issued_at': issuedAt,
        'institution_name': institutionName,
        'booking_reference': bookingReference,
        'totals': totals,
      };
}

class JobDeadLetterEntry {
  const JobDeadLetterEntry({required this.jobId, required this.jobName, required this.error, required this.attempts, required this.failedAt, this.payload});

  factory JobDeadLetterEntry.fromJson(Map<String, dynamic> json) => JobDeadLetterEntry(
        jobId: (json['job_id']?.toString() ?? ''),
        jobName: (json['job_name']?.toString() ?? ''),
        error: (json['error']?.toString() ?? ''),
        attempts: (json['attempts'] as num? ?? 0).toInt(),
        failedAt: (json['failed_at']?.toString() ?? ''),
        payload: (json['payload'] as Map?)?.cast<String, dynamic>(),
      );

  final String jobId;
  final String jobName;
  final String error;
  final int attempts;
  final String failedAt;
  final Map<String, dynamic>? payload;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'job_id': jobId,
        'job_name': jobName,
        'error': error,
        'attempts': attempts,
        'failed_at': failedAt,
        if (payload != null) 'payload': payload,
      };
}

class KpiTile {
  const KpiTile({required this.key, required this.label, this.value, required this.formatted, this.deltaPercent, this.sparkline});

  factory KpiTile.fromJson(Map<String, dynamic> json) => KpiTile(
        key: (json['key']?.toString() ?? ''),
        label: (json['label']?.toString() ?? ''),
        value: json['value'],
        formatted: (json['formatted']?.toString() ?? ''),
        deltaPercent: (json['delta_percent'] as num?)?.toDouble(),
        sparkline: (json['sparkline'] as List?)?.map((e) => e).toList(),
      );

  final String key;
  final String label;
  final dynamic value;
  final String formatted;
  final double? deltaPercent;
  final List<dynamic>? sparkline;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'key': key,
        'label': label,
        'value': value,
        'formatted': formatted,
        if (deltaPercent != null) 'delta_percent': deltaPercent,
        if (sparkline != null) 'sparkline': sparkline,
      };
}

class LogoutRequest {
  const LogoutRequest({this.refreshToken, this.revokeAll});

  factory LogoutRequest.fromJson(Map<String, dynamic> json) => LogoutRequest(
        refreshToken: json['refresh_token']?.toString(),
        revokeAll: json['revoke_all'] as bool?,
      );

  final String? refreshToken;
  final bool? revokeAll;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (refreshToken != null) 'refresh_token': refreshToken,
        if (revokeAll != null) 'revoke_all': revokeAll,
      };
}

class LongTextFormField {
  const LongTextFormField({required this.key, required this.label, this.help, this.requiredValue, this.order, this.section, this.visibleIf, this.mapsTo, this.typeValue, this.placeholder, this.minLength, this.maxLength, this.defaultValue});

  factory LongTextFormField.fromJson(Map<String, dynamic> json) => LongTextFormField(
        key: (json['key']?.toString() ?? ''),
        label: (json['label']?.toString() ?? ''),
        help: json['help']?.toString(),
        requiredValue: json['required'] as bool?,
        order: (json['order'] as num?)?.toInt(),
        section: json['section']?.toString(),
        visibleIf: json['visible_if'] is Map ? VisibleIfCondition.fromJson((json['visible_if'] as Map).cast<String, dynamic>()) : null,
        mapsTo: json['maps_to']?.toString(),
        typeValue: json['type']?.toString(),
        placeholder: json['placeholder']?.toString(),
        minLength: (json['min_length'] as num?)?.toInt(),
        maxLength: (json['max_length'] as num?)?.toInt(),
        defaultValue: json['default']?.toString(),
      );

  final String key;
  final String label;
  final String? help;
  final bool? requiredValue;
  final int? order;
  final String? section;
  final VisibleIfCondition? visibleIf;
  final String? mapsTo;
  final String? typeValue;
  final String? placeholder;
  final int? minLength;
  final int? maxLength;
  final String? defaultValue;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'key': key,
        'label': label,
        if (help != null) 'help': help,
        if (requiredValue != null) 'required': requiredValue,
        if (order != null) 'order': order,
        if (section != null) 'section': section,
        if (visibleIf != null) 'visible_if': visibleIf?.toJson(),
        if (mapsTo != null) 'maps_to': mapsTo,
        if (typeValue != null) 'type': typeValue,
        if (placeholder != null) 'placeholder': placeholder,
        if (minLength != null) 'min_length': minLength,
        if (maxLength != null) 'max_length': maxLength,
        if (defaultValue != null) 'default': defaultValue,
      };
}

class MePaymentHistoryItem {
  const MePaymentHistoryItem({required this.id, required this.bookingId, required this.provider, this.razorpayOrderId, this.razorpayPaymentId, required this.amountPaise, required this.currency, required this.status, this.method, this.receipt, this.capturedAt, required this.createdAt, this.refunds, required this.bookingReference, required this.venueName, required this.bookingStatus, this.depositStatus, this.depositAmountPaise});

  factory MePaymentHistoryItem.fromJson(Map<String, dynamic> json) => MePaymentHistoryItem(
        id: (json['id']?.toString() ?? ''),
        bookingId: (json['booking_id']?.toString() ?? ''),
        provider: (json['provider']?.toString() ?? ''),
        razorpayOrderId: json['razorpay_order_id']?.toString(),
        razorpayPaymentId: json['razorpay_payment_id']?.toString(),
        amountPaise: (json['amount_paise'] as num? ?? 0).toInt(),
        currency: (json['currency']?.toString() ?? ''),
        status: (json['status']?.toString() ?? ''),
        method: json['method']?.toString(),
        receipt: json['receipt']?.toString(),
        capturedAt: json['captured_at']?.toString(),
        createdAt: (json['created_at']?.toString() ?? ''),
        refunds: (json['refunds'] as List?)?.map((e) => RefundRead.fromJson((e as Map).cast<String, dynamic>())).toList(),
        bookingReference: (json['booking_reference']?.toString() ?? ''),
        venueName: (json['venue_name']?.toString() ?? ''),
        bookingStatus: (json['booking_status']?.toString() ?? ''),
        depositStatus: json['deposit_status']?.toString(),
        depositAmountPaise: (json['deposit_amount_paise'] as num?)?.toInt(),
      );

  final String id;
  final String bookingId;
  final String provider;
  final String? razorpayOrderId;
  final String? razorpayPaymentId;
  final int amountPaise;
  final String currency;
  final String status;
  final String? method;
  final String? receipt;
  final String? capturedAt;
  final String createdAt;
  final List<RefundRead>? refunds;
  final String bookingReference;
  final String venueName;
  final String bookingStatus;
  final String? depositStatus;
  final int? depositAmountPaise;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'booking_id': bookingId,
        'provider': provider,
        if (razorpayOrderId != null) 'razorpay_order_id': razorpayOrderId,
        if (razorpayPaymentId != null) 'razorpay_payment_id': razorpayPaymentId,
        'amount_paise': amountPaise,
        'currency': currency,
        'status': status,
        if (method != null) 'method': method,
        if (receipt != null) 'receipt': receipt,
        if (capturedAt != null) 'captured_at': capturedAt,
        'created_at': createdAt,
        if (refunds != null) 'refunds': refunds?.map((e) => e.toJson()).toList(),
        'booking_reference': bookingReference,
        'venue_name': venueName,
        'booking_status': bookingStatus,
        if (depositStatus != null) 'deposit_status': depositStatus,
        if (depositAmountPaise != null) 'deposit_amount_paise': depositAmountPaise,
      };
}

class MediaPresignRequest {
  const MediaPresignRequest({required this.filename, required this.mime, required this.sizeBytes, this.purpose, this.entityId});

  factory MediaPresignRequest.fromJson(Map<String, dynamic> json) => MediaPresignRequest(
        filename: (json['filename']?.toString() ?? ''),
        mime: (json['mime']?.toString() ?? ''),
        sizeBytes: (json['size_bytes'] as num? ?? 0).toInt(),
        purpose: json['purpose']?.toString(),
        entityId: json['entity_id']?.toString(),
      );

  final String filename;
  final String mime;
  final int sizeBytes;
  final String? purpose;
  final String? entityId;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'filename': filename,
        'mime': mime,
        'size_bytes': sizeBytes,
        if (purpose != null) 'purpose': purpose,
        if (entityId != null) 'entity_id': entityId,
      };
}

class MediaPresignResponse {
  const MediaPresignResponse({required this.uploadUrl, required this.storageKey, required this.bucket, this.publicUrl, this.headers, this.expiresIn});

  factory MediaPresignResponse.fromJson(Map<String, dynamic> json) => MediaPresignResponse(
        uploadUrl: (json['upload_url']?.toString() ?? ''),
        storageKey: (json['storage_key']?.toString() ?? ''),
        bucket: (json['bucket']?.toString() ?? ''),
        publicUrl: json['public_url']?.toString(),
        headers: (json['headers'] as Map?)?.cast<String, dynamic>(),
        expiresIn: (json['expires_in'] as num?)?.toInt(),
      );

  final String uploadUrl;
  final String storageKey;
  final String bucket;
  final String? publicUrl;
  final Map<String, dynamic>? headers;
  final int? expiresIn;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'upload_url': uploadUrl,
        'storage_key': storageKey,
        'bucket': bucket,
        if (publicUrl != null) 'public_url': publicUrl,
        if (headers != null) 'headers': headers,
        if (expiresIn != null) 'expires_in': expiresIn,
      };
}

class MeetingSlotCreate {
  const MeetingSlotCreate({required this.dayOfWeek, required this.startTime, required this.endTime, this.slotMinutes, this.isActive});

  factory MeetingSlotCreate.fromJson(Map<String, dynamic> json) => MeetingSlotCreate(
        dayOfWeek: (json['day_of_week'] as num? ?? 0).toInt(),
        startTime: (json['start_time']?.toString() ?? ''),
        endTime: (json['end_time']?.toString() ?? ''),
        slotMinutes: (json['slot_minutes'] as num?)?.toInt(),
        isActive: json['is_active'] as bool?,
      );

  final int dayOfWeek;
  final String startTime;
  final String endTime;
  final int? slotMinutes;
  final bool? isActive;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'day_of_week': dayOfWeek,
        'start_time': startTime,
        'end_time': endTime,
        if (slotMinutes != null) 'slot_minutes': slotMinutes,
        if (isActive != null) 'is_active': isActive,
      };
}

class MeetingSlotRead {
  const MeetingSlotRead({required this.id, required this.dayOfWeek, required this.startTime, required this.endTime, required this.slotMinutes, required this.isActive, required this.createdAt, required this.updatedAt});

  factory MeetingSlotRead.fromJson(Map<String, dynamic> json) => MeetingSlotRead(
        id: (json['id']?.toString() ?? ''),
        dayOfWeek: (json['day_of_week'] as num? ?? 0).toInt(),
        startTime: (json['start_time']?.toString() ?? ''),
        endTime: (json['end_time']?.toString() ?? ''),
        slotMinutes: (json['slot_minutes'] as num? ?? 0).toInt(),
        isActive: (json['is_active'] as bool? ?? false),
        createdAt: (json['created_at']?.toString() ?? ''),
        updatedAt: (json['updated_at']?.toString() ?? ''),
      );

  final String id;
  final int dayOfWeek;
  final String startTime;
  final String endTime;
  final int slotMinutes;
  final bool isActive;
  final String createdAt;
  final String updatedAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'day_of_week': dayOfWeek,
        'start_time': startTime,
        'end_time': endTime,
        'slot_minutes': slotMinutes,
        'is_active': isActive,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };
}

class MeetingSlotUpdate {
  const MeetingSlotUpdate({this.dayOfWeek, this.startTime, this.endTime, this.slotMinutes, this.isActive});

  factory MeetingSlotUpdate.fromJson(Map<String, dynamic> json) => MeetingSlotUpdate(
        dayOfWeek: (json['day_of_week'] as num?)?.toInt(),
        startTime: json['start_time']?.toString(),
        endTime: json['end_time']?.toString(),
        slotMinutes: (json['slot_minutes'] as num?)?.toInt(),
        isActive: json['is_active'] as bool?,
      );

  final int? dayOfWeek;
  final String? startTime;
  final String? endTime;
  final int? slotMinutes;
  final bool? isActive;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (dayOfWeek != null) 'day_of_week': dayOfWeek,
        if (startTime != null) 'start_time': startTime,
        if (endTime != null) 'end_time': endTime,
        if (slotMinutes != null) 'slot_minutes': slotMinutes,
        if (isActive != null) 'is_active': isActive,
      };
}

class MessageResponse {
  const MessageResponse({required this.message});

  factory MessageResponse.fromJson(Map<String, dynamic> json) => MessageResponse(
        message: (json['message']?.toString() ?? ''),
      );

  final String message;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'message': message,
      };
}

class MiniAvailabilityDay {
  const MiniAvailabilityDay({required this.date, required this.status, required this.openWindows, required this.bookedCount});

  factory MiniAvailabilityDay.fromJson(Map<String, dynamic> json) => MiniAvailabilityDay(
        date: (json['date']?.toString() ?? ''),
        status: (json['status']?.toString() ?? ''),
        openWindows: ((json['open_windows'] as List?)?.map((e) => e.toString()).toList() ?? <String>[]),
        bookedCount: (json['booked_count'] as num? ?? 0).toInt(),
      );

  final String date;
  final String status;
  final List<String> openWindows;
  final int bookedCount;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'date': date,
        'status': status,
        'open_windows': openWindows,
        'booked_count': bookedCount,
      };
}

class MissingFieldPrompt {
  const MissingFieldPrompt({required this.key, required this.prompt});

  factory MissingFieldPrompt.fromJson(Map<String, dynamic> json) => MissingFieldPrompt(
        key: (json['key']?.toString() ?? ''),
        prompt: (json['prompt']?.toString() ?? ''),
      );

  final String key;
  final String prompt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'key': key,
        'prompt': prompt,
      };
}

class MockCheckoutCompleteRequest {
  const MockCheckoutCompleteRequest({required this.action});

  factory MockCheckoutCompleteRequest.fromJson(Map<String, dynamic> json) => MockCheckoutCompleteRequest(
        action: (json['action']?.toString() ?? ''),
      );

  final String action;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'action': action,
      };
}

class MockCheckoutCompleteResponse {
  const MockCheckoutCompleteResponse({required this.orderId, required this.action, required this.webhookEvent, required this.paymentStatus, required this.bookingStatus});

  factory MockCheckoutCompleteResponse.fromJson(Map<String, dynamic> json) => MockCheckoutCompleteResponse(
        orderId: (json['order_id']?.toString() ?? ''),
        action: (json['action']?.toString() ?? ''),
        webhookEvent: (json['webhook_event']?.toString() ?? ''),
        paymentStatus: (json['payment_status']?.toString() ?? ''),
        bookingStatus: (json['booking_status']?.toString() ?? ''),
      );

  final String orderId;
  final String action;
  final String webhookEvent;
  final String paymentStatus;
  final String bookingStatus;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'order_id': orderId,
        'action': action,
        'webhook_event': webhookEvent,
        'payment_status': paymentStatus,
        'booking_status': bookingStatus,
      };
}

class MultiChoiceFormField {
  const MultiChoiceFormField({required this.key, required this.label, this.help, this.requiredValue, this.order, this.section, this.visibleIf, this.mapsTo, required this.options, this.typeValue, this.defaultValue});

  factory MultiChoiceFormField.fromJson(Map<String, dynamic> json) => MultiChoiceFormField(
        key: (json['key']?.toString() ?? ''),
        label: (json['label']?.toString() ?? ''),
        help: json['help']?.toString(),
        requiredValue: json['required'] as bool?,
        order: (json['order'] as num?)?.toInt(),
        section: json['section']?.toString(),
        visibleIf: json['visible_if'] is Map ? VisibleIfCondition.fromJson((json['visible_if'] as Map).cast<String, dynamic>()) : null,
        mapsTo: json['maps_to']?.toString(),
        options: ((json['options'] as List?)?.map((e) => FormFieldOption.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <FormFieldOption>[]),
        typeValue: json['type']?.toString(),
        defaultValue: (json['default'] as List?)?.map((e) => e.toString()).toList(),
      );

  final String key;
  final String label;
  final String? help;
  final bool? requiredValue;
  final int? order;
  final String? section;
  final VisibleIfCondition? visibleIf;
  final String? mapsTo;
  final List<FormFieldOption> options;
  final String? typeValue;
  final List<String>? defaultValue;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'key': key,
        'label': label,
        if (help != null) 'help': help,
        if (requiredValue != null) 'required': requiredValue,
        if (order != null) 'order': order,
        if (section != null) 'section': section,
        if (visibleIf != null) 'visible_if': visibleIf?.toJson(),
        if (mapsTo != null) 'maps_to': mapsTo,
        'options': options.map((e) => e.toJson()).toList(),
        if (typeValue != null) 'type': typeValue,
        if (defaultValue != null) 'default': defaultValue,
      };
}

class NotificationLogRead {
  const NotificationLogRead({required this.id, this.userId, this.bookingId, required this.event, required this.channel, required this.recipient, this.subject, required this.body, required this.status, this.providerMessageId, this.errorMessage, this.readAt, this.sentAt, required this.createdAt});

  factory NotificationLogRead.fromJson(Map<String, dynamic> json) => NotificationLogRead(
        id: (json['id']?.toString() ?? ''),
        userId: json['user_id']?.toString(),
        bookingId: json['booking_id']?.toString(),
        event: (json['event']?.toString() ?? ''),
        channel: (json['channel']?.toString() ?? ''),
        recipient: (json['recipient']?.toString() ?? ''),
        subject: json['subject']?.toString(),
        body: (json['body']?.toString() ?? ''),
        status: (json['status']?.toString() ?? ''),
        providerMessageId: json['provider_message_id']?.toString(),
        errorMessage: json['error_message']?.toString(),
        readAt: json['read_at']?.toString(),
        sentAt: json['sent_at']?.toString(),
        createdAt: (json['created_at']?.toString() ?? ''),
      );

  final String id;
  final String? userId;
  final String? bookingId;
  final String event;
  final String channel;
  final String recipient;
  final String? subject;
  final String body;
  final String status;
  final String? providerMessageId;
  final String? errorMessage;
  final String? readAt;
  final String? sentAt;
  final String createdAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        if (userId != null) 'user_id': userId,
        if (bookingId != null) 'booking_id': bookingId,
        'event': event,
        'channel': channel,
        'recipient': recipient,
        if (subject != null) 'subject': subject,
        'body': body,
        'status': status,
        if (providerMessageId != null) 'provider_message_id': providerMessageId,
        if (errorMessage != null) 'error_message': errorMessage,
        if (readAt != null) 'read_at': readAt,
        if (sentAt != null) 'sent_at': sentAt,
        'created_at': createdAt,
      };
}

class NotificationPreferencesPayload {
  const NotificationPreferencesPayload({this.quietHoursEnabled, this.quietStartHour, this.quietEndHour, this.mutedEvents, this.mutedChannels});

  factory NotificationPreferencesPayload.fromJson(Map<String, dynamic> json) => NotificationPreferencesPayload(
        quietHoursEnabled: json['quiet_hours_enabled'] as bool?,
        quietStartHour: (json['quiet_start_hour'] as num?)?.toInt(),
        quietEndHour: (json['quiet_end_hour'] as num?)?.toInt(),
        mutedEvents: (json['muted_events'] as List?)?.map((e) => e.toString()).toList(),
        mutedChannels: (json['muted_channels'] as List?)?.map((e) => (e as Map).cast<String, dynamic>()).toList(),
      );

  final bool? quietHoursEnabled;
  final int? quietStartHour;
  final int? quietEndHour;
  final List<String>? mutedEvents;
  final List<Map<String, dynamic>>? mutedChannels;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (quietHoursEnabled != null) 'quiet_hours_enabled': quietHoursEnabled,
        if (quietStartHour != null) 'quiet_start_hour': quietStartHour,
        if (quietEndHour != null) 'quiet_end_hour': quietEndHour,
        if (mutedEvents != null) 'muted_events': mutedEvents,
        if (mutedChannels != null) 'muted_channels': mutedChannels,
      };
}

class NotificationTemplateListResponse {
  const NotificationTemplateListResponse({required this.templates, required this.variablesCatalogue});

  factory NotificationTemplateListResponse.fromJson(Map<String, dynamic> json) => NotificationTemplateListResponse(
        templates: ((json['templates'] as List?)?.map((e) => NotificationTemplateRead.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <NotificationTemplateRead>[]),
        variablesCatalogue: ((json['variables_catalogue'] as List?)?.map((e) => NotificationVariableRead.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <NotificationVariableRead>[]),
      );

  final List<NotificationTemplateRead> templates;
  final List<NotificationVariableRead> variablesCatalogue;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'templates': templates.map((e) => e.toJson()).toList(),
        'variables_catalogue': variablesCatalogue.map((e) => e.toJson()).toList(),
      };
}

class NotificationTemplatePreviewRequest {
  const NotificationTemplatePreviewRequest({this.subject, required this.bodyTemplate, this.variables});

  factory NotificationTemplatePreviewRequest.fromJson(Map<String, dynamic> json) => NotificationTemplatePreviewRequest(
        subject: json['subject']?.toString(),
        bodyTemplate: (json['body_template']?.toString() ?? ''),
        variables: (json['variables'] as Map?)?.cast<String, dynamic>(),
      );

  final String? subject;
  final String bodyTemplate;
  final Map<String, dynamic>? variables;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (subject != null) 'subject': subject,
        'body_template': bodyTemplate,
        if (variables != null) 'variables': variables,
      };
}

class NotificationTemplatePreviewResponse {
  const NotificationTemplatePreviewResponse({this.subject, required this.bodyText, this.bodyHtml});

  factory NotificationTemplatePreviewResponse.fromJson(Map<String, dynamic> json) => NotificationTemplatePreviewResponse(
        subject: json['subject']?.toString(),
        bodyText: (json['body_text']?.toString() ?? ''),
        bodyHtml: json['body_html']?.toString(),
      );

  final String? subject;
  final String bodyText;
  final String? bodyHtml;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (subject != null) 'subject': subject,
        'body_text': bodyText,
        if (bodyHtml != null) 'body_html': bodyHtml,
      };
}

class NotificationTemplateRead {
  const NotificationTemplateRead({required this.id, required this.event, required this.channel, required this.locale, this.subject, required this.bodyTemplate, required this.variables, this.dltTemplateId, required this.isActive, required this.status, this.updatedBy, required this.createdAt, required this.updatedAt});

  factory NotificationTemplateRead.fromJson(Map<String, dynamic> json) => NotificationTemplateRead(
        id: (json['id']?.toString() ?? ''),
        event: (json['event']?.toString() ?? ''),
        channel: (json['channel']?.toString() ?? ''),
        locale: (json['locale']?.toString() ?? ''),
        subject: json['subject']?.toString(),
        bodyTemplate: (json['body_template']?.toString() ?? ''),
        variables: ((json['variables'] as List?)?.map((e) => e.toString()).toList() ?? <String>[]),
        dltTemplateId: json['dlt_template_id']?.toString(),
        isActive: (json['is_active'] as bool? ?? false),
        status: (json['status']?.toString() ?? ''),
        updatedBy: json['updated_by']?.toString(),
        createdAt: (json['created_at']?.toString() ?? ''),
        updatedAt: (json['updated_at']?.toString() ?? ''),
      );

  final String id;
  final String event;
  final String channel;
  final String locale;
  final String? subject;
  final String bodyTemplate;
  final List<String> variables;
  final String? dltTemplateId;
  final bool isActive;
  final String status;
  final String? updatedBy;
  final String createdAt;
  final String updatedAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'event': event,
        'channel': channel,
        'locale': locale,
        if (subject != null) 'subject': subject,
        'body_template': bodyTemplate,
        'variables': variables,
        if (dltTemplateId != null) 'dlt_template_id': dltTemplateId,
        'is_active': isActive,
        'status': status,
        if (updatedBy != null) 'updated_by': updatedBy,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };
}

class NotificationTemplateTestSendRequest {
  const NotificationTemplateTestSendRequest({this.recipientEmail, this.recipientPhone, this.recipientDeviceToken, this.variables});

  factory NotificationTemplateTestSendRequest.fromJson(Map<String, dynamic> json) => NotificationTemplateTestSendRequest(
        recipientEmail: json['recipient_email']?.toString(),
        recipientPhone: json['recipient_phone']?.toString(),
        recipientDeviceToken: json['recipient_device_token']?.toString(),
        variables: (json['variables'] as Map?)?.cast<String, dynamic>(),
      );

  final String? recipientEmail;
  final String? recipientPhone;
  final String? recipientDeviceToken;
  final Map<String, dynamic>? variables;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (recipientEmail != null) 'recipient_email': recipientEmail,
        if (recipientPhone != null) 'recipient_phone': recipientPhone,
        if (recipientDeviceToken != null) 'recipient_device_token': recipientDeviceToken,
        if (variables != null) 'variables': variables,
      };
}

class NotificationTemplateUpdateRequest {
  const NotificationTemplateUpdateRequest({this.subject, required this.bodyTemplate, this.dltTemplateId, this.isActive});

  factory NotificationTemplateUpdateRequest.fromJson(Map<String, dynamic> json) => NotificationTemplateUpdateRequest(
        subject: json['subject']?.toString(),
        bodyTemplate: (json['body_template']?.toString() ?? ''),
        dltTemplateId: json['dlt_template_id']?.toString(),
        isActive: json['is_active'] as bool?,
      );

  final String? subject;
  final String bodyTemplate;
  final String? dltTemplateId;
  final bool? isActive;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (subject != null) 'subject': subject,
        'body_template': bodyTemplate,
        if (dltTemplateId != null) 'dlt_template_id': dltTemplateId,
        if (isActive != null) 'is_active': isActive,
      };
}

class NotificationTestSendResponse {
  const NotificationTestSendResponse({required this.status, required this.channel, required this.event, this.providerMessageId, required this.recipient});

  factory NotificationTestSendResponse.fromJson(Map<String, dynamic> json) => NotificationTestSendResponse(
        status: ((json['status'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        channel: ((json['channel'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        event: ((json['event'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        providerMessageId: json['provider_message_id']?.toString(),
        recipient: (json['recipient']?.toString() ?? ''),
      );

  final Map<String, dynamic> status;
  final Map<String, dynamic> channel;
  final Map<String, dynamic> event;
  final String? providerMessageId;
  final String recipient;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'status': status,
        'channel': channel,
        'event': event,
        if (providerMessageId != null) 'provider_message_id': providerMessageId,
        'recipient': recipient,
      };
}

class NotificationUnreadCountResponse {
  const NotificationUnreadCountResponse({required this.unreadCount});

  factory NotificationUnreadCountResponse.fromJson(Map<String, dynamic> json) => NotificationUnreadCountResponse(
        unreadCount: (json['unread_count'] as num? ?? 0).toInt(),
      );

  final int unreadCount;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'unread_count': unreadCount,
      };
}

class NotificationVariableRead {
  const NotificationVariableRead({required this.name, required this.description});

  factory NotificationVariableRead.fromJson(Map<String, dynamic> json) => NotificationVariableRead(
        name: (json['name']?.toString() ?? ''),
        description: (json['description']?.toString() ?? ''),
      );

  final String name;
  final String description;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'name': name,
        'description': description,
      };
}

class NumberFormField {
  const NumberFormField({required this.key, required this.label, this.help, this.requiredValue, this.order, this.section, this.visibleIf, this.mapsTo, this.typeValue, this.min, this.max, this.step, this.unit, this.defaultValue});

  factory NumberFormField.fromJson(Map<String, dynamic> json) => NumberFormField(
        key: (json['key']?.toString() ?? ''),
        label: (json['label']?.toString() ?? ''),
        help: json['help']?.toString(),
        requiredValue: json['required'] as bool?,
        order: (json['order'] as num?)?.toInt(),
        section: json['section']?.toString(),
        visibleIf: json['visible_if'] is Map ? VisibleIfCondition.fromJson((json['visible_if'] as Map).cast<String, dynamic>()) : null,
        mapsTo: json['maps_to']?.toString(),
        typeValue: json['type']?.toString(),
        min: (json['min'] as num?)?.toDouble(),
        max: (json['max'] as num?)?.toDouble(),
        step: (json['step'] as num?)?.toDouble(),
        unit: json['unit']?.toString(),
        defaultValue: (json['default'] as num?)?.toDouble(),
      );

  final String key;
  final String label;
  final String? help;
  final bool? requiredValue;
  final int? order;
  final String? section;
  final VisibleIfCondition? visibleIf;
  final String? mapsTo;
  final String? typeValue;
  final double? min;
  final double? max;
  final double? step;
  final String? unit;
  final double? defaultValue;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'key': key,
        'label': label,
        if (help != null) 'help': help,
        if (requiredValue != null) 'required': requiredValue,
        if (order != null) 'order': order,
        if (section != null) 'section': section,
        if (visibleIf != null) 'visible_if': visibleIf?.toJson(),
        if (mapsTo != null) 'maps_to': mapsTo,
        if (typeValue != null) 'type': typeValue,
        if (min != null) 'min': min,
        if (max != null) 'max': max,
        if (step != null) 'step': step,
        if (unit != null) 'unit': unit,
        if (defaultValue != null) 'default': defaultValue,
      };
}

class OperatingDayHoursRead {
  const OperatingDayHoursRead({required this.open, required this.close, required this.closed});

  factory OperatingDayHoursRead.fromJson(Map<String, dynamic> json) => OperatingDayHoursRead(
        open: (json['open']?.toString() ?? ''),
        close: (json['close']?.toString() ?? ''),
        closed: (json['closed'] as bool? ?? false),
      );

  final String open;
  final String close;
  final bool closed;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'open': open,
        'close': close,
        'closed': closed,
      };
}

class OperatingRange {
  const OperatingRange({required this.open, required this.close});

  factory OperatingRange.fromJson(Map<String, dynamic> json) => OperatingRange(
        open: (json['open']?.toString() ?? ''),
        close: (json['close']?.toString() ?? ''),
      );

  final String open;
  final String close;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'open': open,
        'close': close,
      };
}

class ParsedChip {
  const ParsedChip({required this.key, required this.label, this.value, required this.confidence});

  factory ParsedChip.fromJson(Map<String, dynamic> json) => ParsedChip(
        key: (json['key']?.toString() ?? ''),
        label: (json['label']?.toString() ?? ''),
        value: json['value'],
        confidence: (json['confidence'] as num? ?? 0).toDouble(),
      );

  final String key;
  final String label;
  final dynamic value;
  final double confidence;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'key': key,
        'label': label,
        'value': value,
        'confidence': confidence,
      };
}

class PassVerifyResponse {
  const PassVerifyResponse({required this.valid, this.bookingId, this.reference, this.status, this.venueId, this.venueName, this.renterName, this.startsAt, this.endsAt, this.attendees, this.reason});

  factory PassVerifyResponse.fromJson(Map<String, dynamic> json) => PassVerifyResponse(
        valid: (json['valid'] as bool? ?? false),
        bookingId: json['booking_id']?.toString(),
        reference: json['reference']?.toString(),
        status: json['status']?.toString(),
        venueId: json['venue_id']?.toString(),
        venueName: json['venue_name']?.toString(),
        renterName: json['renter_name']?.toString(),
        startsAt: json['starts_at']?.toString(),
        endsAt: json['ends_at']?.toString(),
        attendees: (json['attendees'] as num?)?.toInt(),
        reason: json['reason']?.toString(),
      );

  final bool valid;
  final String? bookingId;
  final String? reference;
  final String? status;
  final String? venueId;
  final String? venueName;
  final String? renterName;
  final String? startsAt;
  final String? endsAt;
  final int? attendees;
  final String? reason;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'valid': valid,
        if (bookingId != null) 'booking_id': bookingId,
        if (reference != null) 'reference': reference,
        if (status != null) 'status': status,
        if (venueId != null) 'venue_id': venueId,
        if (venueName != null) 'venue_name': venueName,
        if (renterName != null) 'renter_name': renterName,
        if (startsAt != null) 'starts_at': startsAt,
        if (endsAt != null) 'ends_at': endsAt,
        if (attendees != null) 'attendees': attendees,
        if (reason != null) 'reason': reason,
      };
}

class PasswordSetRequest {
  const PasswordSetRequest({required this.newPassword});

  factory PasswordSetRequest.fromJson(Map<String, dynamic> json) => PasswordSetRequest(
        newPassword: (json['new_password']?.toString() ?? ''),
      );

  final String newPassword;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'new_password': newPassword,
      };
}

class PaymentRead {
  const PaymentRead({required this.id, required this.bookingId, required this.provider, this.razorpayOrderId, this.razorpayPaymentId, required this.amountPaise, required this.currency, required this.status, this.method, this.receipt, this.capturedAt, required this.createdAt, this.refunds});

  factory PaymentRead.fromJson(Map<String, dynamic> json) => PaymentRead(
        id: (json['id']?.toString() ?? ''),
        bookingId: (json['booking_id']?.toString() ?? ''),
        provider: (json['provider']?.toString() ?? ''),
        razorpayOrderId: json['razorpay_order_id']?.toString(),
        razorpayPaymentId: json['razorpay_payment_id']?.toString(),
        amountPaise: (json['amount_paise'] as num? ?? 0).toInt(),
        currency: (json['currency']?.toString() ?? ''),
        status: (json['status']?.toString() ?? ''),
        method: json['method']?.toString(),
        receipt: json['receipt']?.toString(),
        capturedAt: json['captured_at']?.toString(),
        createdAt: (json['created_at']?.toString() ?? ''),
        refunds: (json['refunds'] as List?)?.map((e) => RefundRead.fromJson((e as Map).cast<String, dynamic>())).toList(),
      );

  final String id;
  final String bookingId;
  final String provider;
  final String? razorpayOrderId;
  final String? razorpayPaymentId;
  final int amountPaise;
  final String currency;
  final String status;
  final String? method;
  final String? receipt;
  final String? capturedAt;
  final String createdAt;
  final List<RefundRead>? refunds;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'booking_id': bookingId,
        'provider': provider,
        if (razorpayOrderId != null) 'razorpay_order_id': razorpayOrderId,
        if (razorpayPaymentId != null) 'razorpay_payment_id': razorpayPaymentId,
        'amount_paise': amountPaise,
        'currency': currency,
        'status': status,
        if (method != null) 'method': method,
        if (receipt != null) 'receipt': receipt,
        if (capturedAt != null) 'captured_at': capturedAt,
        'created_at': createdAt,
        if (refunds != null) 'refunds': refunds?.map((e) => e.toJson()).toList(),
      };
}

class PermissionRead {
  const PermissionRead({required this.id, required this.code, required this.module, this.description});

  factory PermissionRead.fromJson(Map<String, dynamic> json) => PermissionRead(
        id: (json['id']?.toString() ?? ''),
        code: (json['code']?.toString() ?? ''),
        module: (json['module']?.toString() ?? ''),
        description: json['description']?.toString(),
      );

  final String id;
  final String code;
  final String module;
  final String? description;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'code': code,
        'module': module,
        if (description != null) 'description': description,
      };
}

class PhoneOtpRequest {
  const PhoneOtpRequest({required this.phone});

  factory PhoneOtpRequest.fromJson(Map<String, dynamic> json) => PhoneOtpRequest(
        phone: (json['phone']?.toString() ?? ''),
      );

  final String phone;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'phone': phone,
      };
}

class PhoneOtpVerifyRequest {
  const PhoneOtpVerifyRequest({required this.phone, required this.code, this.name, this.renterType});

  factory PhoneOtpVerifyRequest.fromJson(Map<String, dynamic> json) => PhoneOtpVerifyRequest(
        phone: (json['phone']?.toString() ?? ''),
        code: (json['code']?.toString() ?? ''),
        name: json['name']?.toString(),
        renterType: (json['renter_type'] as Map?)?.cast<String, dynamic>(),
      );

  final String phone;
  final String code;
  final String? name;
  final Map<String, dynamic>? renterType;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'phone': phone,
        'code': code,
        if (name != null) 'name': name,
        if (renterType != null) 'renter_type': renterType,
      };
}

class PriceBreakdownLine {
  const PriceBreakdownLine({required this.key, required this.label, required this.amountPaise, this.sac, this.ratePercent});

  factory PriceBreakdownLine.fromJson(Map<String, dynamic> json) => PriceBreakdownLine(
        key: (json['key']?.toString() ?? ''),
        label: (json['label']?.toString() ?? ''),
        amountPaise: (json['amount_paise'] as num? ?? 0).toInt(),
        sac: json['sac']?.toString(),
        ratePercent: (json['rate_percent'] as num?)?.toInt(),
      );

  final String key;
  final String label;
  final int amountPaise;
  final String? sac;
  final int? ratePercent;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'key': key,
        'label': label,
        'amount_paise': amountPaise,
        if (sac != null) 'sac': sac,
        if (ratePercent != null) 'rate_percent': ratePercent,
      };
}

class PriceLine {
  const PriceLine({required this.key, required this.category, required this.label, required this.quantity, required this.unit, required this.unitPricePaise, required this.amountPaise, required this.taxable, required this.refundable});

  factory PriceLine.fromJson(Map<String, dynamic> json) => PriceLine(
        key: (json['key']?.toString() ?? ''),
        category: (json['category']?.toString() ?? ''),
        label: (json['label']?.toString() ?? ''),
        quantity: (json['quantity']?.toString() ?? ''),
        unit: (json['unit']?.toString() ?? ''),
        unitPricePaise: (json['unit_price_paise'] as num? ?? 0).toInt(),
        amountPaise: (json['amount_paise'] as num? ?? 0).toInt(),
        taxable: (json['taxable'] as bool? ?? false),
        refundable: (json['refundable'] as bool? ?? false),
      );

  final String key;
  final String category;
  final String label;
  final String quantity;
  final String unit;
  final int unitPricePaise;
  final int amountPaise;
  final bool taxable;
  final bool refundable;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'key': key,
        'category': category,
        'label': label,
        'quantity': quantity,
        'unit': unit,
        'unit_price_paise': unitPricePaise,
        'amount_paise': amountPaise,
        'taxable': taxable,
        'refundable': refundable,
      };
}

class PriceQuote {
  const PriceQuote({required this.venueId, required this.venueName, required this.renterCategory, required this.startsAt, required this.endsAt, required this.durationMinutes, required this.rateStrategy, required this.lines, required this.explanations, required this.rentalPaise, required this.surchargesPaise, required this.addonsPaise, required this.cleaningPaise, required this.discountsPaise, required this.subtotalPaise, required this.taxPaise, required this.cgstPaise, required this.sgstPaise, required this.igstPaise, required this.roundOffPaise, required this.depositPaise, required this.totalPaise, required this.taxBreakdown, required this.placeOfSupplyStateCode, required this.gstEnabled, required this.priceEntryMode, required this.rounding, required this.quoteHash, required this.generatedAt});

  factory PriceQuote.fromJson(Map<String, dynamic> json) => PriceQuote(
        venueId: (json['venue_id']?.toString() ?? ''),
        venueName: (json['venue_name']?.toString() ?? ''),
        renterCategory: ((json['renter_category'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        startsAt: (json['starts_at']?.toString() ?? ''),
        endsAt: (json['ends_at']?.toString() ?? ''),
        durationMinutes: (json['duration_minutes'] as num? ?? 0).toInt(),
        rateStrategy: (json['rate_strategy']?.toString() ?? ''),
        lines: ((json['lines'] as List?)?.map((e) => PriceLine.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <PriceLine>[]),
        explanations: ((json['explanations'] as List?)?.map((e) => e.toString()).toList() ?? <String>[]),
        rentalPaise: (json['rental_paise'] as num? ?? 0).toInt(),
        surchargesPaise: (json['surcharges_paise'] as num? ?? 0).toInt(),
        addonsPaise: (json['addons_paise'] as num? ?? 0).toInt(),
        cleaningPaise: (json['cleaning_paise'] as num? ?? 0).toInt(),
        discountsPaise: (json['discounts_paise'] as num? ?? 0).toInt(),
        subtotalPaise: (json['subtotal_paise'] as num? ?? 0).toInt(),
        taxPaise: (json['tax_paise'] as num? ?? 0).toInt(),
        cgstPaise: (json['cgst_paise'] as num? ?? 0).toInt(),
        sgstPaise: (json['sgst_paise'] as num? ?? 0).toInt(),
        igstPaise: (json['igst_paise'] as num? ?? 0).toInt(),
        roundOffPaise: (json['round_off_paise'] as num? ?? 0).toInt(),
        depositPaise: (json['deposit_paise'] as num? ?? 0).toInt(),
        totalPaise: (json['total_paise'] as num? ?? 0).toInt(),
        taxBreakdown: ((json['tax_breakdown'] as List?)?.map((e) => TaxBreakdownLine.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <TaxBreakdownLine>[]),
        placeOfSupplyStateCode: (json['place_of_supply_state_code']?.toString() ?? ''),
        gstEnabled: (json['gst_enabled'] as bool? ?? false),
        priceEntryMode: ((json['price_entry_mode'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        rounding: ((json['rounding'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        quoteHash: (json['quote_hash']?.toString() ?? ''),
        generatedAt: (json['generated_at']?.toString() ?? ''),
      );

  final String venueId;
  final String venueName;
  final Map<String, dynamic> renterCategory;
  final String startsAt;
  final String endsAt;
  final int durationMinutes;
  final String rateStrategy;
  final List<PriceLine> lines;
  final List<String> explanations;
  final int rentalPaise;
  final int surchargesPaise;
  final int addonsPaise;
  final int cleaningPaise;
  final int discountsPaise;
  final int subtotalPaise;
  final int taxPaise;
  final int cgstPaise;
  final int sgstPaise;
  final int igstPaise;
  final int roundOffPaise;
  final int depositPaise;
  final int totalPaise;
  final List<TaxBreakdownLine> taxBreakdown;
  final String placeOfSupplyStateCode;
  final bool gstEnabled;
  final Map<String, dynamic> priceEntryMode;
  final Map<String, dynamic> rounding;
  final String quoteHash;
  final String generatedAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'venue_id': venueId,
        'venue_name': venueName,
        'renter_category': renterCategory,
        'starts_at': startsAt,
        'ends_at': endsAt,
        'duration_minutes': durationMinutes,
        'rate_strategy': rateStrategy,
        'lines': lines.map((e) => e.toJson()).toList(),
        'explanations': explanations,
        'rental_paise': rentalPaise,
        'surcharges_paise': surchargesPaise,
        'addons_paise': addonsPaise,
        'cleaning_paise': cleaningPaise,
        'discounts_paise': discountsPaise,
        'subtotal_paise': subtotalPaise,
        'tax_paise': taxPaise,
        'cgst_paise': cgstPaise,
        'sgst_paise': sgstPaise,
        'igst_paise': igstPaise,
        'round_off_paise': roundOffPaise,
        'deposit_paise': depositPaise,
        'total_paise': totalPaise,
        'tax_breakdown': taxBreakdown.map((e) => e.toJson()).toList(),
        'place_of_supply_state_code': placeOfSupplyStateCode,
        'gst_enabled': gstEnabled,
        'price_entry_mode': priceEntryMode,
        'rounding': rounding,
        'quote_hash': quoteHash,
        'generated_at': generatedAt,
      };
}

class PriceQuoteRequest {
  const PriceQuoteRequest({required this.venueId, this.renterCategory, required this.startsAt, required this.endsAt, this.addons, this.customerStateCode, this.promoCode, this.includeDeposit});

  factory PriceQuoteRequest.fromJson(Map<String, dynamic> json) => PriceQuoteRequest(
        venueId: (json['venue_id']?.toString() ?? ''),
        renterCategory: (json['renter_category'] as Map?)?.cast<String, dynamic>(),
        startsAt: (json['starts_at']?.toString() ?? ''),
        endsAt: (json['ends_at']?.toString() ?? ''),
        addons: (json['addons'] as List?)?.map((e) => SelectedAddonRequest.fromJson((e as Map).cast<String, dynamic>())).toList(),
        customerStateCode: json['customer_state_code']?.toString(),
        promoCode: json['promo_code']?.toString(),
        includeDeposit: json['include_deposit'] as bool?,
      );

  final String venueId;
  final Map<String, dynamic>? renterCategory;
  final String startsAt;
  final String endsAt;
  final List<SelectedAddonRequest>? addons;
  final String? customerStateCode;
  final String? promoCode;
  final bool? includeDeposit;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'venue_id': venueId,
        if (renterCategory != null) 'renter_category': renterCategory,
        'starts_at': startsAt,
        'ends_at': endsAt,
        if (addons != null) 'addons': addons?.map((e) => e.toJson()).toList(),
        if (customerStateCode != null) 'customer_state_code': customerStateCode,
        if (promoCode != null) 'promo_code': promoCode,
        if (includeDeposit != null) 'include_deposit': includeDeposit,
      };
}

class PricingRuleCreate {
  const PricingRuleCreate({required this.name, this.scope, this.venueId, this.renterCategory, required this.typeValue, required this.config, this.priority, this.isActive});

  factory PricingRuleCreate.fromJson(Map<String, dynamic> json) => PricingRuleCreate(
        name: (json['name']?.toString() ?? ''),
        scope: (json['scope'] as Map?)?.cast<String, dynamic>(),
        venueId: json['venue_id']?.toString(),
        renterCategory: (json['renter_category'] as Map?)?.cast<String, dynamic>(),
        typeValue: ((json['type'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        config: ((json['config'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        priority: (json['priority'] as num?)?.toInt(),
        isActive: json['is_active'] as bool?,
      );

  final String name;
  final Map<String, dynamic>? scope;
  final String? venueId;
  final Map<String, dynamic>? renterCategory;
  final Map<String, dynamic> typeValue;
  final Map<String, dynamic> config;
  final int? priority;
  final bool? isActive;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'name': name,
        if (scope != null) 'scope': scope,
        if (venueId != null) 'venue_id': venueId,
        if (renterCategory != null) 'renter_category': renterCategory,
        'type': typeValue,
        'config': config,
        if (priority != null) 'priority': priority,
        if (isActive != null) 'is_active': isActive,
      };
}

class PricingRuleRead {
  const PricingRuleRead({required this.id, required this.name, required this.scope, this.venueId, this.renterCategory, required this.typeValue, required this.config, required this.priority, required this.isActive, required this.summary, this.archivedAt, required this.createdAt, required this.updatedAt});

  factory PricingRuleRead.fromJson(Map<String, dynamic> json) => PricingRuleRead(
        id: (json['id']?.toString() ?? ''),
        name: (json['name']?.toString() ?? ''),
        scope: (json['scope']?.toString() ?? ''),
        venueId: json['venue_id']?.toString(),
        renterCategory: json['renter_category']?.toString(),
        typeValue: (json['type']?.toString() ?? ''),
        config: ((json['config'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        priority: (json['priority'] as num? ?? 0).toInt(),
        isActive: (json['is_active'] as bool? ?? false),
        summary: (json['summary']?.toString() ?? ''),
        archivedAt: json['archived_at']?.toString(),
        createdAt: (json['created_at']?.toString() ?? ''),
        updatedAt: (json['updated_at']?.toString() ?? ''),
      );

  final String id;
  final String name;
  final String scope;
  final String? venueId;
  final String? renterCategory;
  final String typeValue;
  final Map<String, dynamic> config;
  final int priority;
  final bool isActive;
  final String summary;
  final String? archivedAt;
  final String createdAt;
  final String updatedAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'scope': scope,
        if (venueId != null) 'venue_id': venueId,
        if (renterCategory != null) 'renter_category': renterCategory,
        'type': typeValue,
        'config': config,
        'priority': priority,
        'is_active': isActive,
        'summary': summary,
        if (archivedAt != null) 'archived_at': archivedAt,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };
}

class PricingRuleUpdate {
  const PricingRuleUpdate({this.name, this.scope, this.venueId, this.renterCategory, this.typeValue, this.config, this.priority, this.isActive});

  factory PricingRuleUpdate.fromJson(Map<String, dynamic> json) => PricingRuleUpdate(
        name: json['name']?.toString(),
        scope: (json['scope'] as Map?)?.cast<String, dynamic>(),
        venueId: json['venue_id']?.toString(),
        renterCategory: (json['renter_category'] as Map?)?.cast<String, dynamic>(),
        typeValue: (json['type'] as Map?)?.cast<String, dynamic>(),
        config: (json['config'] as Map?)?.cast<String, dynamic>(),
        priority: (json['priority'] as num?)?.toInt(),
        isActive: json['is_active'] as bool?,
      );

  final String? name;
  final Map<String, dynamic>? scope;
  final String? venueId;
  final Map<String, dynamic>? renterCategory;
  final Map<String, dynamic>? typeValue;
  final Map<String, dynamic>? config;
  final int? priority;
  final bool? isActive;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (name != null) 'name': name,
        if (scope != null) 'scope': scope,
        if (venueId != null) 'venue_id': venueId,
        if (renterCategory != null) 'renter_category': renterCategory,
        if (typeValue != null) 'type': typeValue,
        if (config != null) 'config': config,
        if (priority != null) 'priority': priority,
        if (isActive != null) 'is_active': isActive,
      };
}

class PriorityReservationCreateRequest {
  const PriorityReservationCreateRequest({required this.venueId, required this.startsAt, required this.endsAt, required this.title, this.notes});

  factory PriorityReservationCreateRequest.fromJson(Map<String, dynamic> json) => PriorityReservationCreateRequest(
        venueId: (json['venue_id']?.toString() ?? ''),
        startsAt: (json['starts_at']?.toString() ?? ''),
        endsAt: (json['ends_at']?.toString() ?? ''),
        title: (json['title']?.toString() ?? ''),
        notes: json['notes']?.toString(),
      );

  final String venueId;
  final String startsAt;
  final String endsAt;
  final String title;
  final String? notes;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'venue_id': venueId,
        'starts_at': startsAt,
        'ends_at': endsAt,
        'title': title,
        if (notes != null) 'notes': notes,
      };
}

class PriorityReservationResponse {
  const PriorityReservationResponse({required this.blockId, required this.venueId, required this.startsAt, required this.endsAt, required this.reason, this.title, required this.affectedBookings, required this.undoToken, required this.undoExpiresAt});

  factory PriorityReservationResponse.fromJson(Map<String, dynamic> json) => PriorityReservationResponse(
        blockId: (json['block_id']?.toString() ?? ''),
        venueId: (json['venue_id']?.toString() ?? ''),
        startsAt: (json['starts_at']?.toString() ?? ''),
        endsAt: (json['ends_at']?.toString() ?? ''),
        reason: (json['reason']?.toString() ?? ''),
        title: json['title']?.toString(),
        affectedBookings: ((json['affected_bookings'] as List?)?.map((e) => AffectedBookingRead.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <AffectedBookingRead>[]),
        undoToken: (json['undo_token']?.toString() ?? ''),
        undoExpiresAt: (json['undo_expires_at']?.toString() ?? ''),
      );

  final String blockId;
  final String venueId;
  final String startsAt;
  final String endsAt;
  final String reason;
  final String? title;
  final List<AffectedBookingRead> affectedBookings;
  final String undoToken;
  final String undoExpiresAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'block_id': blockId,
        'venue_id': venueId,
        'starts_at': startsAt,
        'ends_at': endsAt,
        'reason': reason,
        if (title != null) 'title': title,
        'affected_bookings': affectedBookings.map((e) => e.toJson()).toList(),
        'undo_token': undoToken,
        'undo_expires_at': undoExpiresAt,
      };
}

class PriorityUndoRequest {
  const PriorityUndoRequest({required this.undoToken});

  factory PriorityUndoRequest.fromJson(Map<String, dynamic> json) => PriorityUndoRequest(
        undoToken: (json['undo_token']?.toString() ?? ''),
      );

  final String undoToken;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'undo_token': undoToken,
      };
}

class PublicContactResponse {
  const PublicContactResponse({required this.phones, required this.email, required this.callbackHours, required this.meetingSlotsLabels, required this.meetingLinkTemplate, required this.autoReply, required this.recurringMeetingSlots});

  factory PublicContactResponse.fromJson(Map<String, dynamic> json) => PublicContactResponse(
        phones: ((json['phones'] as List?)?.map((e) => e.toString()).toList() ?? <String>[]),
        email: (json['email']?.toString() ?? ''),
        callbackHours: (json['callback_hours']?.toString() ?? ''),
        meetingSlotsLabels: ((json['meeting_slots_labels'] as List?)?.map((e) => e.toString()).toList() ?? <String>[]),
        meetingLinkTemplate: (json['meeting_link_template']?.toString() ?? ''),
        autoReply: (json['auto_reply']?.toString() ?? ''),
        recurringMeetingSlots: ((json['recurring_meeting_slots'] as List?)?.map((e) => MeetingSlotRead.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <MeetingSlotRead>[]),
      );

  final List<String> phones;
  final String email;
  final String callbackHours;
  final List<String> meetingSlotsLabels;
  final String meetingLinkTemplate;
  final String autoReply;
  final List<MeetingSlotRead> recurringMeetingSlots;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'phones': phones,
        'email': email,
        'callback_hours': callbackHours,
        'meeting_slots_labels': meetingSlotsLabels,
        'meeting_link_template': meetingLinkTemplate,
        'auto_reply': autoReply,
        'recurring_meeting_slots': recurringMeetingSlots.map((e) => e.toJson()).toList(),
      };
}

class PublishConfirmRequest {
  const PublishConfirmRequest({required this.confirmationToken, this.changeNote});

  factory PublishConfirmRequest.fromJson(Map<String, dynamic> json) => PublishConfirmRequest(
        confirmationToken: (json['confirmation_token']?.toString() ?? ''),
        changeNote: json['change_note']?.toString(),
      );

  final String confirmationToken;
  final String? changeNote;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'confirmation_token': confirmationToken,
        if (changeNote != null) 'change_note': changeNote,
      };
}

class PublishReceipt {
  const PublishReceipt({required this.entity, required this.entityId, required this.version, required this.status, required this.publishedAt, required this.diffSummary});

  factory PublishReceipt.fromJson(Map<String, dynamic> json) => PublishReceipt(
        entity: (json['entity']?.toString() ?? ''),
        entityId: (json['entity_id']?.toString() ?? ''),
        version: (json['version'] as num? ?? 0).toInt(),
        status: (json['status']?.toString() ?? ''),
        publishedAt: (json['published_at']?.toString() ?? ''),
        diffSummary: ((json['diff_summary'] as List?)?.map((e) => FieldDiff.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <FieldDiff>[]),
      );

  final String entity;
  final String entityId;
  final int version;
  final String status;
  final String publishedAt;
  final List<FieldDiff> diffSummary;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'entity': entity,
        'entity_id': entityId,
        'version': version,
        'status': status,
        'published_at': publishedAt,
        'diff_summary': diffSummary.map((e) => e.toJson()).toList(),
      };
}

class RateCardBulkPatchItem {
  const RateCardBulkPatchItem({required this.id, this.hourlyPaise, this.halfDayPaise, this.fullDayPaise, this.halfDayHours, this.fullDayHours, this.weekendRule, this.peakRule, this.isActive});

  factory RateCardBulkPatchItem.fromJson(Map<String, dynamic> json) => RateCardBulkPatchItem(
        id: (json['id']?.toString() ?? ''),
        hourlyPaise: (json['hourly_paise'] as num?)?.toInt(),
        halfDayPaise: (json['half_day_paise'] as num?)?.toInt(),
        fullDayPaise: (json['full_day_paise'] as num?)?.toInt(),
        halfDayHours: (json['half_day_hours'] as num?)?.toInt(),
        fullDayHours: (json['full_day_hours'] as num?)?.toInt(),
        weekendRule: (json['weekend_rule'] as Map?)?.cast<String, dynamic>(),
        peakRule: (json['peak_rule'] as Map?)?.cast<String, dynamic>(),
        isActive: json['is_active'] as bool?,
      );

  final String id;
  final int? hourlyPaise;
  final int? halfDayPaise;
  final int? fullDayPaise;
  final int? halfDayHours;
  final int? fullDayHours;
  final Map<String, dynamic>? weekendRule;
  final Map<String, dynamic>? peakRule;
  final bool? isActive;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        if (hourlyPaise != null) 'hourly_paise': hourlyPaise,
        if (halfDayPaise != null) 'half_day_paise': halfDayPaise,
        if (fullDayPaise != null) 'full_day_paise': fullDayPaise,
        if (halfDayHours != null) 'half_day_hours': halfDayHours,
        if (fullDayHours != null) 'full_day_hours': fullDayHours,
        if (weekendRule != null) 'weekend_rule': weekendRule,
        if (peakRule != null) 'peak_rule': peakRule,
        if (isActive != null) 'is_active': isActive,
      };
}

class RateCardBulkPatchRequest {
  const RateCardBulkPatchRequest({required this.items});

  factory RateCardBulkPatchRequest.fromJson(Map<String, dynamic> json) => RateCardBulkPatchRequest(
        items: ((json['items'] as List?)?.map((e) => RateCardBulkPatchItem.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <RateCardBulkPatchItem>[]),
      );

  final List<RateCardBulkPatchItem> items;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'items': items.map((e) => e.toJson()).toList(),
      };
}

class RateCardCreate {
  const RateCardCreate({required this.venueId, required this.renterCategory, this.hourlyPaise, this.halfDayPaise, this.fullDayPaise, this.halfDayHours, this.fullDayHours, this.weekendRule, this.peakRule, this.isActive});

  factory RateCardCreate.fromJson(Map<String, dynamic> json) => RateCardCreate(
        venueId: (json['venue_id']?.toString() ?? ''),
        renterCategory: ((json['renter_category'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        hourlyPaise: (json['hourly_paise'] as num?)?.toInt(),
        halfDayPaise: (json['half_day_paise'] as num?)?.toInt(),
        fullDayPaise: (json['full_day_paise'] as num?)?.toInt(),
        halfDayHours: (json['half_day_hours'] as num?)?.toInt(),
        fullDayHours: (json['full_day_hours'] as num?)?.toInt(),
        weekendRule: (json['weekend_rule'] as Map?)?.cast<String, dynamic>(),
        peakRule: (json['peak_rule'] as Map?)?.cast<String, dynamic>(),
        isActive: json['is_active'] as bool?,
      );

  final String venueId;
  final Map<String, dynamic> renterCategory;
  final int? hourlyPaise;
  final int? halfDayPaise;
  final int? fullDayPaise;
  final int? halfDayHours;
  final int? fullDayHours;
  final Map<String, dynamic>? weekendRule;
  final Map<String, dynamic>? peakRule;
  final bool? isActive;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'venue_id': venueId,
        'renter_category': renterCategory,
        if (hourlyPaise != null) 'hourly_paise': hourlyPaise,
        if (halfDayPaise != null) 'half_day_paise': halfDayPaise,
        if (fullDayPaise != null) 'full_day_paise': fullDayPaise,
        if (halfDayHours != null) 'half_day_hours': halfDayHours,
        if (fullDayHours != null) 'full_day_hours': fullDayHours,
        if (weekendRule != null) 'weekend_rule': weekendRule,
        if (peakRule != null) 'peak_rule': peakRule,
        if (isActive != null) 'is_active': isActive,
      };
}

class RateCardRead {
  const RateCardRead({required this.id, required this.venueId, required this.renterCategory, this.hourlyPaise, this.halfDayPaise, this.fullDayPaise, required this.halfDayHours, required this.fullDayHours, this.weekendRule, this.peakRule, required this.isActive, this.archivedAt, required this.createdAt, required this.updatedAt});

  factory RateCardRead.fromJson(Map<String, dynamic> json) => RateCardRead(
        id: (json['id']?.toString() ?? ''),
        venueId: (json['venue_id']?.toString() ?? ''),
        renterCategory: (json['renter_category']?.toString() ?? ''),
        hourlyPaise: (json['hourly_paise'] as num?)?.toInt(),
        halfDayPaise: (json['half_day_paise'] as num?)?.toInt(),
        fullDayPaise: (json['full_day_paise'] as num?)?.toInt(),
        halfDayHours: (json['half_day_hours'] as num? ?? 0).toInt(),
        fullDayHours: (json['full_day_hours'] as num? ?? 0).toInt(),
        weekendRule: (json['weekend_rule'] as Map?)?.cast<String, dynamic>(),
        peakRule: (json['peak_rule'] as Map?)?.cast<String, dynamic>(),
        isActive: (json['is_active'] as bool? ?? false),
        archivedAt: json['archived_at']?.toString(),
        createdAt: (json['created_at']?.toString() ?? ''),
        updatedAt: (json['updated_at']?.toString() ?? ''),
      );

  final String id;
  final String venueId;
  final String renterCategory;
  final int? hourlyPaise;
  final int? halfDayPaise;
  final int? fullDayPaise;
  final int halfDayHours;
  final int fullDayHours;
  final Map<String, dynamic>? weekendRule;
  final Map<String, dynamic>? peakRule;
  final bool isActive;
  final String? archivedAt;
  final String createdAt;
  final String updatedAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'venue_id': venueId,
        'renter_category': renterCategory,
        if (hourlyPaise != null) 'hourly_paise': hourlyPaise,
        if (halfDayPaise != null) 'half_day_paise': halfDayPaise,
        if (fullDayPaise != null) 'full_day_paise': fullDayPaise,
        'half_day_hours': halfDayHours,
        'full_day_hours': fullDayHours,
        if (weekendRule != null) 'weekend_rule': weekendRule,
        if (peakRule != null) 'peak_rule': peakRule,
        'is_active': isActive,
        if (archivedAt != null) 'archived_at': archivedAt,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };
}

class RateCardUpdate {
  const RateCardUpdate({this.hourlyPaise, this.halfDayPaise, this.fullDayPaise, this.halfDayHours, this.fullDayHours, this.weekendRule, this.peakRule, this.isActive});

  factory RateCardUpdate.fromJson(Map<String, dynamic> json) => RateCardUpdate(
        hourlyPaise: (json['hourly_paise'] as num?)?.toInt(),
        halfDayPaise: (json['half_day_paise'] as num?)?.toInt(),
        fullDayPaise: (json['full_day_paise'] as num?)?.toInt(),
        halfDayHours: (json['half_day_hours'] as num?)?.toInt(),
        fullDayHours: (json['full_day_hours'] as num?)?.toInt(),
        weekendRule: (json['weekend_rule'] as Map?)?.cast<String, dynamic>(),
        peakRule: (json['peak_rule'] as Map?)?.cast<String, dynamic>(),
        isActive: json['is_active'] as bool?,
      );

  final int? hourlyPaise;
  final int? halfDayPaise;
  final int? fullDayPaise;
  final int? halfDayHours;
  final int? fullDayHours;
  final Map<String, dynamic>? weekendRule;
  final Map<String, dynamic>? peakRule;
  final bool? isActive;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (hourlyPaise != null) 'hourly_paise': hourlyPaise,
        if (halfDayPaise != null) 'half_day_paise': halfDayPaise,
        if (fullDayPaise != null) 'full_day_paise': fullDayPaise,
        if (halfDayHours != null) 'half_day_hours': halfDayHours,
        if (fullDayHours != null) 'full_day_hours': fullDayHours,
        if (weekendRule != null) 'weekend_rule': weekendRule,
        if (peakRule != null) 'peak_rule': peakRule,
        if (isActive != null) 'is_active': isActive,
      };
}

class RecentActivityItem {
  const RecentActivityItem({required this.id, required this.bookingId, required this.bookingReference, required this.venueName, required this.eventType, this.actorName, this.fromStatus, this.toStatus, this.note, required this.createdAt});

  factory RecentActivityItem.fromJson(Map<String, dynamic> json) => RecentActivityItem(
        id: (json['id']?.toString() ?? ''),
        bookingId: (json['booking_id']?.toString() ?? ''),
        bookingReference: (json['booking_reference']?.toString() ?? ''),
        venueName: (json['venue_name']?.toString() ?? ''),
        eventType: (json['event_type']?.toString() ?? ''),
        actorName: json['actor_name']?.toString(),
        fromStatus: json['from_status']?.toString(),
        toStatus: json['to_status']?.toString(),
        note: json['note']?.toString(),
        createdAt: (json['created_at']?.toString() ?? ''),
      );

  final String id;
  final String bookingId;
  final String bookingReference;
  final String venueName;
  final String eventType;
  final String? actorName;
  final String? fromStatus;
  final String? toStatus;
  final String? note;
  final String createdAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'booking_id': bookingId,
        'booking_reference': bookingReference,
        'venue_name': venueName,
        'event_type': eventType,
        if (actorName != null) 'actor_name': actorName,
        if (fromStatus != null) 'from_status': fromStatus,
        if (toStatus != null) 'to_status': toStatus,
        if (note != null) 'note': note,
        'created_at': createdAt,
      };
}

class ReconciliationReportResponse {
  const ReconciliationReportResponse({required this.date, required this.totalRecords, required this.matchedCount, required this.mismatchCount, required this.totalCapturedPaise, required this.items});

  factory ReconciliationReportResponse.fromJson(Map<String, dynamic> json) => ReconciliationReportResponse(
        date: (json['date']?.toString() ?? ''),
        totalRecords: (json['total_records'] as num? ?? 0).toInt(),
        matchedCount: (json['matched_count'] as num? ?? 0).toInt(),
        mismatchCount: (json['mismatch_count'] as num? ?? 0).toInt(),
        totalCapturedPaise: (json['total_captured_paise'] as num? ?? 0).toInt(),
        items: ((json['items'] as List?)?.map((e) => ReconciliationRow.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <ReconciliationRow>[]),
      );

  final String date;
  final int totalRecords;
  final int matchedCount;
  final int mismatchCount;
  final int totalCapturedPaise;
  final List<ReconciliationRow> items;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'date': date,
        'total_records': totalRecords,
        'matched_count': matchedCount,
        'mismatch_count': mismatchCount,
        'total_captured_paise': totalCapturedPaise,
        'items': items.map((e) => e.toJson()).toList(),
      };
}

class ReconciliationRow {
  const ReconciliationRow({required this.paymentId, required this.bookingId, required this.bookingReference, required this.provider, this.orderId, this.providerPaymentId, required this.amountPaise, required this.localStatus, required this.providerStatus, required this.matched, this.discrepancy});

  factory ReconciliationRow.fromJson(Map<String, dynamic> json) => ReconciliationRow(
        paymentId: (json['payment_id']?.toString() ?? ''),
        bookingId: (json['booking_id']?.toString() ?? ''),
        bookingReference: (json['booking_reference']?.toString() ?? ''),
        provider: (json['provider']?.toString() ?? ''),
        orderId: json['order_id']?.toString(),
        providerPaymentId: json['provider_payment_id']?.toString(),
        amountPaise: (json['amount_paise'] as num? ?? 0).toInt(),
        localStatus: (json['local_status']?.toString() ?? ''),
        providerStatus: (json['provider_status']?.toString() ?? ''),
        matched: (json['matched'] as bool? ?? false),
        discrepancy: json['discrepancy']?.toString(),
      );

  final String paymentId;
  final String bookingId;
  final String bookingReference;
  final String provider;
  final String? orderId;
  final String? providerPaymentId;
  final int amountPaise;
  final String localStatus;
  final String providerStatus;
  final bool matched;
  final String? discrepancy;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'payment_id': paymentId,
        'booking_id': bookingId,
        'booking_reference': bookingReference,
        'provider': provider,
        if (orderId != null) 'order_id': orderId,
        if (providerPaymentId != null) 'provider_payment_id': providerPaymentId,
        'amount_paise': amountPaise,
        'local_status': localStatus,
        'provider_status': providerStatus,
        'matched': matched,
        if (discrepancy != null) 'discrepancy': discrepancy,
      };
}

class RefreshTokenRequest {
  const RefreshTokenRequest({required this.refreshToken});

  factory RefreshTokenRequest.fromJson(Map<String, dynamic> json) => RefreshTokenRequest(
        refreshToken: (json['refresh_token']?.toString() ?? ''),
      );

  final String refreshToken;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'refresh_token': refreshToken,
      };
}

class RefundCreateRequest {
  const RefundCreateRequest({required this.amountPaise, required this.reason});

  factory RefundCreateRequest.fromJson(Map<String, dynamic> json) => RefundCreateRequest(
        amountPaise: (json['amount_paise'] as num? ?? 0).toInt(),
        reason: (json['reason']?.toString() ?? ''),
      );

  final int amountPaise;
  final String reason;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'amount_paise': amountPaise,
        'reason': reason,
      };
}

class RefundRead {
  const RefundRead({required this.id, required this.paymentId, required this.bookingId, this.razorpayRefundId, required this.amountPaise, required this.reason, required this.status, this.initiatedBy, this.processedAt, required this.createdAt});

  factory RefundRead.fromJson(Map<String, dynamic> json) => RefundRead(
        id: (json['id']?.toString() ?? ''),
        paymentId: (json['payment_id']?.toString() ?? ''),
        bookingId: (json['booking_id']?.toString() ?? ''),
        razorpayRefundId: json['razorpay_refund_id']?.toString(),
        amountPaise: (json['amount_paise'] as num? ?? 0).toInt(),
        reason: (json['reason']?.toString() ?? ''),
        status: (json['status']?.toString() ?? ''),
        initiatedBy: json['initiated_by']?.toString(),
        processedAt: json['processed_at']?.toString(),
        createdAt: (json['created_at']?.toString() ?? ''),
      );

  final String id;
  final String paymentId;
  final String bookingId;
  final String? razorpayRefundId;
  final int amountPaise;
  final String reason;
  final String status;
  final String? initiatedBy;
  final String? processedAt;
  final String createdAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'payment_id': paymentId,
        'booking_id': bookingId,
        if (razorpayRefundId != null) 'razorpay_refund_id': razorpayRefundId,
        'amount_paise': amountPaise,
        'reason': reason,
        'status': status,
        if (initiatedBy != null) 'initiated_by': initiatedBy,
        if (processedAt != null) 'processed_at': processedAt,
        'created_at': createdAt,
      };
}

class RenterBookingDetailRead {
  const RenterBookingDetailRead({required this.id, required this.reference, required this.venueId, required this.venueName, required this.venueSlug, required this.venueLocation, required this.bookingMode, required this.renterType, required this.startsAt, required this.endsAt, required this.bufferMinutes, required this.status, required this.version, required this.totalPaise, required this.priceSnapshot, required this.eventDetails, required this.attendees, required this.addons, required this.conditions, this.conditionsAcknowledgedAt, required this.callbackRequested, required this.rescheduleCount, this.holdExpiresAt, this.paymentDeadline, this.submittedAt, this.confirmedAt, this.cancelledAt, this.cancellationReason, this.deposit, this.invoiceUrl, this.qrToken, this.approvalSummary, required this.timeline, required this.createdAt});

  factory RenterBookingDetailRead.fromJson(Map<String, dynamic> json) => RenterBookingDetailRead(
        id: (json['id']?.toString() ?? ''),
        reference: (json['reference']?.toString() ?? ''),
        venueId: (json['venue_id']?.toString() ?? ''),
        venueName: (json['venue_name']?.toString() ?? ''),
        venueSlug: (json['venue_slug']?.toString() ?? ''),
        venueLocation: (json['venue_location']?.toString() ?? ''),
        bookingMode: (json['booking_mode']?.toString() ?? ''),
        renterType: (json['renter_type']?.toString() ?? ''),
        startsAt: (json['starts_at']?.toString() ?? ''),
        endsAt: (json['ends_at']?.toString() ?? ''),
        bufferMinutes: (json['buffer_minutes'] as num? ?? 0).toInt(),
        status: (json['status']?.toString() ?? ''),
        version: (json['version'] as num? ?? 0).toInt(),
        totalPaise: (json['total_paise'] as num? ?? 0).toInt(),
        priceSnapshot: ((json['price_snapshot'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        eventDetails: ((json['event_details'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        attendees: (json['attendees'] as num? ?? 0).toInt(),
        addons: ((json['addons'] as List?)?.map((e) => BookingAddonRead.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <BookingAddonRead>[]),
        conditions: ((json['conditions'] as List?)?.map((e) => e.toString()).toList() ?? <String>[]),
        conditionsAcknowledgedAt: json['conditions_acknowledged_at']?.toString(),
        callbackRequested: (json['callback_requested'] as bool? ?? false),
        rescheduleCount: (json['reschedule_count'] as num? ?? 0).toInt(),
        holdExpiresAt: json['hold_expires_at']?.toString(),
        paymentDeadline: json['payment_deadline']?.toString(),
        submittedAt: json['submitted_at']?.toString(),
        confirmedAt: json['confirmed_at']?.toString(),
        cancelledAt: json['cancelled_at']?.toString(),
        cancellationReason: json['cancellation_reason']?.toString(),
        deposit: (json['deposit'] as Map?)?.cast<String, dynamic>(),
        invoiceUrl: json['invoice_url']?.toString(),
        qrToken: json['qr_token']?.toString(),
        approvalSummary: json['approval_summary']?.toString(),
        timeline: ((json['timeline'] as List?)?.map((e) => BookingTimelineEventRead.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <BookingTimelineEventRead>[]),
        createdAt: (json['created_at']?.toString() ?? ''),
      );

  final String id;
  final String reference;
  final String venueId;
  final String venueName;
  final String venueSlug;
  final String venueLocation;
  final String bookingMode;
  final String renterType;
  final String startsAt;
  final String endsAt;
  final int bufferMinutes;
  final String status;
  final int version;
  final int totalPaise;
  final Map<String, dynamic> priceSnapshot;
  final Map<String, dynamic> eventDetails;
  final int attendees;
  final List<BookingAddonRead> addons;
  final List<String> conditions;
  final String? conditionsAcknowledgedAt;
  final bool callbackRequested;
  final int rescheduleCount;
  final String? holdExpiresAt;
  final String? paymentDeadline;
  final String? submittedAt;
  final String? confirmedAt;
  final String? cancelledAt;
  final String? cancellationReason;
  final Map<String, dynamic>? deposit;
  final String? invoiceUrl;
  final String? qrToken;
  final String? approvalSummary;
  final List<BookingTimelineEventRead> timeline;
  final String createdAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'reference': reference,
        'venue_id': venueId,
        'venue_name': venueName,
        'venue_slug': venueSlug,
        'venue_location': venueLocation,
        'booking_mode': bookingMode,
        'renter_type': renterType,
        'starts_at': startsAt,
        'ends_at': endsAt,
        'buffer_minutes': bufferMinutes,
        'status': status,
        'version': version,
        'total_paise': totalPaise,
        'price_snapshot': priceSnapshot,
        'event_details': eventDetails,
        'attendees': attendees,
        'addons': addons.map((e) => e.toJson()).toList(),
        'conditions': conditions,
        if (conditionsAcknowledgedAt != null) 'conditions_acknowledged_at': conditionsAcknowledgedAt,
        'callback_requested': callbackRequested,
        'reschedule_count': rescheduleCount,
        if (holdExpiresAt != null) 'hold_expires_at': holdExpiresAt,
        if (paymentDeadline != null) 'payment_deadline': paymentDeadline,
        if (submittedAt != null) 'submitted_at': submittedAt,
        if (confirmedAt != null) 'confirmed_at': confirmedAt,
        if (cancelledAt != null) 'cancelled_at': cancelledAt,
        if (cancellationReason != null) 'cancellation_reason': cancellationReason,
        if (deposit != null) 'deposit': deposit,
        if (invoiceUrl != null) 'invoice_url': invoiceUrl,
        if (qrToken != null) 'qr_token': qrToken,
        if (approvalSummary != null) 'approval_summary': approvalSummary,
        'timeline': timeline.map((e) => e.toJson()).toList(),
        'created_at': createdAt,
      };
}

class RenterBookingSummaryRead {
  const RenterBookingSummaryRead({required this.id, required this.reference, required this.venueId, required this.venueName, required this.venueSlug, required this.startsAt, required this.endsAt, required this.status, required this.version, required this.totalPaise, required this.attendees, required this.needsPrincipal, this.eventTitle, this.holdExpiresAt, this.paymentDeadline, required this.createdAt});

  factory RenterBookingSummaryRead.fromJson(Map<String, dynamic> json) => RenterBookingSummaryRead(
        id: (json['id']?.toString() ?? ''),
        reference: (json['reference']?.toString() ?? ''),
        venueId: (json['venue_id']?.toString() ?? ''),
        venueName: (json['venue_name']?.toString() ?? ''),
        venueSlug: (json['venue_slug']?.toString() ?? ''),
        startsAt: (json['starts_at']?.toString() ?? ''),
        endsAt: (json['ends_at']?.toString() ?? ''),
        status: (json['status']?.toString() ?? ''),
        version: (json['version'] as num? ?? 0).toInt(),
        totalPaise: (json['total_paise'] as num? ?? 0).toInt(),
        attendees: (json['attendees'] as num? ?? 0).toInt(),
        needsPrincipal: (json['needs_principal'] as bool? ?? false),
        eventTitle: json['event_title']?.toString(),
        holdExpiresAt: json['hold_expires_at']?.toString(),
        paymentDeadline: json['payment_deadline']?.toString(),
        createdAt: (json['created_at']?.toString() ?? ''),
      );

  final String id;
  final String reference;
  final String venueId;
  final String venueName;
  final String venueSlug;
  final String startsAt;
  final String endsAt;
  final String status;
  final int version;
  final int totalPaise;
  final int attendees;
  final bool needsPrincipal;
  final String? eventTitle;
  final String? holdExpiresAt;
  final String? paymentDeadline;
  final String createdAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'reference': reference,
        'venue_id': venueId,
        'venue_name': venueName,
        'venue_slug': venueSlug,
        'starts_at': startsAt,
        'ends_at': endsAt,
        'status': status,
        'version': version,
        'total_paise': totalPaise,
        'attendees': attendees,
        'needs_principal': needsPrincipal,
        if (eventTitle != null) 'event_title': eventTitle,
        if (holdExpiresAt != null) 'hold_expires_at': holdExpiresAt,
        if (paymentDeadline != null) 'payment_deadline': paymentDeadline,
        'created_at': createdAt,
      };
}

class RenterHistoryRead {
  const RenterHistoryRead({required this.totalBookings, required this.completedBookings, required this.cancelledBookings, required this.rejectedBookings});

  factory RenterHistoryRead.fromJson(Map<String, dynamic> json) => RenterHistoryRead(
        totalBookings: (json['total_bookings'] as num? ?? 0).toInt(),
        completedBookings: (json['completed_bookings'] as num? ?? 0).toInt(),
        cancelledBookings: (json['cancelled_bookings'] as num? ?? 0).toInt(),
        rejectedBookings: (json['rejected_bookings'] as num? ?? 0).toInt(),
      );

  final int totalBookings;
  final int completedBookings;
  final int cancelledBookings;
  final int rejectedBookings;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'total_bookings': totalBookings,
        'completed_bookings': completedBookings,
        'cancelled_bookings': cancelledBookings,
        'rejected_bookings': rejectedBookings,
      };
}

class RenterLoginRequest {
  const RenterLoginRequest({required this.identifier, required this.password});

  factory RenterLoginRequest.fromJson(Map<String, dynamic> json) => RenterLoginRequest(
        identifier: (json['identifier']?.toString() ?? ''),
        password: (json['password']?.toString() ?? ''),
      );

  final String identifier;
  final String password;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'identifier': identifier,
        'password': password,
      };
}

class RenterSummaryRead {
  const RenterSummaryRead({required this.id, required this.name, this.email, this.phone, this.renterType, required this.isVerified, required this.isBlocked, this.organisation, this.profession, this.gstin});

  factory RenterSummaryRead.fromJson(Map<String, dynamic> json) => RenterSummaryRead(
        id: (json['id']?.toString() ?? ''),
        name: (json['name']?.toString() ?? ''),
        email: json['email']?.toString(),
        phone: json['phone']?.toString(),
        renterType: json['renter_type']?.toString(),
        isVerified: (json['is_verified'] as bool? ?? false),
        isBlocked: (json['is_blocked'] as bool? ?? false),
        organisation: json['organisation']?.toString(),
        profession: json['profession']?.toString(),
        gstin: json['gstin']?.toString(),
      );

  final String id;
  final String name;
  final String? email;
  final String? phone;
  final String? renterType;
  final bool isVerified;
  final bool isBlocked;
  final String? organisation;
  final String? profession;
  final String? gstin;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        if (email != null) 'email': email,
        if (phone != null) 'phone': phone,
        if (renterType != null) 'renter_type': renterType,
        'is_verified': isVerified,
        'is_blocked': isBlocked,
        if (organisation != null) 'organisation': organisation,
        if (profession != null) 'profession': profession,
        if (gstin != null) 'gstin': gstin,
      };
}

class ReorderRequest {
  const ReorderRequest({required this.ids});

  factory ReorderRequest.fromJson(Map<String, dynamic> json) => ReorderRequest(
        ids: ((json['ids'] as List?)?.map((e) => e.toString()).toList() ?? <String>[]),
      );

  final List<String> ids;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'ids': ids,
      };
}

class ReportFilters {
  const ReportFilters({required this.fromDt, required this.toDt, this.venueId, required this.groupBy});

  factory ReportFilters.fromJson(Map<String, dynamic> json) => ReportFilters(
        fromDt: (json['from_dt']?.toString() ?? ''),
        toDt: (json['to_dt']?.toString() ?? ''),
        venueId: json['venue_id']?.toString(),
        groupBy: ((json['group_by'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
      );

  final String fromDt;
  final String toDt;
  final String? venueId;
  final Map<String, dynamic> groupBy;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'from_dt': fromDt,
        'to_dt': toDt,
        if (venueId != null) 'venue_id': venueId,
        'group_by': groupBy,
      };
}

class ReportResponse {
  const ReportResponse({required this.reportType, required this.generatedAt, required this.filters, required this.data});

  factory ReportResponse.fromJson(Map<String, dynamic> json) => ReportResponse(
        reportType: ((json['report_type'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        generatedAt: (json['generated_at']?.toString() ?? ''),
        filters: ReportFilters.fromJson((json['filters'] as Map? ?? const <String, dynamic>{}).cast<String, dynamic>()),
        data: ((json['data'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
      );

  final Map<String, dynamic> reportType;
  final String generatedAt;
  final ReportFilters filters;
  final Map<String, dynamic> data;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'report_type': reportType,
        'generated_at': generatedAt,
        'filters': filters.toJson(),
        'data': data,
      };
}

class ReviewCreate {
  const ReviewCreate({required this.rating, this.comment});

  factory ReviewCreate.fromJson(Map<String, dynamic> json) => ReviewCreate(
        rating: (json['rating'] as num? ?? 0).toInt(),
        comment: json['comment']?.toString(),
      );

  final int rating;
  final String? comment;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'rating': rating,
        if (comment != null) 'comment': comment,
      };
}

class ReviewModerateRequest {
  const ReviewModerateRequest({required this.status});

  factory ReviewModerateRequest.fromJson(Map<String, dynamic> json) => ReviewModerateRequest(
        status: ((json['status'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
      );

  final Map<String, dynamic> status;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'status': status,
      };
}

class ReviewRead {
  const ReviewRead({required this.id, required this.bookingId, required this.userId, required this.reviewerName, required this.venueId, required this.rating, this.comment, required this.status, required this.createdAt});

  factory ReviewRead.fromJson(Map<String, dynamic> json) => ReviewRead(
        id: (json['id']?.toString() ?? ''),
        bookingId: (json['booking_id']?.toString() ?? ''),
        userId: (json['user_id']?.toString() ?? ''),
        reviewerName: (json['reviewer_name']?.toString() ?? ''),
        venueId: (json['venue_id']?.toString() ?? ''),
        rating: (json['rating'] as num? ?? 0).toInt(),
        comment: json['comment']?.toString(),
        status: (json['status']?.toString() ?? ''),
        createdAt: (json['created_at']?.toString() ?? ''),
      );

  final String id;
  final String bookingId;
  final String userId;
  final String reviewerName;
  final String venueId;
  final int rating;
  final String? comment;
  final String status;
  final String createdAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'booking_id': bookingId,
        'user_id': userId,
        'reviewer_name': reviewerName,
        'venue_id': venueId,
        'rating': rating,
        if (comment != null) 'comment': comment,
        'status': status,
        'created_at': createdAt,
      };
}

class RoleMatrixResponse {
  const RoleMatrixResponse({required this.roles, required this.permissions});

  factory RoleMatrixResponse.fromJson(Map<String, dynamic> json) => RoleMatrixResponse(
        roles: ((json['roles'] as List?)?.map((e) => RoleWithPermissionsRead.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <RoleWithPermissionsRead>[]),
        permissions: ((json['permissions'] as List?)?.map((e) => PermissionRead.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <PermissionRead>[]),
      );

  final List<RoleWithPermissionsRead> roles;
  final List<PermissionRead> permissions;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'roles': roles.map((e) => e.toJson()).toList(),
        'permissions': permissions.map((e) => e.toJson()).toList(),
      };
}

class RoleWithPermissionsRead {
  const RoleWithPermissionsRead({required this.id, required this.name, required this.displayName, this.description, required this.isSystem, required this.permissions, required this.createdAt, required this.updatedAt});

  factory RoleWithPermissionsRead.fromJson(Map<String, dynamic> json) => RoleWithPermissionsRead(
        id: (json['id']?.toString() ?? ''),
        name: (json['name']?.toString() ?? ''),
        displayName: (json['display_name']?.toString() ?? ''),
        description: json['description']?.toString(),
        isSystem: (json['is_system'] as bool? ?? false),
        permissions: ((json['permissions'] as List?)?.map((e) => e.toString()).toList() ?? <String>[]),
        createdAt: (json['created_at']?.toString() ?? ''),
        updatedAt: (json['updated_at']?.toString() ?? ''),
      );

  final String id;
  final String name;
  final String displayName;
  final String? description;
  final bool isSystem;
  final List<String> permissions;
  final String createdAt;
  final String updatedAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'display_name': displayName,
        if (description != null) 'description': description,
        'is_system': isSystem,
        'permissions': permissions,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };
}

class SLAInfoRead {
  const SLAInfoRead({required this.waitingHours, required this.slaHours, required this.isBreached, required this.label});

  factory SLAInfoRead.fromJson(Map<String, dynamic> json) => SLAInfoRead(
        waitingHours: (json['waiting_hours'] as num? ?? 0).toDouble(),
        slaHours: (json['sla_hours'] as num? ?? 0).toInt(),
        isBreached: (json['is_breached'] as bool? ?? false),
        label: (json['label']?.toString() ?? ''),
      );

  final double waitingHours;
  final int slaHours;
  final bool isBreached;
  final String label;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'waiting_hours': waitingHours,
        'sla_hours': slaHours,
        'is_breached': isBreached,
        'label': label,
      };
}

class SavedViewCreate {
  const SavedViewCreate({required this.name, this.filters});

  factory SavedViewCreate.fromJson(Map<String, dynamic> json) => SavedViewCreate(
        name: (json['name']?.toString() ?? ''),
        filters: (json['filters'] as Map?)?.cast<String, dynamic>(),
      );

  final String name;
  final Map<String, dynamic>? filters;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'name': name,
        if (filters != null) 'filters': filters,
      };
}

class SavedViewRead {
  const SavedViewRead({required this.id, required this.name, required this.filters, required this.createdAt});

  factory SavedViewRead.fromJson(Map<String, dynamic> json) => SavedViewRead(
        id: (json['id']?.toString() ?? ''),
        name: (json['name']?.toString() ?? ''),
        filters: ((json['filters'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        createdAt: (json['created_at']?.toString() ?? ''),
      );

  final String id;
  final String name;
  final Map<String, dynamic> filters;
  final String createdAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'filters': filters,
        'created_at': createdAt,
      };
}

class ScheduleBookingItem {
  const ScheduleBookingItem({required this.bookingId, required this.reference, required this.venueId, required this.venueName, required this.renterName, required this.title, required this.status, required this.startsAt, required this.endsAt, required this.attendees, required this.isInternal});

  factory ScheduleBookingItem.fromJson(Map<String, dynamic> json) => ScheduleBookingItem(
        bookingId: (json['booking_id']?.toString() ?? ''),
        reference: (json['reference']?.toString() ?? ''),
        venueId: (json['venue_id']?.toString() ?? ''),
        venueName: (json['venue_name']?.toString() ?? ''),
        renterName: (json['renter_name']?.toString() ?? ''),
        title: (json['title']?.toString() ?? ''),
        status: (json['status']?.toString() ?? ''),
        startsAt: (json['starts_at']?.toString() ?? ''),
        endsAt: (json['ends_at']?.toString() ?? ''),
        attendees: (json['attendees'] as num? ?? 0).toInt(),
        isInternal: (json['is_internal'] as bool? ?? false),
      );

  final String bookingId;
  final String reference;
  final String venueId;
  final String venueName;
  final String renterName;
  final String title;
  final String status;
  final String startsAt;
  final String endsAt;
  final int attendees;
  final bool isInternal;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'booking_id': bookingId,
        'reference': reference,
        'venue_id': venueId,
        'venue_name': venueName,
        'renter_name': renterName,
        'title': title,
        'status': status,
        'starts_at': startsAt,
        'ends_at': endsAt,
        'attendees': attendees,
        'is_internal': isInternal,
      };
}

class SelectedAddonRequest {
  const SelectedAddonRequest({required this.addonId, required this.qty});

  factory SelectedAddonRequest.fromJson(Map<String, dynamic> json) => SelectedAddonRequest(
        addonId: (json['addon_id']?.toString() ?? ''),
        qty: (json['qty'] as num? ?? 0).toInt(),
      );

  final String addonId;
  final int qty;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'addon_id': addonId,
        'qty': qty,
      };
}

class SettingRead {
  const SettingRead({required this.key, this.value, required this.version, required this.isPublic, required this.writePermission, required this.description, this.updatedAt});

  factory SettingRead.fromJson(Map<String, dynamic> json) => SettingRead(
        key: (json['key']?.toString() ?? ''),
        value: json['value'],
        version: (json['version'] as num? ?? 0).toInt(),
        isPublic: (json['is_public'] as bool? ?? false),
        writePermission: (json['write_permission']?.toString() ?? ''),
        description: (json['description']?.toString() ?? ''),
        updatedAt: json['updated_at']?.toString(),
      );

  final String key;
  final dynamic value;
  final int version;
  final bool isPublic;
  final String writePermission;
  final String description;
  final String? updatedAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'key': key,
        'value': value,
        'version': version,
        'is_public': isPublic,
        'write_permission': writePermission,
        'description': description,
        if (updatedAt != null) 'updated_at': updatedAt,
      };
}

class SettingUpdateRequest {
  const SettingUpdateRequest({this.value, this.changeNote});

  factory SettingUpdateRequest.fromJson(Map<String, dynamic> json) => SettingUpdateRequest(
        value: json['value'],
        changeNote: json['change_note']?.toString(),
      );

  final dynamic value;
  final String? changeNote;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'value': value,
        if (changeNote != null) 'change_note': changeNote,
      };
}

class SettingVersionRead {
  const SettingVersionRead({required this.id, required this.key, required this.version, this.value, this.changeNote, this.updatedBy, required this.createdAt});

  factory SettingVersionRead.fromJson(Map<String, dynamic> json) => SettingVersionRead(
        id: (json['id']?.toString() ?? ''),
        key: (json['key']?.toString() ?? ''),
        version: (json['version'] as num? ?? 0).toInt(),
        value: json['value'],
        changeNote: json['change_note']?.toString(),
        updatedBy: json['updated_by']?.toString(),
        createdAt: (json['created_at']?.toString() ?? ''),
      );

  final String id;
  final String key;
  final int version;
  final dynamic value;
  final String? changeNote;
  final String? updatedBy;
  final String createdAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'key': key,
        'version': version,
        'value': value,
        if (changeNote != null) 'change_note': changeNote,
        if (updatedBy != null) 'updated_by': updatedBy,
        'created_at': createdAt,
      };
}

class SingleChoiceFormField {
  const SingleChoiceFormField({required this.key, required this.label, this.help, this.requiredValue, this.order, this.section, this.visibleIf, this.mapsTo, required this.options, this.typeValue, this.defaultValue});

  factory SingleChoiceFormField.fromJson(Map<String, dynamic> json) => SingleChoiceFormField(
        key: (json['key']?.toString() ?? ''),
        label: (json['label']?.toString() ?? ''),
        help: json['help']?.toString(),
        requiredValue: json['required'] as bool?,
        order: (json['order'] as num?)?.toInt(),
        section: json['section']?.toString(),
        visibleIf: json['visible_if'] is Map ? VisibleIfCondition.fromJson((json['visible_if'] as Map).cast<String, dynamic>()) : null,
        mapsTo: json['maps_to']?.toString(),
        options: ((json['options'] as List?)?.map((e) => FormFieldOption.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <FormFieldOption>[]),
        typeValue: json['type']?.toString(),
        defaultValue: json['default']?.toString(),
      );

  final String key;
  final String label;
  final String? help;
  final bool? requiredValue;
  final int? order;
  final String? section;
  final VisibleIfCondition? visibleIf;
  final String? mapsTo;
  final List<FormFieldOption> options;
  final String? typeValue;
  final String? defaultValue;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'key': key,
        'label': label,
        if (help != null) 'help': help,
        if (requiredValue != null) 'required': requiredValue,
        if (order != null) 'order': order,
        if (section != null) 'section': section,
        if (visibleIf != null) 'visible_if': visibleIf?.toJson(),
        if (mapsTo != null) 'maps_to': mapsTo,
        'options': options.map((e) => e.toJson()).toList(),
        if (typeValue != null) 'type': typeValue,
        if (defaultValue != null) 'default': defaultValue,
      };
}

class SlaWaitingItem {
  const SlaWaitingItem({required this.bookingId, required this.reference, required this.venueId, required this.venueName, required this.renterName, required this.status, required this.needsPrincipal, required this.waitingHours, required this.slaHours, required this.submittedAt});

  factory SlaWaitingItem.fromJson(Map<String, dynamic> json) => SlaWaitingItem(
        bookingId: (json['booking_id']?.toString() ?? ''),
        reference: (json['reference']?.toString() ?? ''),
        venueId: (json['venue_id']?.toString() ?? ''),
        venueName: (json['venue_name']?.toString() ?? ''),
        renterName: (json['renter_name']?.toString() ?? ''),
        status: (json['status']?.toString() ?? ''),
        needsPrincipal: (json['needs_principal'] as bool? ?? false),
        waitingHours: (json['waiting_hours'] as num? ?? 0).toDouble(),
        slaHours: (json['sla_hours'] as num? ?? 0).toInt(),
        submittedAt: (json['submitted_at']?.toString() ?? ''),
      );

  final String bookingId;
  final String reference;
  final String venueId;
  final String venueName;
  final String renterName;
  final String status;
  final bool needsPrincipal;
  final double waitingHours;
  final int slaHours;
  final String submittedAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'booking_id': bookingId,
        'reference': reference,
        'venue_id': venueId,
        'venue_name': venueName,
        'renter_name': renterName,
        'status': status,
        'needs_principal': needsPrincipal,
        'waiting_hours': waitingHours,
        'sla_hours': slaHours,
        'submitted_at': submittedAt,
      };
}

class SliderFormField {
  const SliderFormField({required this.key, required this.label, this.help, this.requiredValue, this.order, this.section, this.visibleIf, this.mapsTo, this.typeValue, this.min, this.max, this.step, this.unit, this.defaultValue});

  factory SliderFormField.fromJson(Map<String, dynamic> json) => SliderFormField(
        key: (json['key']?.toString() ?? ''),
        label: (json['label']?.toString() ?? ''),
        help: json['help']?.toString(),
        requiredValue: json['required'] as bool?,
        order: (json['order'] as num?)?.toInt(),
        section: json['section']?.toString(),
        visibleIf: json['visible_if'] is Map ? VisibleIfCondition.fromJson((json['visible_if'] as Map).cast<String, dynamic>()) : null,
        mapsTo: json['maps_to']?.toString(),
        typeValue: json['type']?.toString(),
        min: (json['min'] as num?)?.toDouble(),
        max: (json['max'] as num?)?.toDouble(),
        step: (json['step'] as num?)?.toDouble(),
        unit: json['unit']?.toString(),
        defaultValue: (json['default'] as num?)?.toDouble(),
      );

  final String key;
  final String label;
  final String? help;
  final bool? requiredValue;
  final int? order;
  final String? section;
  final VisibleIfCondition? visibleIf;
  final String? mapsTo;
  final String? typeValue;
  final double? min;
  final double? max;
  final double? step;
  final String? unit;
  final double? defaultValue;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'key': key,
        'label': label,
        if (help != null) 'help': help,
        if (requiredValue != null) 'required': requiredValue,
        if (order != null) 'order': order,
        if (section != null) 'section': section,
        if (visibleIf != null) 'visible_if': visibleIf?.toJson(),
        if (mapsTo != null) 'maps_to': mapsTo,
        if (typeValue != null) 'type': typeValue,
        if (min != null) 'min': min,
        if (max != null) 'max': max,
        if (step != null) 'step': step,
        if (unit != null) 'unit': unit,
        if (defaultValue != null) 'default': defaultValue,
      };
}

class StaffBookingDetailRead {
  const StaffBookingDetailRead({required this.id, required this.reference, required this.venueId, required this.venueName, required this.venueCapacity, required this.renter, required this.renterType, required this.startsAt, required this.endsAt, required this.bufferMinutes, required this.status, required this.version, required this.totalPaise, required this.priceSnapshot, required this.eventDetails, required this.attendees, required this.needsPrincipal, this.assignedToRole, required this.escalationReasons, required this.escalationMatches, required this.approvalProgress, required this.automaticChecks, required this.conditions, this.conditionsAcknowledgedAt, this.paymentDeadline, this.holdExpiresAt, required this.addons, required this.documents, required this.renterHistory, required this.timeline, required this.notes, required this.callLogs, required this.sla, this.submittedAt, this.confirmedAt, required this.createdAt});

  factory StaffBookingDetailRead.fromJson(Map<String, dynamic> json) => StaffBookingDetailRead(
        id: (json['id']?.toString() ?? ''),
        reference: (json['reference']?.toString() ?? ''),
        venueId: (json['venue_id']?.toString() ?? ''),
        venueName: (json['venue_name']?.toString() ?? ''),
        venueCapacity: (json['venue_capacity'] as num? ?? 0).toInt(),
        renter: RenterSummaryRead.fromJson((json['renter'] as Map? ?? const <String, dynamic>{}).cast<String, dynamic>()),
        renterType: (json['renter_type']?.toString() ?? ''),
        startsAt: (json['starts_at']?.toString() ?? ''),
        endsAt: (json['ends_at']?.toString() ?? ''),
        bufferMinutes: (json['buffer_minutes'] as num? ?? 0).toInt(),
        status: (json['status']?.toString() ?? ''),
        version: (json['version'] as num? ?? 0).toInt(),
        totalPaise: (json['total_paise'] as num? ?? 0).toInt(),
        priceSnapshot: ((json['price_snapshot'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        eventDetails: ((json['event_details'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        attendees: (json['attendees'] as num? ?? 0).toInt(),
        needsPrincipal: (json['needs_principal'] as bool? ?? false),
        assignedToRole: json['assigned_to_role']?.toString(),
        escalationReasons: ((json['escalation_reasons'] as List?)?.map((e) => e.toString()).toList() ?? <String>[]),
        escalationMatches: ((json['escalation_matches'] as List?)?.map((e) => (e as Map).cast<String, dynamic>()).toList() ?? <Map<String, dynamic>>[]),
        approvalProgress: ApprovalProgressRead.fromJson((json['approval_progress'] as Map? ?? const <String, dynamic>{}).cast<String, dynamic>()),
        automaticChecks: ((json['automatic_checks'] as List?)?.map((e) => AutomaticCheckRead.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <AutomaticCheckRead>[]),
        conditions: ((json['conditions'] as List?)?.map((e) => e.toString()).toList() ?? <String>[]),
        conditionsAcknowledgedAt: json['conditions_acknowledged_at']?.toString(),
        paymentDeadline: json['payment_deadline']?.toString(),
        holdExpiresAt: json['hold_expires_at']?.toString(),
        addons: ((json['addons'] as List?)?.map((e) => (e as Map).cast<String, dynamic>()).toList() ?? <Map<String, dynamic>>[]),
        documents: ((json['documents'] as List?)?.map((e) => StaffBookingDocumentRead.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <StaffBookingDocumentRead>[]),
        renterHistory: RenterHistoryRead.fromJson((json['renter_history'] as Map? ?? const <String, dynamic>{}).cast<String, dynamic>()),
        timeline: ((json['timeline'] as List?)?.map((e) => StaffBookingEventRead.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <StaffBookingEventRead>[]),
        notes: ((json['notes'] as List?)?.map((e) => StaffBookingEventRead.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <StaffBookingEventRead>[]),
        callLogs: ((json['call_logs'] as List?)?.map((e) => StaffBookingEventRead.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <StaffBookingEventRead>[]),
        sla: SLAInfoRead.fromJson((json['sla'] as Map? ?? const <String, dynamic>{}).cast<String, dynamic>()),
        submittedAt: json['submitted_at']?.toString(),
        confirmedAt: json['confirmed_at']?.toString(),
        createdAt: (json['created_at']?.toString() ?? ''),
      );

  final String id;
  final String reference;
  final String venueId;
  final String venueName;
  final int venueCapacity;
  final RenterSummaryRead renter;
  final String renterType;
  final String startsAt;
  final String endsAt;
  final int bufferMinutes;
  final String status;
  final int version;
  final int totalPaise;
  final Map<String, dynamic> priceSnapshot;
  final Map<String, dynamic> eventDetails;
  final int attendees;
  final bool needsPrincipal;
  final String? assignedToRole;
  final List<String> escalationReasons;
  final List<Map<String, dynamic>> escalationMatches;
  final ApprovalProgressRead approvalProgress;
  final List<AutomaticCheckRead> automaticChecks;
  final List<String> conditions;
  final String? conditionsAcknowledgedAt;
  final String? paymentDeadline;
  final String? holdExpiresAt;
  final List<Map<String, dynamic>> addons;
  final List<StaffBookingDocumentRead> documents;
  final RenterHistoryRead renterHistory;
  final List<StaffBookingEventRead> timeline;
  final List<StaffBookingEventRead> notes;
  final List<StaffBookingEventRead> callLogs;
  final SLAInfoRead sla;
  final String? submittedAt;
  final String? confirmedAt;
  final String createdAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'reference': reference,
        'venue_id': venueId,
        'venue_name': venueName,
        'venue_capacity': venueCapacity,
        'renter': renter.toJson(),
        'renter_type': renterType,
        'starts_at': startsAt,
        'ends_at': endsAt,
        'buffer_minutes': bufferMinutes,
        'status': status,
        'version': version,
        'total_paise': totalPaise,
        'price_snapshot': priceSnapshot,
        'event_details': eventDetails,
        'attendees': attendees,
        'needs_principal': needsPrincipal,
        if (assignedToRole != null) 'assigned_to_role': assignedToRole,
        'escalation_reasons': escalationReasons,
        'escalation_matches': escalationMatches,
        'approval_progress': approvalProgress.toJson(),
        'automatic_checks': automaticChecks.map((e) => e.toJson()).toList(),
        'conditions': conditions,
        if (conditionsAcknowledgedAt != null) 'conditions_acknowledged_at': conditionsAcknowledgedAt,
        if (paymentDeadline != null) 'payment_deadline': paymentDeadline,
        if (holdExpiresAt != null) 'hold_expires_at': holdExpiresAt,
        'addons': addons,
        'documents': documents.map((e) => e.toJson()).toList(),
        'renter_history': renterHistory.toJson(),
        'timeline': timeline.map((e) => e.toJson()).toList(),
        'notes': notes.map((e) => e.toJson()).toList(),
        'call_logs': callLogs.map((e) => e.toJson()).toList(),
        'sla': sla.toJson(),
        if (submittedAt != null) 'submitted_at': submittedAt,
        if (confirmedAt != null) 'confirmed_at': confirmedAt,
        'created_at': createdAt,
      };
}

class StaffBookingDocumentRead {
  const StaffBookingDocumentRead({required this.id, required this.kind, required this.filename, required this.mime, required this.size, required this.status, required this.previewUrl});

  factory StaffBookingDocumentRead.fromJson(Map<String, dynamic> json) => StaffBookingDocumentRead(
        id: (json['id']?.toString() ?? ''),
        kind: (json['kind']?.toString() ?? ''),
        filename: (json['filename']?.toString() ?? ''),
        mime: (json['mime']?.toString() ?? ''),
        size: (json['size'] as num? ?? 0).toInt(),
        status: (json['status']?.toString() ?? ''),
        previewUrl: (json['preview_url']?.toString() ?? ''),
      );

  final String id;
  final String kind;
  final String filename;
  final String mime;
  final int size;
  final String status;
  final String previewUrl;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'kind': kind,
        'filename': filename,
        'mime': mime,
        'size': size,
        'status': status,
        'preview_url': previewUrl,
      };
}

class StaffBookingEventRead {
  const StaffBookingEventRead({required this.id, this.actorId, this.actorName, required this.typeValue, this.fromStatus, this.toStatus, this.note, this.metadata, required this.createdAt});

  factory StaffBookingEventRead.fromJson(Map<String, dynamic> json) => StaffBookingEventRead(
        id: (json['id']?.toString() ?? ''),
        actorId: json['actor_id']?.toString(),
        actorName: json['actor_name']?.toString(),
        typeValue: (json['type']?.toString() ?? ''),
        fromStatus: json['from_status']?.toString(),
        toStatus: json['to_status']?.toString(),
        note: json['note']?.toString(),
        metadata: (json['metadata'] as Map?)?.cast<String, dynamic>(),
        createdAt: (json['created_at']?.toString() ?? ''),
      );

  final String id;
  final String? actorId;
  final String? actorName;
  final String typeValue;
  final String? fromStatus;
  final String? toStatus;
  final String? note;
  final Map<String, dynamic>? metadata;
  final String createdAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        if (actorId != null) 'actor_id': actorId,
        if (actorName != null) 'actor_name': actorName,
        'type': typeValue,
        if (fromStatus != null) 'from_status': fromStatus,
        if (toStatus != null) 'to_status': toStatus,
        if (note != null) 'note': note,
        if (metadata != null) 'metadata': metadata,
        'created_at': createdAt,
      };
}

class StaffBookingSummaryRead {
  const StaffBookingSummaryRead({required this.id, required this.reference, required this.venueId, required this.venueName, required this.userId, required this.renterName, required this.renterType, this.organisation, required this.startsAt, required this.endsAt, required this.status, required this.version, required this.totalPaise, required this.attendees, required this.needsPrincipal, this.assignedToRole, this.eventTitle, this.submittedAt, required this.createdAt, required this.sla});

  factory StaffBookingSummaryRead.fromJson(Map<String, dynamic> json) => StaffBookingSummaryRead(
        id: (json['id']?.toString() ?? ''),
        reference: (json['reference']?.toString() ?? ''),
        venueId: (json['venue_id']?.toString() ?? ''),
        venueName: (json['venue_name']?.toString() ?? ''),
        userId: (json['user_id']?.toString() ?? ''),
        renterName: (json['renter_name']?.toString() ?? ''),
        renterType: (json['renter_type']?.toString() ?? ''),
        organisation: json['organisation']?.toString(),
        startsAt: (json['starts_at']?.toString() ?? ''),
        endsAt: (json['ends_at']?.toString() ?? ''),
        status: (json['status']?.toString() ?? ''),
        version: (json['version'] as num? ?? 0).toInt(),
        totalPaise: (json['total_paise'] as num? ?? 0).toInt(),
        attendees: (json['attendees'] as num? ?? 0).toInt(),
        needsPrincipal: (json['needs_principal'] as bool? ?? false),
        assignedToRole: json['assigned_to_role']?.toString(),
        eventTitle: json['event_title']?.toString(),
        submittedAt: json['submitted_at']?.toString(),
        createdAt: (json['created_at']?.toString() ?? ''),
        sla: SLAInfoRead.fromJson((json['sla'] as Map? ?? const <String, dynamic>{}).cast<String, dynamic>()),
      );

  final String id;
  final String reference;
  final String venueId;
  final String venueName;
  final String userId;
  final String renterName;
  final String renterType;
  final String? organisation;
  final String startsAt;
  final String endsAt;
  final String status;
  final int version;
  final int totalPaise;
  final int attendees;
  final bool needsPrincipal;
  final String? assignedToRole;
  final String? eventTitle;
  final String? submittedAt;
  final String createdAt;
  final SLAInfoRead sla;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'reference': reference,
        'venue_id': venueId,
        'venue_name': venueName,
        'user_id': userId,
        'renter_name': renterName,
        'renter_type': renterType,
        if (organisation != null) 'organisation': organisation,
        'starts_at': startsAt,
        'ends_at': endsAt,
        'status': status,
        'version': version,
        'total_paise': totalPaise,
        'attendees': attendees,
        'needs_principal': needsPrincipal,
        if (assignedToRole != null) 'assigned_to_role': assignedToRole,
        if (eventTitle != null) 'event_title': eventTitle,
        if (submittedAt != null) 'submitted_at': submittedAt,
        'created_at': createdAt,
        'sla': sla.toJson(),
      };
}

class StaffCalendarResponse {
  const StaffCalendarResponse({required this.fromAt, required this.toAt, required this.events});

  factory StaffCalendarResponse.fromJson(Map<String, dynamic> json) => StaffCalendarResponse(
        fromAt: (json['from_at']?.toString() ?? ''),
        toAt: (json['to_at']?.toString() ?? ''),
        events: ((json['events'] as List?)?.map((e) => CalendarEventRead.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <CalendarEventRead>[]),
      );

  final String fromAt;
  final String toAt;
  final List<CalendarEventRead> events;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'from_at': fromAt,
        'to_at': toAt,
        'events': events.map((e) => e.toJson()).toList(),
      };
}

class StaffLoginChallengeResponse {
  const StaffLoginChallengeResponse({this.twoFactorRequired, required this.tempToken, required this.totpEnrolled, required this.methods});

  factory StaffLoginChallengeResponse.fromJson(Map<String, dynamic> json) => StaffLoginChallengeResponse(
        twoFactorRequired: json['two_factor_required'] as bool?,
        tempToken: (json['temp_token']?.toString() ?? ''),
        totpEnrolled: (json['totp_enrolled'] as bool? ?? false),
        methods: ((json['methods'] as List?)?.map((e) => e.toString()).toList() ?? <String>[]),
      );

  final bool? twoFactorRequired;
  final String tempToken;
  final bool totpEnrolled;
  final List<String> methods;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (twoFactorRequired != null) 'two_factor_required': twoFactorRequired,
        'temp_token': tempToken,
        'totp_enrolled': totpEnrolled,
        'methods': methods,
      };
}

class StaffLoginRequest {
  const StaffLoginRequest({required this.email, required this.password});

  factory StaffLoginRequest.fromJson(Map<String, dynamic> json) => StaffLoginRequest(
        email: (json['email']?.toString() ?? ''),
        password: (json['password']?.toString() ?? ''),
      );

  final String email;
  final String password;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'email': email,
        'password': password,
      };
}

class StaffMeResponse {
  const StaffMeResponse({required this.user, required this.roles, required this.permissions, this.assignedVenueIds, required this.navigation});

  factory StaffMeResponse.fromJson(Map<String, dynamic> json) => StaffMeResponse(
        user: StaffProfileSummary.fromJson((json['user'] as Map? ?? const <String, dynamic>{}).cast<String, dynamic>()),
        roles: ((json['roles'] as List?)?.map((e) => e.toString()).toList() ?? <String>[]),
        permissions: ((json['permissions'] as List?)?.map((e) => e.toString()).toList() ?? <String>[]),
        assignedVenueIds: (json['assigned_venue_ids'] as List?)?.map((e) => e.toString()).toList(),
        navigation: ((json['navigation'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
      );

  final StaffProfileSummary user;
  final List<String> roles;
  final List<String> permissions;
  final List<String>? assignedVenueIds;
  final Map<String, dynamic> navigation;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'user': user.toJson(),
        'roles': roles,
        'permissions': permissions,
        if (assignedVenueIds != null) 'assigned_venue_ids': assignedVenueIds,
        'navigation': navigation,
      };
}

class StaffPasswordResetConfirmRequest {
  const StaffPasswordResetConfirmRequest({required this.email, required this.code, required this.newPassword});

  factory StaffPasswordResetConfirmRequest.fromJson(Map<String, dynamic> json) => StaffPasswordResetConfirmRequest(
        email: (json['email']?.toString() ?? ''),
        code: (json['code']?.toString() ?? ''),
        newPassword: (json['new_password']?.toString() ?? ''),
      );

  final String email;
  final String code;
  final String newPassword;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'email': email,
        'code': code,
        'new_password': newPassword,
      };
}

class StaffPasswordResetRequest {
  const StaffPasswordResetRequest({required this.email});

  factory StaffPasswordResetRequest.fromJson(Map<String, dynamic> json) => StaffPasswordResetRequest(
        email: (json['email']?.toString() ?? ''),
      );

  final String email;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'email': email,
      };
}

class StaffProfileSummary {
  const StaffProfileSummary({required this.id, required this.name, this.email, this.phone, required this.roleType, required this.isVerified, required this.locale});

  factory StaffProfileSummary.fromJson(Map<String, dynamic> json) => StaffProfileSummary(
        id: (json['id']?.toString() ?? ''),
        name: (json['name']?.toString() ?? ''),
        email: json['email']?.toString(),
        phone: json['phone']?.toString(),
        roleType: (json['role_type']?.toString() ?? ''),
        isVerified: (json['is_verified'] as bool? ?? false),
        locale: (json['locale']?.toString() ?? ''),
      );

  final String id;
  final String name;
  final String? email;
  final String? phone;
  final String roleType;
  final bool isVerified;
  final String locale;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        if (email != null) 'email': email,
        if (phone != null) 'phone': phone,
        'role_type': roleType,
        'is_verified': isVerified,
        'locale': locale,
      };
}

class StaffTwoFactorEmailRequest {
  const StaffTwoFactorEmailRequest({required this.tempToken});

  factory StaffTwoFactorEmailRequest.fromJson(Map<String, dynamic> json) => StaffTwoFactorEmailRequest(
        tempToken: (json['temp_token']?.toString() ?? ''),
      );

  final String tempToken;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'temp_token': tempToken,
      };
}

class StaffTwoFactorVerifyRequest {
  const StaffTwoFactorVerifyRequest({required this.tempToken, required this.code});

  factory StaffTwoFactorVerifyRequest.fromJson(Map<String, dynamic> json) => StaffTwoFactorVerifyRequest(
        tempToken: (json['temp_token']?.toString() ?? ''),
        code: (json['code']?.toString() ?? ''),
      );

  final String tempToken;
  final String code;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'temp_token': tempToken,
        'code': code,
      };
}

class StreamTokenResponse {
  const StreamTokenResponse({required this.token, required this.expiresIn, required this.expiresAt, required this.streamUrl});

  factory StreamTokenResponse.fromJson(Map<String, dynamic> json) => StreamTokenResponse(
        token: (json['token']?.toString() ?? ''),
        expiresIn: (json['expires_in'] as num? ?? 0).toInt(),
        expiresAt: (json['expires_at']?.toString() ?? ''),
        streamUrl: (json['stream_url']?.toString() ?? ''),
      );

  final String token;
  final int expiresIn;
  final String expiresAt;
  final String streamUrl;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'token': token,
        'expires_in': expiresIn,
        'expires_at': expiresAt,
        'stream_url': streamUrl,
      };
}

class SuggestedAddon {
  const SuggestedAddon({required this.addonId, required this.slug, required this.name, required this.unit, required this.qty, required this.unitPricePaise, required this.totalPaise});

  factory SuggestedAddon.fromJson(Map<String, dynamic> json) => SuggestedAddon(
        addonId: (json['addon_id']?.toString() ?? ''),
        slug: (json['slug']?.toString() ?? ''),
        name: (json['name']?.toString() ?? ''),
        unit: (json['unit']?.toString() ?? ''),
        qty: (json['qty'] as num? ?? 0).toInt(),
        unitPricePaise: (json['unit_price_paise'] as num? ?? 0).toInt(),
        totalPaise: (json['total_paise'] as num? ?? 0).toInt(),
      );

  final String addonId;
  final String slug;
  final String name;
  final String unit;
  final int qty;
  final int unitPricePaise;
  final int totalPaise;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'addon_id': addonId,
        'slug': slug,
        'name': name,
        'unit': unit,
        'qty': qty,
        'unit_price_paise': unitPricePaise,
        'total_paise': totalPaise,
      };
}

class TaxBreakdownLine {
  const TaxBreakdownLine({required this.key, required this.label, required this.sac, required this.ratePercent, required this.taxablePaise, required this.cgstPaise, required this.sgstPaise, required this.igstPaise, required this.totalTaxPaise});

  factory TaxBreakdownLine.fromJson(Map<String, dynamic> json) => TaxBreakdownLine(
        key: (json['key']?.toString() ?? ''),
        label: (json['label']?.toString() ?? ''),
        sac: (json['sac']?.toString() ?? ''),
        ratePercent: (json['rate_percent'] as num? ?? 0).toInt(),
        taxablePaise: (json['taxable_paise'] as num? ?? 0).toInt(),
        cgstPaise: (json['cgst_paise'] as num? ?? 0).toInt(),
        sgstPaise: (json['sgst_paise'] as num? ?? 0).toInt(),
        igstPaise: (json['igst_paise'] as num? ?? 0).toInt(),
        totalTaxPaise: (json['total_tax_paise'] as num? ?? 0).toInt(),
      );

  final String key;
  final String label;
  final String sac;
  final int ratePercent;
  final int taxablePaise;
  final int cgstPaise;
  final int sgstPaise;
  final int igstPaise;
  final int totalTaxPaise;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'key': key,
        'label': label,
        'sac': sac,
        'rate_percent': ratePercent,
        'taxable_paise': taxablePaise,
        'cgst_paise': cgstPaise,
        'sgst_paise': sgstPaise,
        'igst_paise': igstPaise,
        'total_tax_paise': totalTaxPaise,
      };
}

class TextFormField {
  const TextFormField({required this.key, required this.label, this.help, this.requiredValue, this.order, this.section, this.visibleIf, this.mapsTo, this.typeValue, this.placeholder, this.minLength, this.maxLength, this.defaultValue});

  factory TextFormField.fromJson(Map<String, dynamic> json) => TextFormField(
        key: (json['key']?.toString() ?? ''),
        label: (json['label']?.toString() ?? ''),
        help: json['help']?.toString(),
        requiredValue: json['required'] as bool?,
        order: (json['order'] as num?)?.toInt(),
        section: json['section']?.toString(),
        visibleIf: json['visible_if'] is Map ? VisibleIfCondition.fromJson((json['visible_if'] as Map).cast<String, dynamic>()) : null,
        mapsTo: json['maps_to']?.toString(),
        typeValue: json['type']?.toString(),
        placeholder: json['placeholder']?.toString(),
        minLength: (json['min_length'] as num?)?.toInt(),
        maxLength: (json['max_length'] as num?)?.toInt(),
        defaultValue: json['default']?.toString(),
      );

  final String key;
  final String label;
  final String? help;
  final bool? requiredValue;
  final int? order;
  final String? section;
  final VisibleIfCondition? visibleIf;
  final String? mapsTo;
  final String? typeValue;
  final String? placeholder;
  final int? minLength;
  final int? maxLength;
  final String? defaultValue;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'key': key,
        'label': label,
        if (help != null) 'help': help,
        if (requiredValue != null) 'required': requiredValue,
        if (order != null) 'order': order,
        if (section != null) 'section': section,
        if (visibleIf != null) 'visible_if': visibleIf?.toJson(),
        if (mapsTo != null) 'maps_to': mapsTo,
        if (typeValue != null) 'type': typeValue,
        if (placeholder != null) 'placeholder': placeholder,
        if (minLength != null) 'min_length': minLength,
        if (maxLength != null) 'max_length': maxLength,
        if (defaultValue != null) 'default': defaultValue,
      };
}

class ToggleFormField {
  const ToggleFormField({required this.key, required this.label, this.help, this.requiredValue, this.order, this.section, this.visibleIf, this.mapsTo, this.typeValue, this.defaultValue});

  factory ToggleFormField.fromJson(Map<String, dynamic> json) => ToggleFormField(
        key: (json['key']?.toString() ?? ''),
        label: (json['label']?.toString() ?? ''),
        help: json['help']?.toString(),
        requiredValue: json['required'] as bool?,
        order: (json['order'] as num?)?.toInt(),
        section: json['section']?.toString(),
        visibleIf: json['visible_if'] is Map ? VisibleIfCondition.fromJson((json['visible_if'] as Map).cast<String, dynamic>()) : null,
        mapsTo: json['maps_to']?.toString(),
        typeValue: json['type']?.toString(),
        defaultValue: json['default'] as bool?,
      );

  final String key;
  final String label;
  final String? help;
  final bool? requiredValue;
  final int? order;
  final String? section;
  final VisibleIfCondition? visibleIf;
  final String? mapsTo;
  final String? typeValue;
  final bool? defaultValue;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'key': key,
        'label': label,
        if (help != null) 'help': help,
        if (requiredValue != null) 'required': requiredValue,
        if (order != null) 'order': order,
        if (section != null) 'section': section,
        if (visibleIf != null) 'visible_if': visibleIf?.toJson(),
        if (mapsTo != null) 'maps_to': mapsTo,
        if (typeValue != null) 'type': typeValue,
        if (defaultValue != null) 'default': defaultValue,
      };
}

class TokenSessionResponse {
  const TokenSessionResponse({required this.accessToken, required this.refreshToken, this.tokenType, required this.expiresAt, required this.user, this.needsPasswordSetup});

  factory TokenSessionResponse.fromJson(Map<String, dynamic> json) => TokenSessionResponse(
        accessToken: (json['access_token']?.toString() ?? ''),
        refreshToken: (json['refresh_token']?.toString() ?? ''),
        tokenType: json['token_type']?.toString(),
        expiresAt: (json['expires_at']?.toString() ?? ''),
        user: AuthUserSummary.fromJson((json['user'] as Map? ?? const <String, dynamic>{}).cast<String, dynamic>()),
        needsPasswordSetup: json['needs_password_setup'] as bool?,
      );

  final String accessToken;
  final String refreshToken;
  final String? tokenType;
  final String expiresAt;
  final AuthUserSummary user;
  final bool? needsPasswordSetup;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'access_token': accessToken,
        'refresh_token': refreshToken,
        if (tokenType != null) 'token_type': tokenType,
        'expires_at': expiresAt,
        'user': user.toJson(),
        if (needsPasswordSetup != null) 'needs_password_setup': needsPasswordSetup,
      };
}

class TotpConfirmRequest {
  const TotpConfirmRequest({required this.code});

  factory TotpConfirmRequest.fromJson(Map<String, dynamic> json) => TotpConfirmRequest(
        code: (json['code']?.toString() ?? ''),
      );

  final String code;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'code': code,
      };
}

class TotpConfirmResponse {
  const TotpConfirmResponse({this.enabled, required this.recoveryCodes});

  factory TotpConfirmResponse.fromJson(Map<String, dynamic> json) => TotpConfirmResponse(
        enabled: json['enabled'] as bool?,
        recoveryCodes: ((json['recovery_codes'] as List?)?.map((e) => e.toString()).toList() ?? <String>[]),
      );

  final bool? enabled;
  final List<String> recoveryCodes;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (enabled != null) 'enabled': enabled,
        'recovery_codes': recoveryCodes,
      };
}

class TotpEnrollResponse {
  const TotpEnrollResponse({required this.secret, required this.provisioningUri, required this.qrDataUri});

  factory TotpEnrollResponse.fromJson(Map<String, dynamic> json) => TotpEnrollResponse(
        secret: (json['secret']?.toString() ?? ''),
        provisioningUri: (json['provisioning_uri']?.toString() ?? ''),
        qrDataUri: (json['qr_data_uri']?.toString() ?? ''),
      );

  final String secret;
  final String provisioningUri;
  final String qrDataUri;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'secret': secret,
        'provisioning_uri': provisioningUri,
        'qr_data_uri': qrDataUri,
      };
}

class UnavailableVenueReason {
  const UnavailableVenueReason({required this.venueId, required this.code, required this.reason});

  factory UnavailableVenueReason.fromJson(Map<String, dynamic> json) => UnavailableVenueReason(
        venueId: (json['venue_id']?.toString() ?? ''),
        code: (json['code']?.toString() ?? ''),
        reason: (json['reason']?.toString() ?? ''),
      );

  final String venueId;
  final String code;
  final String reason;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'venue_id': venueId,
        'code': code,
        'reason': reason,
      };
}

class UndoDecisionRequest {
  const UndoDecisionRequest({required this.undoToken});

  factory UndoDecisionRequest.fromJson(Map<String, dynamic> json) => UndoDecisionRequest(
        undoToken: (json['undo_token']?.toString() ?? ''),
      );

  final String undoToken;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'undo_token': undoToken,
      };
}

class UpdateRolePermissionsRequest {
  const UpdateRolePermissionsRequest({required this.permissions});

  factory UpdateRolePermissionsRequest.fromJson(Map<String, dynamic> json) => UpdateRolePermissionsRequest(
        permissions: ((json['permissions'] as List?)?.map((e) => e.toString()).toList() ?? <String>[]),
      );

  final List<String> permissions;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'permissions': permissions,
      };
}

class UrlFormField {
  const UrlFormField({required this.key, required this.label, this.help, this.requiredValue, this.order, this.section, this.visibleIf, this.mapsTo, this.typeValue, this.placeholder, this.defaultValue});

  factory UrlFormField.fromJson(Map<String, dynamic> json) => UrlFormField(
        key: (json['key']?.toString() ?? ''),
        label: (json['label']?.toString() ?? ''),
        help: json['help']?.toString(),
        requiredValue: json['required'] as bool?,
        order: (json['order'] as num?)?.toInt(),
        section: json['section']?.toString(),
        visibleIf: json['visible_if'] is Map ? VisibleIfCondition.fromJson((json['visible_if'] as Map).cast<String, dynamic>()) : null,
        mapsTo: json['maps_to']?.toString(),
        typeValue: json['type']?.toString(),
        placeholder: json['placeholder']?.toString(),
        defaultValue: json['default']?.toString(),
      );

  final String key;
  final String label;
  final String? help;
  final bool? requiredValue;
  final int? order;
  final String? section;
  final VisibleIfCondition? visibleIf;
  final String? mapsTo;
  final String? typeValue;
  final String? placeholder;
  final String? defaultValue;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'key': key,
        'label': label,
        if (help != null) 'help': help,
        if (requiredValue != null) 'required': requiredValue,
        if (order != null) 'order': order,
        if (section != null) 'section': section,
        if (visibleIf != null) 'visible_if': visibleIf?.toJson(),
        if (mapsTo != null) 'maps_to': mapsTo,
        if (typeValue != null) 'type': typeValue,
        if (placeholder != null) 'placeholder': placeholder,
        if (defaultValue != null) 'default': defaultValue,
      };
}

class ValidationError {
  const ValidationError({required this.loc, required this.msg, required this.typeValue, this.input, this.ctx});

  factory ValidationError.fromJson(Map<String, dynamic> json) => ValidationError(
        loc: ((json['loc'] as List?)?.map((e) => e).toList() ?? <dynamic>[]),
        msg: (json['msg']?.toString() ?? ''),
        typeValue: (json['type']?.toString() ?? ''),
        input: json['input'],
        ctx: (json['ctx'] as Map?)?.cast<String, dynamic>(),
      );

  final List<dynamic> loc;
  final String msg;
  final String typeValue;
  final dynamic input;
  final Map<String, dynamic>? ctx;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'loc': loc,
        'msg': msg,
        'type': typeValue,
        'input': input,
        if (ctx != null) 'ctx': ctx,
      };
}

class VenueAddonItem {
  const VenueAddonItem({required this.addonId, this.priceOverridePaise, this.maxQtyOverride, this.isIncluded});

  factory VenueAddonItem.fromJson(Map<String, dynamic> json) => VenueAddonItem(
        addonId: (json['addon_id']?.toString() ?? ''),
        priceOverridePaise: (json['price_override_paise'] as num?)?.toInt(),
        maxQtyOverride: (json['max_qty_override'] as num?)?.toInt(),
        isIncluded: json['is_included'] as bool?,
      );

  final String addonId;
  final int? priceOverridePaise;
  final int? maxQtyOverride;
  final bool? isIncluded;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'addon_id': addonId,
        if (priceOverridePaise != null) 'price_override_paise': priceOverridePaise,
        if (maxQtyOverride != null) 'max_qty_override': maxQtyOverride,
        if (isIncluded != null) 'is_included': isIncluded,
      };
}

class VenueAddonRead {
  const VenueAddonRead({required this.id, required this.slug, required this.name, this.description, this.icon, this.photoUrl, required this.unit, required this.pricePaise, required this.basePricePaise, this.priceOverridePaise, required this.minQty, required this.maxQty, this.stock, this.availableStock, required this.isIncluded, required this.defaultTags});

  factory VenueAddonRead.fromJson(Map<String, dynamic> json) => VenueAddonRead(
        id: (json['id']?.toString() ?? ''),
        slug: (json['slug']?.toString() ?? ''),
        name: (json['name']?.toString() ?? ''),
        description: json['description']?.toString(),
        icon: json['icon']?.toString(),
        photoUrl: json['photo_url']?.toString(),
        unit: (json['unit']?.toString() ?? ''),
        pricePaise: (json['price_paise'] as num? ?? 0).toInt(),
        basePricePaise: (json['base_price_paise'] as num? ?? 0).toInt(),
        priceOverridePaise: (json['price_override_paise'] as num?)?.toInt(),
        minQty: (json['min_qty'] as num? ?? 0).toInt(),
        maxQty: (json['max_qty'] as num? ?? 0).toInt(),
        stock: (json['stock'] as num?)?.toInt(),
        availableStock: (json['available_stock'] as num?)?.toInt(),
        isIncluded: (json['is_included'] as bool? ?? false),
        defaultTags: ((json['default_tags'] as List?)?.map((e) => e.toString()).toList() ?? <String>[]),
      );

  final String id;
  final String slug;
  final String name;
  final String? description;
  final String? icon;
  final String? photoUrl;
  final String unit;
  final int pricePaise;
  final int basePricePaise;
  final int? priceOverridePaise;
  final int minQty;
  final int maxQty;
  final int? stock;
  final int? availableStock;
  final bool isIncluded;
  final List<String> defaultTags;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'slug': slug,
        'name': name,
        if (description != null) 'description': description,
        if (icon != null) 'icon': icon,
        if (photoUrl != null) 'photo_url': photoUrl,
        'unit': unit,
        'price_paise': pricePaise,
        'base_price_paise': basePricePaise,
        if (priceOverridePaise != null) 'price_override_paise': priceOverridePaise,
        'min_qty': minQty,
        'max_qty': maxQty,
        if (stock != null) 'stock': stock,
        if (availableStock != null) 'available_stock': availableStock,
        'is_included': isIncluded,
        'default_tags': defaultTags,
      };
}

class VenueAddonsReplaceRequest {
  const VenueAddonsReplaceRequest({required this.items});

  factory VenueAddonsReplaceRequest.fromJson(Map<String, dynamic> json) => VenueAddonsReplaceRequest(
        items: ((json['items'] as List?)?.map((e) => VenueAddonItem.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <VenueAddonItem>[]),
      );

  final List<VenueAddonItem> items;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'items': items.map((e) => e.toJson()).toList(),
      };
}

class VenueAvailabilityResponse {
  const VenueAvailabilityResponse({required this.venueId, this.timezone, required this.granularity, required this.bufferMinutes, required this.minLeadHours, required this.maxAdvanceDays, required this.maxDurationHours, required this.earliestBookableAt, required this.advanceWindowEndsAt, required this.operatingHours, required this.blackoutDates, required this.days});

  factory VenueAvailabilityResponse.fromJson(Map<String, dynamic> json) => VenueAvailabilityResponse(
        venueId: (json['venue_id']?.toString() ?? ''),
        timezone: json['timezone']?.toString(),
        granularity: (json['granularity']?.toString() ?? ''),
        bufferMinutes: (json['buffer_minutes'] as num? ?? 0).toInt(),
        minLeadHours: (json['min_lead_hours'] as num? ?? 0).toInt(),
        maxAdvanceDays: (json['max_advance_days'] as num? ?? 0).toInt(),
        maxDurationHours: (json['max_duration_hours'] as num? ?? 0).toInt(),
        earliestBookableAt: (json['earliest_bookable_at']?.toString() ?? ''),
        advanceWindowEndsAt: (json['advance_window_ends_at']?.toString() ?? ''),
        operatingHours: ((json['operating_hours'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        blackoutDates: ((json['blackout_dates'] as List?)?.map((e) => e.toString()).toList() ?? <String>[]),
        days: ((json['days'] as List?)?.map((e) => DayAvailabilityRead.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <DayAvailabilityRead>[]),
      );

  final String venueId;
  final String? timezone;
  final String granularity;
  final int bufferMinutes;
  final int minLeadHours;
  final int maxAdvanceDays;
  final int maxDurationHours;
  final String earliestBookableAt;
  final String advanceWindowEndsAt;
  final Map<String, dynamic> operatingHours;
  final List<String> blackoutDates;
  final List<DayAvailabilityRead> days;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'venue_id': venueId,
        if (timezone != null) 'timezone': timezone,
        'granularity': granularity,
        'buffer_minutes': bufferMinutes,
        'min_lead_hours': minLeadHours,
        'max_advance_days': maxAdvanceDays,
        'max_duration_hours': maxDurationHours,
        'earliest_bookable_at': earliestBookableAt,
        'advance_window_ends_at': advanceWindowEndsAt,
        'operating_hours': operatingHours,
        'blackout_dates': blackoutDates,
        'days': days.map((e) => e.toJson()).toList(),
      };
}

class VenueBookingModePatch {
  const VenueBookingModePatch({required this.mode, this.approvalPolicyId});

  factory VenueBookingModePatch.fromJson(Map<String, dynamic> json) => VenueBookingModePatch(
        mode: ((json['mode'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        approvalPolicyId: json['approval_policy_id']?.toString(),
      );

  final Map<String, dynamic> mode;
  final String? approvalPolicyId;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'mode': mode,
        if (approvalPolicyId != null) 'approval_policy_id': approvalPolicyId,
      };
}

class VenueBookingModeResponse {
  const VenueBookingModeResponse({required this.venueId, required this.bookingMode, this.approvalPolicyId, required this.inFlightBookingsUnaffected});

  factory VenueBookingModeResponse.fromJson(Map<String, dynamic> json) => VenueBookingModeResponse(
        venueId: (json['venue_id']?.toString() ?? ''),
        bookingMode: (json['booking_mode']?.toString() ?? ''),
        approvalPolicyId: json['approval_policy_id']?.toString(),
        inFlightBookingsUnaffected: (json['in_flight_bookings_unaffected'] as num? ?? 0).toInt(),
      );

  final String venueId;
  final String bookingMode;
  final String? approvalPolicyId;
  final int inFlightBookingsUnaffected;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'venue_id': venueId,
        'booking_mode': bookingMode,
        if (approvalPolicyId != null) 'approval_policy_id': approvalPolicyId,
        'in_flight_bookings_unaffected': inFlightBookingsUnaffected,
      };
}

class VenueCoordinatorsRequest {
  const VenueCoordinatorsRequest({required this.userIds});

  factory VenueCoordinatorsRequest.fromJson(Map<String, dynamic> json) => VenueCoordinatorsRequest(
        userIds: ((json['user_ids'] as List?)?.map((e) => e.toString()).toList() ?? <String>[]),
      );

  final List<String> userIds;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'user_ids': userIds,
      };
}

class VenueCoverInfo {
  const VenueCoverInfo({this.url, this.blurhash, this.variants});

  factory VenueCoverInfo.fromJson(Map<String, dynamic> json) => VenueCoverInfo(
        url: json['url']?.toString(),
        blurhash: json['blurhash']?.toString(),
        variants: (json['variants'] as Map?)?.cast<String, dynamic>(),
      );

  final String? url;
  final String? blurhash;
  final Map<String, dynamic>? variants;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (url != null) 'url': url,
        if (blurhash != null) 'blurhash': blurhash,
        if (variants != null) 'variants': variants,
      };
}

class VenueCreate {
  const VenueCreate({this.slug, required this.name, this.category, required this.description, required this.capacity, required this.locationText, this.bookingMode, this.approvalPolicyId, this.status, this.bufferMinutes, this.minLeadHours, this.maxAdvanceDays, this.maxDurationHours, this.hours, this.tags, this.rulesText, this.cleaningFeePaise, this.sortOrder, this.seatingLayouts, this.videoUrl, this.tour360Url, this.cancellationOverride, this.depositOverride, this.publishImmediately});

  factory VenueCreate.fromJson(Map<String, dynamic> json) => VenueCreate(
        slug: json['slug']?.toString(),
        name: (json['name']?.toString() ?? ''),
        category: json['category']?.toString(),
        description: (json['description']?.toString() ?? ''),
        capacity: (json['capacity'] as num? ?? 0).toInt(),
        locationText: (json['location_text']?.toString() ?? ''),
        bookingMode: (json['booking_mode'] as Map?)?.cast<String, dynamic>(),
        approvalPolicyId: json['approval_policy_id']?.toString(),
        status: (json['status'] as Map?)?.cast<String, dynamic>(),
        bufferMinutes: (json['buffer_minutes'] as num?)?.toInt(),
        minLeadHours: (json['min_lead_hours'] as num?)?.toInt(),
        maxAdvanceDays: (json['max_advance_days'] as num?)?.toInt(),
        maxDurationHours: (json['max_duration_hours'] as num?)?.toInt(),
        hours: (json['hours'] as Map?)?.cast<String, dynamic>(),
        tags: (json['tags'] as List?)?.map((e) => e.toString()).toList(),
        rulesText: json['rules_text']?.toString(),
        cleaningFeePaise: (json['cleaning_fee_paise'] as num?)?.toInt(),
        sortOrder: (json['sort_order'] as num?)?.toInt(),
        seatingLayouts: (json['seating_layouts'] as Map?)?.cast<String, dynamic>(),
        videoUrl: json['video_url']?.toString(),
        tour360Url: json['tour_360_url']?.toString(),
        cancellationOverride: (json['cancellation_override'] as Map?)?.cast<String, dynamic>(),
        depositOverride: (json['deposit_override'] as Map?)?.cast<String, dynamic>(),
        publishImmediately: json['publish_immediately'] as bool?,
      );

  final String? slug;
  final String name;
  final String? category;
  final String description;
  final int capacity;
  final String locationText;
  final Map<String, dynamic>? bookingMode;
  final String? approvalPolicyId;
  final Map<String, dynamic>? status;
  final int? bufferMinutes;
  final int? minLeadHours;
  final int? maxAdvanceDays;
  final int? maxDurationHours;
  final Map<String, dynamic>? hours;
  final List<String>? tags;
  final String? rulesText;
  final int? cleaningFeePaise;
  final int? sortOrder;
  final Map<String, dynamic>? seatingLayouts;
  final String? videoUrl;
  final String? tour360Url;
  final Map<String, dynamic>? cancellationOverride;
  final Map<String, dynamic>? depositOverride;
  final bool? publishImmediately;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (slug != null) 'slug': slug,
        'name': name,
        if (category != null) 'category': category,
        'description': description,
        'capacity': capacity,
        'location_text': locationText,
        if (bookingMode != null) 'booking_mode': bookingMode,
        if (approvalPolicyId != null) 'approval_policy_id': approvalPolicyId,
        if (status != null) 'status': status,
        if (bufferMinutes != null) 'buffer_minutes': bufferMinutes,
        if (minLeadHours != null) 'min_lead_hours': minLeadHours,
        if (maxAdvanceDays != null) 'max_advance_days': maxAdvanceDays,
        if (maxDurationHours != null) 'max_duration_hours': maxDurationHours,
        if (hours != null) 'hours': hours,
        if (tags != null) 'tags': tags,
        if (rulesText != null) 'rules_text': rulesText,
        if (cleaningFeePaise != null) 'cleaning_fee_paise': cleaningFeePaise,
        if (sortOrder != null) 'sort_order': sortOrder,
        if (seatingLayouts != null) 'seating_layouts': seatingLayouts,
        if (videoUrl != null) 'video_url': videoUrl,
        if (tour360Url != null) 'tour_360_url': tour360Url,
        if (cancellationOverride != null) 'cancellation_override': cancellationOverride,
        if (depositOverride != null) 'deposit_override': depositOverride,
        if (publishImmediately != null) 'publish_immediately': publishImmediately,
      };
}

class VenueDetailRead {
  const VenueDetailRead({required this.id, required this.slug, required this.name, this.category, required this.description, required this.capacity, this.seatingLayouts, required this.locationText, required this.bookingMode, this.approvalPolicyId, required this.status, required this.bufferMinutes, required this.minLeadHours, required this.maxAdvanceDays, this.maxDurationHours, required this.hours, required this.tags, this.rulesText, required this.cleaningFeePaise, required this.sortOrder, this.videoUrl, this.tour360Url, this.floorplanMedia, this.media, this.facilities, this.addons, this.rateCards, this.startingPricePaise, this.ratingAvg, this.reviewCount, this.miniAvailability, this.cancellationOverride, this.depositOverride, required this.createdAt, required this.updatedAt});

  factory VenueDetailRead.fromJson(Map<String, dynamic> json) => VenueDetailRead(
        id: (json['id']?.toString() ?? ''),
        slug: (json['slug']?.toString() ?? ''),
        name: (json['name']?.toString() ?? ''),
        category: json['category']?.toString(),
        description: (json['description']?.toString() ?? ''),
        capacity: (json['capacity'] as num? ?? 0).toInt(),
        seatingLayouts: (json['seating_layouts'] as Map?)?.cast<String, dynamic>(),
        locationText: (json['location_text']?.toString() ?? ''),
        bookingMode: (json['booking_mode']?.toString() ?? ''),
        approvalPolicyId: json['approval_policy_id']?.toString(),
        status: (json['status']?.toString() ?? ''),
        bufferMinutes: (json['buffer_minutes'] as num? ?? 0).toInt(),
        minLeadHours: (json['min_lead_hours'] as num? ?? 0).toInt(),
        maxAdvanceDays: (json['max_advance_days'] as num? ?? 0).toInt(),
        maxDurationHours: (json['max_duration_hours'] as num?)?.toInt(),
        hours: ((json['hours'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
        tags: ((json['tags'] as List?)?.map((e) => e.toString()).toList() ?? <String>[]),
        rulesText: json['rules_text']?.toString(),
        cleaningFeePaise: (json['cleaning_fee_paise'] as num? ?? 0).toInt(),
        sortOrder: (json['sort_order'] as num? ?? 0).toInt(),
        videoUrl: json['video_url']?.toString(),
        tour360Url: json['tour_360_url']?.toString(),
        floorplanMedia: json['floorplan_media'] is Map ? VenueMediaRead.fromJson((json['floorplan_media'] as Map).cast<String, dynamic>()) : null,
        media: (json['media'] as List?)?.map((e) => VenueMediaRead.fromJson((e as Map).cast<String, dynamic>())).toList(),
        facilities: (json['facilities'] as List?)?.map((e) => VenueFacilityRead.fromJson((e as Map).cast<String, dynamic>())).toList(),
        addons: (json['addons'] as List?)?.map((e) => VenueAddonRead.fromJson((e as Map).cast<String, dynamic>())).toList(),
        rateCards: (json['rate_cards'] as List?)?.map((e) => RateCardRead.fromJson((e as Map).cast<String, dynamic>())).toList(),
        startingPricePaise: (json['starting_price_paise'] as num?)?.toInt(),
        ratingAvg: (json['rating_avg'] as num?)?.toDouble(),
        reviewCount: (json['review_count'] as num?)?.toInt(),
        miniAvailability: (json['mini_availability'] as List?)?.map((e) => MiniAvailabilityDay.fromJson((e as Map).cast<String, dynamic>())).toList(),
        cancellationOverride: (json['cancellation_override'] as Map?)?.cast<String, dynamic>(),
        depositOverride: (json['deposit_override'] as Map?)?.cast<String, dynamic>(),
        createdAt: (json['created_at']?.toString() ?? ''),
        updatedAt: (json['updated_at']?.toString() ?? ''),
      );

  final String id;
  final String slug;
  final String name;
  final String? category;
  final String description;
  final int capacity;
  final Map<String, dynamic>? seatingLayouts;
  final String locationText;
  final String bookingMode;
  final String? approvalPolicyId;
  final String status;
  final int bufferMinutes;
  final int minLeadHours;
  final int maxAdvanceDays;
  final int? maxDurationHours;
  final Map<String, dynamic> hours;
  final List<String> tags;
  final String? rulesText;
  final int cleaningFeePaise;
  final int sortOrder;
  final String? videoUrl;
  final String? tour360Url;
  final VenueMediaRead? floorplanMedia;
  final List<VenueMediaRead>? media;
  final List<VenueFacilityRead>? facilities;
  final List<VenueAddonRead>? addons;
  final List<RateCardRead>? rateCards;
  final int? startingPricePaise;
  final double? ratingAvg;
  final int? reviewCount;
  final List<MiniAvailabilityDay>? miniAvailability;
  final Map<String, dynamic>? cancellationOverride;
  final Map<String, dynamic>? depositOverride;
  final String createdAt;
  final String updatedAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'slug': slug,
        'name': name,
        if (category != null) 'category': category,
        'description': description,
        'capacity': capacity,
        if (seatingLayouts != null) 'seating_layouts': seatingLayouts,
        'location_text': locationText,
        'booking_mode': bookingMode,
        if (approvalPolicyId != null) 'approval_policy_id': approvalPolicyId,
        'status': status,
        'buffer_minutes': bufferMinutes,
        'min_lead_hours': minLeadHours,
        'max_advance_days': maxAdvanceDays,
        if (maxDurationHours != null) 'max_duration_hours': maxDurationHours,
        'hours': hours,
        'tags': tags,
        if (rulesText != null) 'rules_text': rulesText,
        'cleaning_fee_paise': cleaningFeePaise,
        'sort_order': sortOrder,
        if (videoUrl != null) 'video_url': videoUrl,
        if (tour360Url != null) 'tour_360_url': tour360Url,
        if (floorplanMedia != null) 'floorplan_media': floorplanMedia?.toJson(),
        if (media != null) 'media': media?.map((e) => e.toJson()).toList(),
        if (facilities != null) 'facilities': facilities?.map((e) => e.toJson()).toList(),
        if (addons != null) 'addons': addons?.map((e) => e.toJson()).toList(),
        if (rateCards != null) 'rate_cards': rateCards?.map((e) => e.toJson()).toList(),
        if (startingPricePaise != null) 'starting_price_paise': startingPricePaise,
        if (ratingAvg != null) 'rating_avg': ratingAvg,
        if (reviewCount != null) 'review_count': reviewCount,
        if (miniAvailability != null) 'mini_availability': miniAvailability?.map((e) => e.toJson()).toList(),
        if (cancellationOverride != null) 'cancellation_override': cancellationOverride,
        if (depositOverride != null) 'deposit_override': depositOverride,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };
}

class VenueDraftPreviewResponse {
  const VenueDraftPreviewResponse({required this.venueId, required this.publishedVersion, required this.hasPendingDraft, required this.preview, required this.diffSummary, required this.confirmationToken});

  factory VenueDraftPreviewResponse.fromJson(Map<String, dynamic> json) => VenueDraftPreviewResponse(
        venueId: (json['venue_id']?.toString() ?? ''),
        publishedVersion: (json['published_version'] as num? ?? 0).toInt(),
        hasPendingDraft: (json['has_pending_draft'] as bool? ?? false),
        preview: VenueDetailRead.fromJson((json['preview'] as Map? ?? const <String, dynamic>{}).cast<String, dynamic>()),
        diffSummary: ((json['diff_summary'] as List?)?.map((e) => FieldDiff.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <FieldDiff>[]),
        confirmationToken: (json['confirmation_token']?.toString() ?? ''),
      );

  final String venueId;
  final int publishedVersion;
  final bool hasPendingDraft;
  final VenueDetailRead preview;
  final List<FieldDiff> diffSummary;
  final String confirmationToken;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'venue_id': venueId,
        'published_version': publishedVersion,
        'has_pending_draft': hasPendingDraft,
        'preview': preview.toJson(),
        'diff_summary': diffSummary.map((e) => e.toJson()).toList(),
        'confirmation_token': confirmationToken,
      };
}

class VenueFacilitiesReplaceRequest {
  const VenueFacilitiesReplaceRequest({required this.items});

  factory VenueFacilitiesReplaceRequest.fromJson(Map<String, dynamic> json) => VenueFacilitiesReplaceRequest(
        items: ((json['items'] as List?)?.map((e) => VenueFacilityItem.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <VenueFacilityItem>[]),
      );

  final List<VenueFacilityItem> items;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'items': items.map((e) => e.toJson()).toList(),
      };
}

class VenueFacilityItem {
  const VenueFacilityItem({required this.facilityId, this.notes});

  factory VenueFacilityItem.fromJson(Map<String, dynamic> json) => VenueFacilityItem(
        facilityId: (json['facility_id']?.toString() ?? ''),
        notes: json['notes']?.toString(),
      );

  final String facilityId;
  final String? notes;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'facility_id': facilityId,
        if (notes != null) 'notes': notes,
      };
}

class VenueFacilityRead {
  const VenueFacilityRead({required this.id, required this.slug, required this.name, required this.icon, this.description, this.notes, this.sortOrder});

  factory VenueFacilityRead.fromJson(Map<String, dynamic> json) => VenueFacilityRead(
        id: (json['id']?.toString() ?? ''),
        slug: (json['slug']?.toString() ?? ''),
        name: (json['name']?.toString() ?? ''),
        icon: (json['icon']?.toString() ?? ''),
        description: json['description']?.toString(),
        notes: json['notes']?.toString(),
        sortOrder: (json['sort_order'] as num?)?.toInt(),
      );

  final String id;
  final String slug;
  final String name;
  final String icon;
  final String? description;
  final String? notes;
  final int? sortOrder;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'slug': slug,
        'name': name,
        'icon': icon,
        if (description != null) 'description': description,
        if (notes != null) 'notes': notes,
        if (sortOrder != null) 'sort_order': sortOrder,
      };
}

class VenueMediaCompleteRequest {
  const VenueMediaCompleteRequest({this.storageKey, this.externalUrl, this.kind, this.caption, this.altText, this.sortOrder, this.isCover, this.processSync});

  factory VenueMediaCompleteRequest.fromJson(Map<String, dynamic> json) => VenueMediaCompleteRequest(
        storageKey: json['storage_key']?.toString(),
        externalUrl: json['external_url']?.toString(),
        kind: (json['kind'] as Map?)?.cast<String, dynamic>(),
        caption: json['caption']?.toString(),
        altText: json['alt_text']?.toString(),
        sortOrder: (json['sort_order'] as num?)?.toInt(),
        isCover: json['is_cover'] as bool?,
        processSync: json['process_sync'] as bool?,
      );

  final String? storageKey;
  final String? externalUrl;
  final Map<String, dynamic>? kind;
  final String? caption;
  final String? altText;
  final int? sortOrder;
  final bool? isCover;
  final bool? processSync;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (storageKey != null) 'storage_key': storageKey,
        if (externalUrl != null) 'external_url': externalUrl,
        if (kind != null) 'kind': kind,
        if (caption != null) 'caption': caption,
        if (altText != null) 'alt_text': altText,
        if (sortOrder != null) 'sort_order': sortOrder,
        if (isCover != null) 'is_cover': isCover,
        if (processSync != null) 'process_sync': processSync,
      };
}

class VenueMediaRead {
  const VenueMediaRead({required this.id, required this.venueId, this.storageKey, required this.kind, this.caption, this.altText, required this.sortOrder, required this.isCover, this.status, this.blurhash, this.dominantColor, this.urlVariants, this.mime, this.sizeBytes, this.width, this.height, required this.createdAt, required this.updatedAt});

  factory VenueMediaRead.fromJson(Map<String, dynamic> json) => VenueMediaRead(
        id: (json['id']?.toString() ?? ''),
        venueId: (json['venue_id']?.toString() ?? ''),
        storageKey: json['storage_key']?.toString(),
        kind: (json['kind']?.toString() ?? ''),
        caption: json['caption']?.toString(),
        altText: json['alt_text']?.toString(),
        sortOrder: (json['sort_order'] as num? ?? 0).toInt(),
        isCover: (json['is_cover'] as bool? ?? false),
        status: json['status']?.toString(),
        blurhash: json['blurhash']?.toString(),
        dominantColor: json['dominant_color']?.toString(),
        urlVariants: (json['url_variants'] as Map?)?.cast<String, dynamic>(),
        mime: json['mime']?.toString(),
        sizeBytes: (json['size_bytes'] as num?)?.toInt(),
        width: (json['width'] as num?)?.toInt(),
        height: (json['height'] as num?)?.toInt(),
        createdAt: (json['created_at']?.toString() ?? ''),
        updatedAt: (json['updated_at']?.toString() ?? ''),
      );

  final String id;
  final String venueId;
  final String? storageKey;
  final String kind;
  final String? caption;
  final String? altText;
  final int sortOrder;
  final bool isCover;
  final String? status;
  final String? blurhash;
  final String? dominantColor;
  final Map<String, dynamic>? urlVariants;
  final String? mime;
  final int? sizeBytes;
  final int? width;
  final int? height;
  final String createdAt;
  final String updatedAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'venue_id': venueId,
        if (storageKey != null) 'storage_key': storageKey,
        'kind': kind,
        if (caption != null) 'caption': caption,
        if (altText != null) 'alt_text': altText,
        'sort_order': sortOrder,
        'is_cover': isCover,
        if (status != null) 'status': status,
        if (blurhash != null) 'blurhash': blurhash,
        if (dominantColor != null) 'dominant_color': dominantColor,
        if (urlVariants != null) 'url_variants': urlVariants,
        if (mime != null) 'mime': mime,
        if (sizeBytes != null) 'size_bytes': sizeBytes,
        if (width != null) 'width': width,
        if (height != null) 'height': height,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };
}

class VenueMediaReorderRequest {
  const VenueMediaReorderRequest({required this.mediaIds});

  factory VenueMediaReorderRequest.fromJson(Map<String, dynamic> json) => VenueMediaReorderRequest(
        mediaIds: ((json['media_ids'] as List?)?.map((e) => e.toString()).toList() ?? <String>[]),
      );

  final List<String> mediaIds;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'media_ids': mediaIds,
      };
}

class VenueMediaUpdateRequest {
  const VenueMediaUpdateRequest({this.caption, this.altText, this.isCover});

  factory VenueMediaUpdateRequest.fromJson(Map<String, dynamic> json) => VenueMediaUpdateRequest(
        caption: json['caption']?.toString(),
        altText: json['alt_text']?.toString(),
        isCover: json['is_cover'] as bool?,
      );

  final String? caption;
  final String? altText;
  final bool? isCover;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (caption != null) 'caption': caption,
        if (altText != null) 'alt_text': altText,
        if (isCover != null) 'is_cover': isCover,
      };
}

class VenueOperatingDay {
  const VenueOperatingDay({this.closed, this.open, this.close, this.ranges});

  factory VenueOperatingDay.fromJson(Map<String, dynamic> json) => VenueOperatingDay(
        closed: json['closed'] as bool?,
        open: json['open']?.toString(),
        close: json['close']?.toString(),
        ranges: (json['ranges'] as List?)?.map((e) => OperatingRange.fromJson((e as Map).cast<String, dynamic>())).toList(),
      );

  final bool? closed;
  final String? open;
  final String? close;
  final List<OperatingRange>? ranges;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (closed != null) 'closed': closed,
        if (open != null) 'open': open,
        if (close != null) 'close': close,
        if (ranges != null) 'ranges': ranges?.map((e) => e.toJson()).toList(),
      };
}

class VenuePublishRequest {
  const VenuePublishRequest({required this.confirmationToken, this.changeNote});

  factory VenuePublishRequest.fromJson(Map<String, dynamic> json) => VenuePublishRequest(
        confirmationToken: (json['confirmation_token']?.toString() ?? ''),
        changeNote: json['change_note']?.toString(),
      );

  final String confirmationToken;
  final String? changeNote;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'confirmation_token': confirmationToken,
        if (changeNote != null) 'change_note': changeNote,
      };
}

class VenueRecommendation {
  const VenueRecommendation({required this.venue, required this.matchPercent, required this.label, this.reasons, this.reasonsFacts, required this.estimatedCostPaise, required this.subtotalPaise, required this.taxPaise, required this.depositPaise, this.breakdown, required this.suggestedLayout, this.suggestedAddons, this.missingPreferences, this.flags, this.isTight, this.isOverBudget, this.isAlternativeSlot, this.scoreComponents, required this.prefill});

  factory VenueRecommendation.fromJson(Map<String, dynamic> json) => VenueRecommendation(
        venue: VenueSummary.fromJson((json['venue'] as Map? ?? const <String, dynamic>{}).cast<String, dynamic>()),
        matchPercent: (json['match_percent'] as num? ?? 0).toInt(),
        label: (json['label']?.toString() ?? ''),
        reasons: (json['reasons'] as List?)?.map((e) => e.toString()).toList(),
        reasonsFacts: (json['reasons_facts'] as Map?)?.cast<String, dynamic>(),
        estimatedCostPaise: (json['estimated_cost_paise'] as num? ?? 0).toInt(),
        subtotalPaise: (json['subtotal_paise'] as num? ?? 0).toInt(),
        taxPaise: (json['tax_paise'] as num? ?? 0).toInt(),
        depositPaise: (json['deposit_paise'] as num? ?? 0).toInt(),
        breakdown: (json['breakdown'] as List?)?.map((e) => PriceBreakdownLine.fromJson((e as Map).cast<String, dynamic>())).toList(),
        suggestedLayout: (json['suggested_layout']?.toString() ?? ''),
        suggestedAddons: (json['suggested_addons'] as List?)?.map((e) => SuggestedAddon.fromJson((e as Map).cast<String, dynamic>())).toList(),
        missingPreferences: (json['missing_preferences'] as List?)?.map((e) => MissingFieldPrompt.fromJson((e as Map).cast<String, dynamic>())).toList(),
        flags: (json['flags'] as List?)?.map((e) => e.toString()).toList(),
        isTight: json['is_tight'] as bool?,
        isOverBudget: json['is_over_budget'] as bool?,
        isAlternativeSlot: json['is_alternative_slot'] as bool?,
        scoreComponents: (json['score_components'] as Map?)?.cast<String, dynamic>(),
        prefill: BookingPrefill.fromJson((json['prefill'] as Map? ?? const <String, dynamic>{}).cast<String, dynamic>()),
      );

  final VenueSummary venue;
  final int matchPercent;
  final String label;
  final List<String>? reasons;
  final Map<String, dynamic>? reasonsFacts;
  final int estimatedCostPaise;
  final int subtotalPaise;
  final int taxPaise;
  final int depositPaise;
  final List<PriceBreakdownLine>? breakdown;
  final String suggestedLayout;
  final List<SuggestedAddon>? suggestedAddons;
  final List<MissingFieldPrompt>? missingPreferences;
  final List<String>? flags;
  final bool? isTight;
  final bool? isOverBudget;
  final bool? isAlternativeSlot;
  final Map<String, dynamic>? scoreComponents;
  final BookingPrefill prefill;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'venue': venue.toJson(),
        'match_percent': matchPercent,
        'label': label,
        if (reasons != null) 'reasons': reasons,
        if (reasonsFacts != null) 'reasons_facts': reasonsFacts,
        'estimated_cost_paise': estimatedCostPaise,
        'subtotal_paise': subtotalPaise,
        'tax_paise': taxPaise,
        'deposit_paise': depositPaise,
        if (breakdown != null) 'breakdown': breakdown?.map((e) => e.toJson()).toList(),
        'suggested_layout': suggestedLayout,
        if (suggestedAddons != null) 'suggested_addons': suggestedAddons?.map((e) => e.toJson()).toList(),
        if (missingPreferences != null) 'missing_preferences': missingPreferences?.map((e) => e.toJson()).toList(),
        if (flags != null) 'flags': flags,
        if (isTight != null) 'is_tight': isTight,
        if (isOverBudget != null) 'is_over_budget': isOverBudget,
        if (isAlternativeSlot != null) 'is_alternative_slot': isAlternativeSlot,
        if (scoreComponents != null) 'score_components': scoreComponents,
        'prefill': prefill.toJson(),
      };
}

class VenueReviewsPage {
  const VenueReviewsPage({required this.items, this.nextCursor, this.ratingAvg, this.reviewCount});

  factory VenueReviewsPage.fromJson(Map<String, dynamic> json) => VenueReviewsPage(
        items: ((json['items'] as List?)?.map((e) => ReviewRead.fromJson((e as Map).cast<String, dynamic>())).toList() ?? <ReviewRead>[]),
        nextCursor: json['next_cursor']?.toString(),
        ratingAvg: (json['rating_avg'] as num?)?.toDouble(),
        reviewCount: (json['review_count'] as num?)?.toInt(),
      );

  final List<ReviewRead> items;
  final String? nextCursor;
  final double? ratingAvg;
  final int? reviewCount;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'items': items.map((e) => e.toJson()).toList(),
        if (nextCursor != null) 'next_cursor': nextCursor,
        if (ratingAvg != null) 'rating_avg': ratingAvg,
        if (reviewCount != null) 'review_count': reviewCount,
      };
}

class VenueSummary {
  const VenueSummary({required this.id, required this.slug, required this.name, this.category, required this.locationText, this.cover, required this.capacity, required this.bookingMode});

  factory VenueSummary.fromJson(Map<String, dynamic> json) => VenueSummary(
        id: (json['id']?.toString() ?? ''),
        slug: (json['slug']?.toString() ?? ''),
        name: (json['name']?.toString() ?? ''),
        category: json['category']?.toString(),
        locationText: (json['location_text']?.toString() ?? ''),
        cover: json['cover'] is Map ? VenueCoverInfo.fromJson((json['cover'] as Map).cast<String, dynamic>()) : null,
        capacity: (json['capacity'] as num? ?? 0).toInt(),
        bookingMode: (json['booking_mode']?.toString() ?? ''),
      );

  final String id;
  final String slug;
  final String name;
  final String? category;
  final String locationText;
  final VenueCoverInfo? cover;
  final int capacity;
  final String bookingMode;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'slug': slug,
        'name': name,
        if (category != null) 'category': category,
        'location_text': locationText,
        if (cover != null) 'cover': cover?.toJson(),
        'capacity': capacity,
        'booking_mode': bookingMode,
      };
}

class VenueSummaryRead {
  const VenueSummaryRead({required this.id, required this.slug, required this.name, this.category, required this.capacity, required this.locationText, required this.bookingMode, required this.status, required this.tags, this.startingPricePaise, this.pricingMode, this.ratingAvg, this.reviewCount, this.coverMedia, this.facilities, this.seatingLayouts, this.availabilityHint});

  factory VenueSummaryRead.fromJson(Map<String, dynamic> json) => VenueSummaryRead(
        id: (json['id']?.toString() ?? ''),
        slug: (json['slug']?.toString() ?? ''),
        name: (json['name']?.toString() ?? ''),
        category: json['category']?.toString(),
        capacity: (json['capacity'] as num? ?? 0).toInt(),
        locationText: (json['location_text']?.toString() ?? ''),
        bookingMode: (json['booking_mode']?.toString() ?? ''),
        status: (json['status']?.toString() ?? ''),
        tags: ((json['tags'] as List?)?.map((e) => e.toString()).toList() ?? <String>[]),
        startingPricePaise: (json['starting_price_paise'] as num?)?.toInt(),
        pricingMode: json['pricing_mode']?.toString(),
        ratingAvg: (json['rating_avg'] as num?)?.toDouble(),
        reviewCount: (json['review_count'] as num?)?.toInt(),
        coverMedia: json['cover_media'] is Map ? VenueMediaRead.fromJson((json['cover_media'] as Map).cast<String, dynamic>()) : null,
        facilities: (json['facilities'] as List?)?.map((e) => VenueFacilityRead.fromJson((e as Map).cast<String, dynamic>())).toList(),
        seatingLayouts: (json['seating_layouts'] as Map?)?.cast<String, dynamic>(),
        availabilityHint: json['availability_hint'] is Map ? AvailabilityHint.fromJson((json['availability_hint'] as Map).cast<String, dynamic>()) : null,
      );

  final String id;
  final String slug;
  final String name;
  final String? category;
  final int capacity;
  final String locationText;
  final String bookingMode;
  final String status;
  final List<String> tags;
  final int? startingPricePaise;
  final String? pricingMode;
  final double? ratingAvg;
  final int? reviewCount;
  final VenueMediaRead? coverMedia;
  final List<VenueFacilityRead>? facilities;
  final Map<String, dynamic>? seatingLayouts;
  final AvailabilityHint? availabilityHint;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'slug': slug,
        'name': name,
        if (category != null) 'category': category,
        'capacity': capacity,
        'location_text': locationText,
        'booking_mode': bookingMode,
        'status': status,
        'tags': tags,
        if (startingPricePaise != null) 'starting_price_paise': startingPricePaise,
        if (pricingMode != null) 'pricing_mode': pricingMode,
        if (ratingAvg != null) 'rating_avg': ratingAvg,
        if (reviewCount != null) 'review_count': reviewCount,
        if (coverMedia != null) 'cover_media': coverMedia?.toJson(),
        if (facilities != null) 'facilities': facilities?.map((e) => e.toJson()).toList(),
        if (seatingLayouts != null) 'seating_layouts': seatingLayouts,
        if (availabilityHint != null) 'availability_hint': availabilityHint?.toJson(),
      };
}

class VenueUpdate {
  const VenueUpdate({this.slug, this.name, this.category, this.description, this.capacity, this.locationText, this.status, this.bufferMinutes, this.minLeadHours, this.maxAdvanceDays, this.maxDurationHours, this.hours, this.tags, this.rulesText, this.cleaningFeePaise, this.sortOrder, this.seatingLayouts, this.videoUrl, this.tour360Url, this.cancellationOverride, this.depositOverride});

  factory VenueUpdate.fromJson(Map<String, dynamic> json) => VenueUpdate(
        slug: json['slug']?.toString(),
        name: json['name']?.toString(),
        category: json['category']?.toString(),
        description: json['description']?.toString(),
        capacity: (json['capacity'] as num?)?.toInt(),
        locationText: json['location_text']?.toString(),
        status: (json['status'] as Map?)?.cast<String, dynamic>(),
        bufferMinutes: (json['buffer_minutes'] as num?)?.toInt(),
        minLeadHours: (json['min_lead_hours'] as num?)?.toInt(),
        maxAdvanceDays: (json['max_advance_days'] as num?)?.toInt(),
        maxDurationHours: (json['max_duration_hours'] as num?)?.toInt(),
        hours: (json['hours'] as Map?)?.cast<String, dynamic>(),
        tags: (json['tags'] as List?)?.map((e) => e.toString()).toList(),
        rulesText: json['rules_text']?.toString(),
        cleaningFeePaise: (json['cleaning_fee_paise'] as num?)?.toInt(),
        sortOrder: (json['sort_order'] as num?)?.toInt(),
        seatingLayouts: (json['seating_layouts'] as Map?)?.cast<String, dynamic>(),
        videoUrl: json['video_url']?.toString(),
        tour360Url: json['tour_360_url']?.toString(),
        cancellationOverride: (json['cancellation_override'] as Map?)?.cast<String, dynamic>(),
        depositOverride: (json['deposit_override'] as Map?)?.cast<String, dynamic>(),
      );

  final String? slug;
  final String? name;
  final String? category;
  final String? description;
  final int? capacity;
  final String? locationText;
  final Map<String, dynamic>? status;
  final int? bufferMinutes;
  final int? minLeadHours;
  final int? maxAdvanceDays;
  final int? maxDurationHours;
  final Map<String, dynamic>? hours;
  final List<String>? tags;
  final String? rulesText;
  final int? cleaningFeePaise;
  final int? sortOrder;
  final Map<String, dynamic>? seatingLayouts;
  final String? videoUrl;
  final String? tour360Url;
  final Map<String, dynamic>? cancellationOverride;
  final Map<String, dynamic>? depositOverride;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (slug != null) 'slug': slug,
        if (name != null) 'name': name,
        if (category != null) 'category': category,
        if (description != null) 'description': description,
        if (capacity != null) 'capacity': capacity,
        if (locationText != null) 'location_text': locationText,
        if (status != null) 'status': status,
        if (bufferMinutes != null) 'buffer_minutes': bufferMinutes,
        if (minLeadHours != null) 'min_lead_hours': minLeadHours,
        if (maxAdvanceDays != null) 'max_advance_days': maxAdvanceDays,
        if (maxDurationHours != null) 'max_duration_hours': maxDurationHours,
        if (hours != null) 'hours': hours,
        if (tags != null) 'tags': tags,
        if (rulesText != null) 'rules_text': rulesText,
        if (cleaningFeePaise != null) 'cleaning_fee_paise': cleaningFeePaise,
        if (sortOrder != null) 'sort_order': sortOrder,
        if (seatingLayouts != null) 'seating_layouts': seatingLayouts,
        if (videoUrl != null) 'video_url': videoUrl,
        if (tour360Url != null) 'tour_360_url': tour360Url,
        if (cancellationOverride != null) 'cancellation_override': cancellationOverride,
        if (depositOverride != null) 'deposit_override': depositOverride,
      };
}

class VerifyPaymentRequest {
  const VerifyPaymentRequest({required this.razorpayOrderId, required this.razorpayPaymentId, required this.razorpaySignature});

  factory VerifyPaymentRequest.fromJson(Map<String, dynamic> json) => VerifyPaymentRequest(
        razorpayOrderId: (json['razorpay_order_id']?.toString() ?? ''),
        razorpayPaymentId: (json['razorpay_payment_id']?.toString() ?? ''),
        razorpaySignature: (json['razorpay_signature']?.toString() ?? ''),
      );

  final String razorpayOrderId;
  final String razorpayPaymentId;
  final String razorpaySignature;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'razorpay_order_id': razorpayOrderId,
        'razorpay_payment_id': razorpayPaymentId,
        'razorpay_signature': razorpaySignature,
      };
}

class VerifyPaymentResponse {
  const VerifyPaymentResponse({required this.paymentId, required this.bookingId, required this.status, required this.bookingStatus, required this.signatureVerified});

  factory VerifyPaymentResponse.fromJson(Map<String, dynamic> json) => VerifyPaymentResponse(
        paymentId: (json['payment_id']?.toString() ?? ''),
        bookingId: (json['booking_id']?.toString() ?? ''),
        status: (json['status']?.toString() ?? ''),
        bookingStatus: (json['booking_status']?.toString() ?? ''),
        signatureVerified: (json['signature_verified'] as bool? ?? false),
      );

  final String paymentId;
  final String bookingId;
  final String status;
  final String bookingStatus;
  final bool signatureVerified;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'payment_id': paymentId,
        'booking_id': bookingId,
        'status': status,
        'booking_status': bookingStatus,
        'signature_verified': signatureVerified,
      };
}

class VersionHistoryItem {
  const VersionHistoryItem({required this.version, required this.status, this.changeNote, this.createdBy, required this.createdAt, required this.snapshot});

  factory VersionHistoryItem.fromJson(Map<String, dynamic> json) => VersionHistoryItem(
        version: (json['version'] as num? ?? 0).toInt(),
        status: (json['status']?.toString() ?? ''),
        changeNote: json['change_note']?.toString(),
        createdBy: json['created_by']?.toString(),
        createdAt: (json['created_at']?.toString() ?? ''),
        snapshot: ((json['snapshot'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
      );

  final int version;
  final String status;
  final String? changeNote;
  final String? createdBy;
  final String createdAt;
  final Map<String, dynamic> snapshot;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'version': version,
        'status': status,
        if (changeNote != null) 'change_note': changeNote,
        if (createdBy != null) 'created_by': createdBy,
        'created_at': createdAt,
        'snapshot': snapshot,
      };
}

class VisibleIfCondition {
  const VisibleIfCondition({required this.field, this.op, this.value});

  factory VisibleIfCondition.fromJson(Map<String, dynamic> json) => VisibleIfCondition(
        field: (json['field']?.toString() ?? ''),
        op: json['op']?.toString(),
        value: json['value'],
      );

  final String field;
  final String? op;
  final dynamic value;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'field': field,
        if (op != null) 'op': op,
        'value': value,
      };
}

class AppModulesBookingsSchemasCallbackRequestCreate {
  const AppModulesBookingsSchemasCallbackRequestCreate({this.name, this.phone, this.preferredSlot, this.notes});

  factory AppModulesBookingsSchemasCallbackRequestCreate.fromJson(Map<String, dynamic> json) => AppModulesBookingsSchemasCallbackRequestCreate(
        name: json['name']?.toString(),
        phone: json['phone']?.toString(),
        preferredSlot: json['preferred_slot']?.toString(),
        notes: json['notes']?.toString(),
      );

  final String? name;
  final String? phone;
  final String? preferredSlot;
  final String? notes;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (name != null) 'name': name,
        if (phone != null) 'phone': phone,
        if (preferredSlot != null) 'preferred_slot': preferredSlot,
        if (notes != null) 'notes': notes,
      };
}

class AppModulesBookingsSchemasCallbackRequestRead {
  const AppModulesBookingsSchemasCallbackRequestRead({required this.id, this.bookingId, required this.name, required this.phone, this.preferredSlot, this.notes, required this.status, required this.createdAt});

  factory AppModulesBookingsSchemasCallbackRequestRead.fromJson(Map<String, dynamic> json) => AppModulesBookingsSchemasCallbackRequestRead(
        id: (json['id']?.toString() ?? ''),
        bookingId: json['booking_id']?.toString(),
        name: (json['name']?.toString() ?? ''),
        phone: (json['phone']?.toString() ?? ''),
        preferredSlot: json['preferred_slot']?.toString(),
        notes: json['notes']?.toString(),
        status: (json['status']?.toString() ?? ''),
        createdAt: (json['created_at']?.toString() ?? ''),
      );

  final String id;
  final String? bookingId;
  final String name;
  final String phone;
  final String? preferredSlot;
  final String? notes;
  final String status;
  final String createdAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        if (bookingId != null) 'booking_id': bookingId,
        'name': name,
        'phone': phone,
        if (preferredSlot != null) 'preferred_slot': preferredSlot,
        if (notes != null) 'notes': notes,
        'status': status,
        'created_at': createdAt,
      };
}

class AppModulesContactSchemasCallbackRequestCreate {
  const AppModulesContactSchemasCallbackRequestCreate({required this.name, required this.phone, this.email, this.bookingId, this.preferredSlot, this.notes});

  factory AppModulesContactSchemasCallbackRequestCreate.fromJson(Map<String, dynamic> json) => AppModulesContactSchemasCallbackRequestCreate(
        name: (json['name']?.toString() ?? ''),
        phone: (json['phone']?.toString() ?? ''),
        email: json['email']?.toString(),
        bookingId: json['booking_id']?.toString(),
        preferredSlot: json['preferred_slot']?.toString(),
        notes: json['notes']?.toString(),
      );

  final String name;
  final String phone;
  final String? email;
  final String? bookingId;
  final String? preferredSlot;
  final String? notes;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'name': name,
        'phone': phone,
        if (email != null) 'email': email,
        if (bookingId != null) 'booking_id': bookingId,
        if (preferredSlot != null) 'preferred_slot': preferredSlot,
        if (notes != null) 'notes': notes,
      };
}

class AppModulesContactSchemasCallbackRequestRead {
  const AppModulesContactSchemasCallbackRequestRead({required this.id, this.userId, this.bookingId, required this.name, required this.phone, this.email, this.preferredSlot, this.notes, required this.status, this.assignedTo, this.meetingLink, this.resolvedAt, required this.createdAt, required this.updatedAt, this.autoReply});

  factory AppModulesContactSchemasCallbackRequestRead.fromJson(Map<String, dynamic> json) => AppModulesContactSchemasCallbackRequestRead(
        id: (json['id']?.toString() ?? ''),
        userId: json['user_id']?.toString(),
        bookingId: json['booking_id']?.toString(),
        name: (json['name']?.toString() ?? ''),
        phone: (json['phone']?.toString() ?? ''),
        email: json['email']?.toString(),
        preferredSlot: json['preferred_slot']?.toString(),
        notes: json['notes']?.toString(),
        status: (json['status']?.toString() ?? ''),
        assignedTo: json['assigned_to']?.toString(),
        meetingLink: json['meeting_link']?.toString(),
        resolvedAt: json['resolved_at']?.toString(),
        createdAt: (json['created_at']?.toString() ?? ''),
        updatedAt: (json['updated_at']?.toString() ?? ''),
        autoReply: json['auto_reply']?.toString(),
      );

  final String id;
  final String? userId;
  final String? bookingId;
  final String name;
  final String phone;
  final String? email;
  final String? preferredSlot;
  final String? notes;
  final String status;
  final String? assignedTo;
  final String? meetingLink;
  final String? resolvedAt;
  final String createdAt;
  final String updatedAt;
  final String? autoReply;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        if (userId != null) 'user_id': userId,
        if (bookingId != null) 'booking_id': bookingId,
        'name': name,
        'phone': phone,
        if (email != null) 'email': email,
        if (preferredSlot != null) 'preferred_slot': preferredSlot,
        if (notes != null) 'notes': notes,
        'status': status,
        if (assignedTo != null) 'assigned_to': assignedTo,
        if (meetingLink != null) 'meeting_link': meetingLink,
        if (resolvedAt != null) 'resolved_at': resolvedAt,
        'created_at': createdAt,
        'updated_at': updatedAt,
        if (autoReply != null) 'auto_reply': autoReply,
      };
}
