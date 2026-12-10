import 'package:core/core.dart';
import 'package:flutter/foundation.dart';

@immutable
class EscalationConditionItem {
  const EscalationConditionItem({
    required this.field,
    required this.op,
    required this.value,
  });

  factory EscalationConditionItem.fromJson(Map<String, dynamic> json) =>
      EscalationConditionItem(
        field: EscalationField.fromWire((json['field'] as String?) ?? 'attendees'),
        op: EscalationOperator.fromWire((json['op'] as String?) ?? 'gt'),
        value: json['value'],
      );

  final EscalationField field;
  final EscalationOperator op;
  final Object? value;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'field': field.wireValue,
        'op': op.wireValue,
        'value': value,
      };

  String get fieldLabel => switch (field) {
        EscalationField.venueId => 'Venue',
        EscalationField.venueTag => 'Venue tag',
        EscalationField.renterType => 'Renter type',
        EscalationField.attendees => 'Attendance',
        EscalationField.durationHours => 'Duration (hours)',
        EscalationField.durationDays => 'Duration (days)',
        EscalationField.totalPaise => 'Total amount',
        EscalationField.addonsTotalPaise => 'Add-ons total',
        EscalationField.daysAhead => 'Booked ahead (days)',
        EscalationField.isWeekend => 'Is weekend',
        EscalationField.eventType => 'Event type',
      };

  String get opLabel => switch (op) {
        EscalationOperator.eq => 'is',
        EscalationOperator.neq => 'is not',
        EscalationOperator.inList => 'is any of',
        EscalationOperator.notIn => 'is none of',
        EscalationOperator.gt => 'is more than',
        EscalationOperator.gte => 'is at least',
        EscalationOperator.lt => 'is less than',
        EscalationOperator.lte => 'is at most',
        EscalationOperator.between => 'is between',
      };

  String get formattedValue {
    if (field == EscalationField.totalPaise ||
        field == EscalationField.addonsTotalPaise) {
      if (value is num) return formatInrFromPaise((value! as num).toInt());
    }
    if (value is List) return (value! as List).join(', ');
    if (value is bool) return (value! as bool) ? 'Yes' : 'No';
    return '$value';
  }
}

@immutable
class EscalationRuleItem {
  const EscalationRuleItem({
    required this.id,
    required this.name,
    required this.match,
    required this.conditions,
    required this.requiresRole,
    required this.blockAdminOnly,
    required this.priority,
    required this.isActive,
    this.forcePolicyId,
  });

  factory EscalationRuleItem.fromJson(Map<String, dynamic> json) {
    final eff = (json['effect'] as Map?)?.cast<String, dynamic>() ?? const {};
    return EscalationRuleItem(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] as String?) ?? 'Escalation rule',
      match: EscalationMatchMode.fromWire((json['match'] as String?) ?? 'all'),
      conditions: [
        for (final c in (json['conditions'] as List?) ?? const [])
          if (c is Map)
            EscalationConditionItem.fromJson(c.cast<String, dynamic>()),
      ],
      requiresRole: (eff['requires_role'] as String?) ?? 'principal',
      blockAdminOnly: (eff['block_admin_only'] as bool?) ?? true,
      forcePolicyId: eff['force_policy_id']?.toString(),
      priority: (json['priority'] as num?)?.toInt() ?? 100,
      isActive: (json['is_active'] as bool?) ?? true,
    );
  }

  final String id;
  final String name;
  final EscalationMatchMode match;
  final List<EscalationConditionItem> conditions;
  final String requiresRole;
  final bool blockAdminOnly;
  final String? forcePolicyId;
  final int priority;
  final bool isActive;

  String get plainSummary {
    final joiner = match == EscalationMatchMode.all ? ' AND ' : ' OR ';
    final parts = [
      for (final c in conditions)
        '${c.fieldLabel} ${c.opLabel} ${c.formattedValue}',
    ];
    return 'Needs Principal when: ${parts.join(joiner)}';
  }

  EscalationRuleItem copyWith({
    String? name,
    EscalationMatchMode? match,
    List<EscalationConditionItem>? conditions,
    bool? blockAdminOnly,
    String? forcePolicyId,
    bool clearForcePolicy = false,
    int? priority,
    bool? isActive,
  }) {
    return EscalationRuleItem(
      id: id,
      name: name ?? this.name,
      match: match ?? this.match,
      conditions: conditions ?? this.conditions,
      requiresRole: requiresRole,
      blockAdminOnly: blockAdminOnly ?? this.blockAdminOnly,
      forcePolicyId:
          clearForcePolicy ? null : (forcePolicyId ?? this.forcePolicyId),
      priority: priority ?? this.priority,
      isActive: isActive ?? this.isActive,
    );
  }
}

@immutable
class EscalationTestResult {
  const EscalationTestResult({
    required this.needsPrincipal,
    required this.matchedRuleNames,
    required this.resultingOutcome,
    required this.blockAdminOnly,
  });

  final bool needsPrincipal;
  final List<String> matchedRuleNames;
  final String resultingOutcome;
  final bool blockAdminOnly;
}

@immutable
class CancellationTierItem {
  const CancellationTierItem({
    required this.minHoursBefore,
    required this.refundPercent,
  });

  final int minHoursBefore;
  final int refundPercent;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'min_hours_before': minHoursBefore,
        'refund_percent': refundPercent,
      };
}

@immutable
class CancellationPolicyConfig {
  const CancellationPolicyConfig({
    required this.tiers,
    required this.appliesTo,
    required this.nonRefundableFeePaise,
    required this.staffInitiatedRefundPercent,
    required this.institutePriorityRefundPercent,
    required this.rescheduleAllowed,
    required this.rescheduleMinHoursBefore,
    required this.rescheduleMaxTimes,
    required this.rescheduleFeePaise,
  });

  final List<CancellationTierItem> tiers;
  final List<String> appliesTo; // rental, addons, cleaning
  final int nonRefundableFeePaise;
  final int staffInitiatedRefundPercent;
  final int institutePriorityRefundPercent;
  final bool rescheduleAllowed;
  final int rescheduleMinHoursBefore;
  final int rescheduleMaxTimes;
  final int rescheduleFeePaise;

  CancellationPolicyConfig copyWith({
    List<CancellationTierItem>? tiers,
    List<String>? appliesTo,
    int? nonRefundableFeePaise,
    int? staffInitiatedRefundPercent,
    int? institutePriorityRefundPercent,
    bool? rescheduleAllowed,
    int? rescheduleMinHoursBefore,
    int? rescheduleMaxTimes,
    int? rescheduleFeePaise,
  }) {
    return CancellationPolicyConfig(
      tiers: tiers ?? this.tiers,
      appliesTo: appliesTo ?? this.appliesTo,
      nonRefundableFeePaise:
          nonRefundableFeePaise ?? this.nonRefundableFeePaise,
      staffInitiatedRefundPercent:
          staffInitiatedRefundPercent ?? this.staffInitiatedRefundPercent,
      institutePriorityRefundPercent:
          institutePriorityRefundPercent ?? this.institutePriorityRefundPercent,
      rescheduleAllowed: rescheduleAllowed ?? this.rescheduleAllowed,
      rescheduleMinHoursBefore:
          rescheduleMinHoursBefore ?? this.rescheduleMinHoursBefore,
      rescheduleMaxTimes: rescheduleMaxTimes ?? this.rescheduleMaxTimes,
      rescheduleFeePaise: rescheduleFeePaise ?? this.rescheduleFeePaise,
    );
  }
}

@immutable
class CancellationPreviewRow {
  const CancellationPreviewRow({
    required this.scenarioLabel,
    required this.refundPercent,
    required this.refundPaise,
  });

  final String scenarioLabel;
  final int refundPercent;
  final int refundPaise;
}

@immutable
class DepositPolicyConfig {
  const DepositPolicyConfig({
    required this.enabled,
    required this.mode,
    required this.fixedPaise,
    required this.percent,
    required this.minPaise,
    required this.maxPaise,
    required this.orgMultiplier,
    required this.individualMultiplier,
    required this.releaseAfterHours,
    required this.allowDeductions,
  });

  final bool enabled;
  final DepositMode mode;
  final int fixedPaise;
  final int percent;
  final int minPaise;
  final int maxPaise;
  final double orgMultiplier;
  final double individualMultiplier;
  final int releaseAfterHours;
  final bool allowDeductions;

  int estimateDepositPaise({
    required int rentalPaise,
    required bool isOrganisation,
  }) {
    if (!enabled) return 0;
    final raw = switch (mode) {
      DepositMode.fixed => fixedPaise,
      DepositMode.percentOfRental =>
        ((rentalPaise * percent) ~/ 100).clamp(minPaise, maxPaise),
      DepositMode.perVenue => fixedPaise,
    };
    final mult = isOrganisation ? orgMultiplier : individualMultiplier;
    return (raw * mult).round();
  }

  DepositPolicyConfig copyWith({
    bool? enabled,
    DepositMode? mode,
    int? fixedPaise,
    int? percent,
    int? minPaise,
    int? maxPaise,
    double? orgMultiplier,
    double? individualMultiplier,
    int? releaseAfterHours,
    bool? allowDeductions,
  }) {
    return DepositPolicyConfig(
      enabled: enabled ?? this.enabled,
      mode: mode ?? this.mode,
      fixedPaise: fixedPaise ?? this.fixedPaise,
      percent: percent ?? this.percent,
      minPaise: minPaise ?? this.minPaise,
      maxPaise: maxPaise ?? this.maxPaise,
      orgMultiplier: orgMultiplier ?? this.orgMultiplier,
      individualMultiplier: individualMultiplier ?? this.individualMultiplier,
      releaseAfterHours: releaseAfterHours ?? this.releaseAfterHours,
      allowDeductions: allowDeductions ?? this.allowDeductions,
    );
  }
}

@immutable
class TaxLineRateConfig {
  const TaxLineRateConfig({
    required this.key,
    required this.label,
    required this.sac,
    required this.ratePercent,
  });

  final String key;
  final String label;
  final String sac;
  final int ratePercent;

  TaxLineRateConfig copyWith({String? sac, int? ratePercent}) =>
      TaxLineRateConfig(
        key: key,
        label: label,
        sac: sac ?? this.sac,
        ratePercent: ratePercent ?? this.ratePercent,
      );
}

@immutable
class TaxSettingsConfig {
  const TaxSettingsConfig({
    required this.gstEnabled,
    required this.gstin,
    required this.legalName,
    required this.stateCode,
    required this.stateName,
    required this.priceEntryMode,
    required this.depositTaxable,
    required this.splitCgstSgstWhenSameState,
    required this.rounding,
    required this.lines,
    required this.invoicePattern,
    required this.creditNotePattern,
  });

  final bool gstEnabled;
  final String gstin;
  final String legalName;
  final String stateCode;
  final String stateName;
  final String priceEntryMode; // exclusive | inclusive
  final bool depositTaxable;
  final bool splitCgstSgstWhenSameState;
  final String rounding;
  final List<TaxLineRateConfig> lines;
  final String invoicePattern;
  final String creditNotePattern;

  TaxSettingsConfig copyWith({
    bool? gstEnabled,
    String? gstin,
    String? legalName,
    String? stateCode,
    String? stateName,
    String? priceEntryMode,
    bool? depositTaxable,
    bool? splitCgstSgstWhenSameState,
    String? rounding,
    List<TaxLineRateConfig>? lines,
    String? invoicePattern,
    String? creditNotePattern,
  }) {
    return TaxSettingsConfig(
      gstEnabled: gstEnabled ?? this.gstEnabled,
      gstin: gstin ?? this.gstin,
      legalName: legalName ?? this.legalName,
      stateCode: stateCode ?? this.stateCode,
      stateName: stateName ?? this.stateName,
      priceEntryMode: priceEntryMode ?? this.priceEntryMode,
      depositTaxable: depositTaxable ?? this.depositTaxable,
      splitCgstSgstWhenSameState:
          splitCgstSgstWhenSameState ?? this.splitCgstSgstWhenSameState,
      rounding: rounding ?? this.rounding,
      lines: lines ?? this.lines,
      invoicePattern: invoicePattern ?? this.invoicePattern,
      creditNotePattern: creditNotePattern ?? this.creditNotePattern,
    );
  }

  String previewNextNumber(String pattern, {int seq = 43}) {
    return pattern
        .replaceAll('{FY}', '2026-27')
        .replaceAll('{SEQ:5}', seq.toString().padLeft(5, '0'))
        .replaceAll('{SEQ}', seq.toString());
  }
}

@immutable
class InvoiceSectionItem {
  const InvoiceSectionItem({
    required this.id,
    required this.type,
    required this.enabled,
    required this.order,
    this.label,
    this.text,
    this.fields = const [],
    this.columns = const [],
    this.showHsnSummary = true,
    this.showAmountInWords = true,
    this.showRoundOff = true,
  });

  factory InvoiceSectionItem.fromJson(Map<String, dynamic> json) =>
      InvoiceSectionItem(
        id: (json['id'] as String?) ?? 'sec',
        type: (json['type'] as String?) ?? 'notes',
        enabled: (json['enabled'] as bool?) ?? true,
        order: (json['order'] as num?)?.toInt() ?? 1,
        label: json['label'] as String?,
        text: json['text'] as String?,
        fields: [
          for (final f in (json['fields'] as List?) ?? const []) f.toString(),
        ],
        columns: [
          for (final c in (json['columns'] as List?) ?? const []) c.toString(),
        ],
        showHsnSummary: (json['show_hsn_summary'] as bool?) ?? true,
        showAmountInWords: (json['show_amount_in_words'] as bool?) ?? true,
        showRoundOff: (json['show_round_off'] as bool?) ?? true,
      );

  final String id;
  final String type;
  final bool enabled;
  final int order;
  final String? label;
  final String? text;
  final List<String> fields;
  final List<String> columns;
  final bool showHsnSummary;
  final bool showAmountInWords;
  final bool showRoundOff;

  bool get isRequiredSection => type == 'line_items' || type == 'totals';

  String get displayName => switch (type) {
        'header' => 'Institution header & crest',
        'title' => 'Document title',
        'meta' => 'Invoice & booking metadata',
        'bill_to' => 'Billed to block',
        'event' => 'Venue & event details',
        'line_items' => 'Line items table (required)',
        'tax_breakdown' => 'GST & SAC breakdown',
        'deposit_note' => 'Security deposit section',
        'totals' => 'Totals & amount in words (required)',
        'bank_details' => 'College bank details',
        'terms' => 'Terms & conditions',
        'notes' => 'Additional notes',
        'signature' => 'Authorised signatory',
        'qr' => 'Verification QR code',
        'footer' => 'Invoice footer',
        _ => type,
      };

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'type': type,
        'enabled': enabled,
        'order': order,
        if (label != null) 'label': label,
        if (text != null) 'text': text,
        if (fields.isNotEmpty) 'fields': fields,
        if (columns.isNotEmpty) 'columns': columns,
        if (type == 'tax_breakdown') 'show_hsn_summary': showHsnSummary,
        if (type == 'totals') 'show_amount_in_words': showAmountInWords,
        if (type == 'totals') 'show_round_off': showRoundOff,
      };

  InvoiceSectionItem copyWith({
    bool? enabled,
    int? order,
    String? label,
    String? text,
    List<String>? fields,
    List<String>? columns,
    bool? showHsnSummary,
    bool? showAmountInWords,
    bool? showRoundOff,
  }) {
    return InvoiceSectionItem(
      id: id,
      type: type,
      enabled: isRequiredSection || (enabled ?? this.enabled),
      order: order ?? this.order,
      label: label ?? this.label,
      text: text ?? this.text,
      fields: fields ?? this.fields,
      columns: columns ?? this.columns,
      showHsnSummary: showHsnSummary ?? this.showHsnSummary,
      showAmountInWords: showAmountInWords ?? this.showAmountInWords,
      showRoundOff: showRoundOff ?? this.showRoundOff,
    );
  }
}

@immutable
class InvoiceTemplateDefinitionModel {
  const InvoiceTemplateDefinitionModel({
    required this.key,
    required this.version,
    required this.status,
    required this.paperSize,
    required this.orientation,
    required this.marginsMm,
    required this.fontFamily,
    required this.headingFont,
    required this.accentHex,
    required this.tableStyle,
    required this.invoicePattern,
    required this.creditNotePattern,
    required this.watermarkEnabled,
    required this.watermarkText,
    required this.watermarkOpacity,
    required this.sections,
    required this.labels,
  });

  factory InvoiceTemplateDefinitionModel.fromApi(Map<String, dynamic> raw) {
    final def = (raw['definition'] as Map?)?.cast<String, dynamic>() ?? raw;
    final page = (def['page'] as Map?)?.cast<String, dynamic>() ?? const {};
    final theme = (def['theme'] as Map?)?.cast<String, dynamic>() ?? const {};
    final numCfg =
        (def['numbering'] as Map?)?.cast<String, dynamic>() ?? const {};
    final wm =
        (def['watermark'] as Map?)?.cast<String, dynamic>() ?? const {};
    final rawLabels =
        (def['labels'] as Map?)?.cast<String, dynamic>() ?? const {};

    return InvoiceTemplateDefinitionModel(
      key: (raw['key'] as String?) ?? 'default',
      version: (raw['version'] as num?)?.toInt() ?? 1,
      status: VersionedDocStatus.fromWire(
        (raw['status'] as String?) ?? 'published',
      ),
      paperSize: (page['size'] as String?) ?? 'A4',
      orientation: (page['orientation'] as String?) ?? 'portrait',
      marginsMm: [
        for (final m in (page['margins_mm'] as List?) ?? const [14, 14, 16, 14])
          (m as num).toInt(),
      ],
      fontFamily: (theme['font_family'] as String?) ?? 'Inter',
      headingFont: (theme['heading_font'] as String?) ?? 'Fraunces',
      accentHex: (theme['accent'] as String?) ?? '#B08D57',
      tableStyle: (theme['table_style'] as String?) ?? 'hairline',
      invoicePattern:
          (numCfg['pattern'] as String?) ?? 'SJB/{FY}/{SEQ:5}',
      creditNotePattern:
          (numCfg['credit_note_pattern'] as String?) ?? 'SJB/CN/{FY}/{SEQ:5}',
      watermarkEnabled: (wm['enabled'] as bool?) ?? false,
      watermarkText: (wm['text'] as String?) ?? 'PAID',
      watermarkOpacity: (wm['opacity'] as num?)?.toDouble() ?? 0.06,
      sections: [
        for (final s in (def['sections'] as List?) ?? const [])
          if (s is Map) InvoiceSectionItem.fromJson(s.cast<String, dynamic>()),
      ],
      labels: rawLabels.map((k, v) => MapEntry(k, v.toString())),
    );
  }

  final String key;
  final int version;
  final VersionedDocStatus status;
  final String paperSize;
  final String orientation;
  final List<int> marginsMm;
  final String fontFamily;
  final String headingFont;
  final String accentHex;
  final String tableStyle;
  final String invoicePattern;
  final String creditNotePattern;
  final bool watermarkEnabled;
  final String watermarkText;
  final double watermarkOpacity;
  final List<InvoiceSectionItem> sections;
  final Map<String, String> labels;

  Map<String, dynamic> toDefinitionJson() => <String, dynamic>{
        'page': <String, dynamic>{
          'size': paperSize,
          'orientation': orientation,
          'margins_mm': marginsMm,
        },
        'theme': <String, dynamic>{
          'font_family': fontFamily,
          'heading_font': headingFont,
          'accent': accentHex,
          'text': '#14202E',
          'table_style': tableStyle,
        },
        'numbering': <String, dynamic>{
          'pattern': invoicePattern,
          'credit_note_pattern': creditNotePattern,
        },
        'sections': [
          for (var i = 0; i < sections.length; i++)
            sections[i].copyWith(order: i + 1).toJson(),
        ],
        'watermark': <String, dynamic>{
          'enabled': watermarkEnabled,
          'text': watermarkText,
          'opacity': watermarkOpacity,
        },
        'labels': labels,
        'account_notes':
            'Default GST tax invoice template — to be confirmed with the college accounts office.',
      };

  InvoiceTemplateDefinitionModel copyWith({
    int? version,
    VersionedDocStatus? status,
    String? paperSize,
    String? orientation,
    List<int>? marginsMm,
    String? fontFamily,
    String? headingFont,
    String? accentHex,
    String? tableStyle,
    String? invoicePattern,
    String? creditNotePattern,
    bool? watermarkEnabled,
    String? watermarkText,
    double? watermarkOpacity,
    List<InvoiceSectionItem>? sections,
    Map<String, String>? labels,
  }) {
    return InvoiceTemplateDefinitionModel(
      key: key,
      version: version ?? this.version,
      status: status ?? this.status,
      paperSize: paperSize ?? this.paperSize,
      orientation: orientation ?? this.orientation,
      marginsMm: marginsMm ?? this.marginsMm,
      fontFamily: fontFamily ?? this.fontFamily,
      headingFont: headingFont ?? this.headingFont,
      accentHex: accentHex ?? this.accentHex,
      tableStyle: tableStyle ?? this.tableStyle,
      invoicePattern: invoicePattern ?? this.invoicePattern,
      creditNotePattern: creditNotePattern ?? this.creditNotePattern,
      watermarkEnabled: watermarkEnabled ?? this.watermarkEnabled,
      watermarkText: watermarkText ?? this.watermarkText,
      watermarkOpacity: watermarkOpacity ?? this.watermarkOpacity,
      sections: sections ?? this.sections,
      labels: labels ?? this.labels,
    );
  }
}

@immutable
class InvoiceTemplatePreviewResult {
  const InvoiceTemplatePreviewResult({
    required this.pageCount,
    this.pngBytes,
    this.pdfBytes,
  });

  final int pageCount;
  final Uint8List? pngBytes;
  final Uint8List? pdfBytes;
}

@immutable
class RolePermissionRow {
  const RolePermissionRow({
    required this.id,
    required this.name,
    required this.displayName,
    required this.description,
    required this.isSystem,
    required this.permissions,
  });

  final String id;
  final String name;
  final String displayName;
  final String description;
  final bool isSystem;
  final List<String> permissions;

  RolePermissionRow copyWith({List<String>? permissions}) => RolePermissionRow(
        id: id,
        name: name,
        displayName: displayName,
        description: description,
        isSystem: isSystem,
        permissions: permissions ?? this.permissions,
      );
}

@immutable
class PermissionDescriptor {
  const PermissionDescriptor({
    required this.code,
    required this.plainLabel,
    required this.group,
  });

  final String code;
  final String plainLabel;
  final String group;
}

@immutable
class IntegrationHealthItem {
  const IntegrationHealthItem({
    required this.key,
    required this.name,
    required this.modeLabel,
    required this.healthy,
    required this.guidance,
    required this.lastCheckedLabel,
  });

  final String key;
  final String name;
  final String modeLabel;
  final bool healthy;
  final String guidance;
  final String lastCheckedLabel;
}

@immutable
class AiWeightsConfig {
  const AiWeightsConfig({
    required this.enabled,
    required this.capacity,
    required this.facilities,
    required this.budget,
    required this.availability,
    required this.extras,
    required this.monthlyBudgetPaise,
    required this.spentThisMonthPaise,
  });

  final bool enabled;
  final double capacity;
  final double facilities;
  final double budget;
  final double availability;
  final double extras;
  final int monthlyBudgetPaise;
  final int spentThisMonthPaise;

  double get sum => capacity + facilities + budget + availability + extras;

  AiWeightsConfig normalized() {
    final total = sum <= 0 ? 1.0 : sum;
    return copyWith(
      capacity: capacity / total,
      facilities: facilities / total,
      budget: budget / total,
      availability: availability / total,
      extras: extras / total,
    );
  }

  AiWeightsConfig copyWith({
    bool? enabled,
    double? capacity,
    double? facilities,
    double? budget,
    double? availability,
    double? extras,
    int? monthlyBudgetPaise,
  }) {
    return AiWeightsConfig(
      enabled: enabled ?? this.enabled,
      capacity: capacity ?? this.capacity,
      facilities: facilities ?? this.facilities,
      budget: budget ?? this.budget,
      availability: availability ?? this.availability,
      extras: extras ?? this.extras,
      monthlyBudgetPaise: monthlyBudgetPaise ?? this.monthlyBudgetPaise,
      spentThisMonthPaise: spentThisMonthPaise,
    );
  }
}

@immutable
class FeatureFlagItem {
  const FeatureFlagItem({
    required this.key,
    required this.title,
    required this.description,
    required this.enabled,
  });

  final String key;
  final String title;
  final String description;
  final bool enabled;

  FeatureFlagItem copyWith({bool? enabled}) => FeatureFlagItem(
        key: key,
        title: title,
        description: description,
        enabled: enabled ?? this.enabled,
      );
}

@immutable
class AuditLogItem {
  const AuditLogItem({
    required this.id,
    required this.actorLabel,
    required this.actorRole,
    required this.action,
    required this.entity,
    required this.entityId,
    required this.summary,
    required this.createdAtLabel,
    required this.diffs,
  });

  final String id;
  final String actorLabel;
  final String actorRole;
  final String action;
  final String entity;
  final String entityId;
  final String summary;
  final String createdAtLabel;
  final List<({String field, String before, String after})> diffs;
}

@immutable
class SystemStatusSnapshot {
  const SystemStatusSnapshot({
    required this.environment,
    required this.appVersion,
    required this.lastBackupLabel,
    required this.queuedJobs,
    required this.completedJobs,
    required this.failedJobs,
    required this.cronSchedules,
    required this.deadLetters,
  });

  final String environment;
  final String appVersion;
  final String lastBackupLabel;
  final int queuedJobs;
  final int completedJobs;
  final int failedJobs;
  final List<({String name, String schedule, String description})> cronSchedules;
  final List<({String jobId, String jobName, String error, String failedAt})>
      deadLetters;
}
