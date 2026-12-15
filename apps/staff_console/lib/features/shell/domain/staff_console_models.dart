import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/foundation.dart';

enum AutomaticCheckStatus { pass, warn, fail }

@immutable
class StaffAutomaticCheck {
  const StaffAutomaticCheck({
    required this.key,
    required this.title,
    required this.explanation,
    required this.status,
  });

  final String key;
  final String title;
  final String explanation;
  final AutomaticCheckStatus status;
}

enum ApprovalStepState { pending, approved, rejected, skipped }

@immutable
class StaffApprovalStep {
  const StaffApprovalStep({
    required this.stepOrder,
    required this.requiredRole,
    required this.state,
    this.decidedByName,
    this.decidedAtUtc,
    this.note,
  });

  final int stepOrder;
  final String requiredRole;
  final ApprovalStepState state;
  final String? decidedByName;
  final DateTime? decidedAtUtc;
  final String? note;

  StaffApprovalStep copyWith({
    ApprovalStepState? state,
    String? decidedByName,
    DateTime? decidedAtUtc,
    String? note,
  }) {
    return StaffApprovalStep(
      stepOrder: stepOrder,
      requiredRole: requiredRole,
      state: state ?? this.state,
      decidedByName: decidedByName ?? this.decidedByName,
      decidedAtUtc: decidedAtUtc ?? this.decidedAtUtc,
      note: note ?? this.note,
    );
  }
}

@immutable
class StaffApprovalProgress {
  const StaffApprovalProgress({
    required this.policyName,
    required this.mode,
    required this.steps,
    required this.allowedRolesNow,
    required this.blockAdminOnly,
    required this.isSatisfied,
    required this.isRejected,
    required this.summaryText,
    this.nextActor,
  });

  final String policyName;
  final ApprovalPolicyMode mode;
  final List<StaffApprovalStep> steps;
  final List<String> allowedRolesNow;
  final bool blockAdminOnly;
  final bool isSatisfied;
  final bool isRejected;
  final String summaryText;
  final String? nextActor;

  int get totalSteps => steps.length;
  int get completedSteps =>
      steps.where((s) => s.state == ApprovalStepState.approved).length;
}

@immutable
class StaffBookingDocument {
  const StaffBookingDocument({
    required this.id,
    required this.kind,
    required this.filename,
    required this.mime,
    required this.sizeBytes,
    required this.status,
    required this.previewUrl,
    this.summaryNote,
  });

  final String id;
  final DocumentKind kind;
  final String filename;
  final String mime;
  final int sizeBytes;
  final DocumentStatus status;
  final String previewUrl;
  final String? summaryNote;
}

@immutable
class StaffBookingAddonItem {
  const StaffBookingAddonItem({
    required this.id,
    required this.name,
    required this.quantity,
    required this.unit,
    required this.unitPricePaise,
  });

  final String id;
  final String name;
  final int quantity;
  final AddonUnit unit;
  final int unitPricePaise;

  int get totalPaise => quantity * unitPricePaise;
}

@immutable
class StaffRenterHistory {
  const StaffRenterHistory({
    required this.totalBookings,
    required this.completedBookings,
    required this.cancelledBookings,
    required this.rejectedBookings,
  });

  final int totalBookings;
  final int completedBookings;
  final int cancelledBookings;
  final int rejectedBookings;
}

@immutable
class StaffTimelineEntry {
  const StaffTimelineEntry({
    required this.id,
    required this.type,
    required this.title,
    required this.occurredAtUtc,
    this.bookingId,
    this.actorName,
    this.note,
    this.metadata = const <String, dynamic>{},
  });

  final String id;
  final BookingEventType type;
  final String title;
  final DateTime occurredAtUtc;
  final String? bookingId;
  final String? actorName;
  final String? note;
  final Map<String, dynamic> metadata;
}

@immutable
class StaffConsoleBooking {
  const StaffConsoleBooking({
    required this.id,
    required this.referenceCode,
    required this.venueId,
    required this.venueName,
    required this.venueCapacity,
    required this.eventName,
    required this.layoutLabel,
    required this.renterId,
    required this.renterName,
    required this.organisationName,
    required this.renterCategory,
    required this.renterVerified,
    required this.startsAtUtc,
    required this.endsAtUtc,
    required this.attendees,
    required this.totalPayablePaise,
    required this.status,
    required this.version,
    required this.needsPrincipal,
    required this.escalationReasons,
    required this.approvalProgress,
    required this.checks,
    required this.quote,
    required this.addons,
    required this.documents,
    required this.renterHistory,
    required this.timeline,
    required this.notes,
    required this.callLogs,
    required this.createdAtUtc,
    required this.slaTargetHours,
    this.eventType = '',
    this.purpose = '',
    this.aiSummary = '',
    this.aiKeyword = '',
    this.venueCategory = '',
    this.renterEmail,
    this.renterPhone,
    this.renterGstin,
    this.venueThumbUrl,
    this.paymentDeadlineHours = 24,
    this.paymentDeadlineUtc,
    this.conditions = const <String>[],
    this.rejectionReason,
    this.decidedByName,
    this.decidedByRole,
    this.decidedAtUtc,
    this.isNewRealtime = false,
  });

  final String id;
  final String referenceCode;
  final String venueId;
  final String venueName;
  final int venueCapacity;
  final String eventName;
  final String eventType;
  final String purpose;
  final String aiSummary;
  final String aiKeyword;
  final String venueCategory;
  final String layoutLabel;
  final String renterId;
  final String renterName;
  final String organisationName;
  final RenterCategory renterCategory;
  final bool renterVerified;
  final String? renterEmail;
  final String? renterPhone;
  final String? renterGstin;
  final String? venueThumbUrl;
  final DateTime startsAtUtc;
  final DateTime endsAtUtc;
  final int attendees;
  final int totalPayablePaise;
  final BookingStatus status;
  final int version;
  final bool needsPrincipal;
  final List<String> escalationReasons;
  final StaffApprovalProgress approvalProgress;
  final List<StaffAutomaticCheck> checks;
  final PriceQuoteDto quote;
  final List<StaffBookingAddonItem> addons;
  final List<StaffBookingDocument> documents;
  final StaffRenterHistory renterHistory;
  final List<StaffTimelineEntry> timeline;
  final List<StaffTimelineEntry> notes;
  final List<StaffTimelineEntry> callLogs;
  final DateTime createdAtUtc;
  final int slaTargetHours;
  final int paymentDeadlineHours;
  final DateTime? paymentDeadlineUtc;
  final List<String> conditions;
  final String? rejectionReason;
  final String? decidedByName;
  final String? decidedByRole;
  final DateTime? decidedAtUtc;
  final bool isNewRealtime;

  bool get needsDecision =>
      status == BookingStatus.requested || status == BookingStatus.underReview;

  bool get hasFailingChecks =>
      checks.any((c) => c.status == AutomaticCheckStatus.fail);

  bool get isEligibleForBulkApprove =>
      needsDecision && !needsPrincipal && !hasFailingChecks;

  double waitingHoursFrom(DateTime nowUtc) =>
      nowUtc.difference(createdAtUtc).inMinutes / 60.0;

  bool isSlaBreached(DateTime nowUtc) =>
      needsDecision && waitingHoursFrom(nowUtc) > slaTargetHours;

  String get displayOrganiser =>
      organisationName.isNotEmpty ? organisationName : renterName;

  /// Venue category icon derived from [venueCategory], [venueName], or [venueId].
  AppIcons get venueIcon {
    final cat = venueCategory.trim().toLowerCase();
    final combined = '$cat ${venueName.toLowerCase()} ${venueId.toLowerCase()}';
    if (cat == 'gallery' ||
        combined.contains('gallery') ||
        combined.contains('exhibition')) {
      return AppIcons.gallery;
    }
    if (cat == 'sports' ||
        combined.contains('stadium') ||
        combined.contains('sports') ||
        combined.contains('court') ||
        combined.contains('arena')) {
      return AppIcons.sports;
    }
    if (cat == 'outdoor' ||
        combined.contains('ground') ||
        combined.contains('outdoor') ||
        combined.contains('amphitheatre') ||
        combined.contains('lawn')) {
      return AppIcons.outdoor;
    }
    if (cat == 'conference' ||
        combined.contains('boardroom') ||
        combined.contains('board room') ||
        combined.contains('conference')) {
      return AppIcons.conference;
    }
    if (cat == 'seminar_hall' ||
        cat == 'seminar' ||
        combined.contains('seminar')) {
      return AppIcons.seminarHall;
    }
    return AppIcons.auditorium;
  }

  /// Crisp 1-line summary preferring backend [aiSummary], then [purpose].
  String get effectiveAiSummary {
    final trimmedAi = aiSummary.trim();
    if (trimmedAi.isNotEmpty) return trimmedAi;
    final trimmedPurpose = purpose.trim();
    if (trimmedPurpose.isNotEmpty) return trimmedPurpose;
    return plainEnglishSummary;
  }

  /// Short AI keyword pill preferring [aiKeyword], then [eventType].
  String get effectiveAiKeyword {
    final trimmedKey = aiKeyword.trim();
    if (trimmedKey.isNotEmpty) return trimmedKey;
    return eventType.trim();
  }

  /// Formatted requester + organisation line for request preview cards.
  String get organiserSubtitle {
    if (organisationName.isNotEmpty && organisationName != renterName) {
      return '$renterName · $organisationName';
    }
    return renterName;
  }

  String get plainEnglishSummary {
    final dateStr = formatDateIst(startsAtUtc);
    final startStr = formatTimeIst(startsAtUtc, includeIstSuffix: false);
    final endStr = formatTimeIst(endsAtUtc);
    final title = eventName.trim().isNotEmpty ? eventName.trim() : 'Campus event';
    return '$title · $displayOrganiser requests $venueName on $dateStr, '
        '$startStr to $endStr, for ${formatGuests(attendees)}.';
  }

  StaffConsoleBooking copyWith({
    BookingStatus? status,
    int? version,
    bool? needsPrincipal,
    List<String>? escalationReasons,
    StaffApprovalProgress? approvalProgress,
    int? paymentDeadlineHours,
    DateTime? paymentDeadlineUtc,
    bool clearPaymentDeadline = false,
    List<String>? conditions,
    String? rejectionReason,
    bool clearRejectionReason = false,
    String? decidedByName,
    String? decidedByRole,
    DateTime? decidedAtUtc,
    bool clearDecisionActor = false,
    List<StaffTimelineEntry>? timeline,
    List<StaffTimelineEntry>? notes,
    List<StaffTimelineEntry>? callLogs,
    List<StaffBookingDocument>? documents,
    String? aiSummary,
    String? aiKeyword,
    String? venueCategory,
    bool? isNewRealtime,
  }) {
    return StaffConsoleBooking(
      id: id,
      referenceCode: referenceCode,
      venueId: venueId,
      venueName: venueName,
      venueCapacity: venueCapacity,
      venueCategory: venueCategory ?? this.venueCategory,
      eventName: eventName,
      eventType: eventType,
      purpose: purpose,
      aiSummary: aiSummary ?? this.aiSummary,
      aiKeyword: aiKeyword ?? this.aiKeyword,
      layoutLabel: layoutLabel,
      renterId: renterId,
      renterName: renterName,
      organisationName: organisationName,
      renterCategory: renterCategory,
      renterVerified: renterVerified,
      renterEmail: renterEmail,
      renterPhone: renterPhone,
      renterGstin: renterGstin,
      venueThumbUrl: venueThumbUrl,
      startsAtUtc: startsAtUtc,
      endsAtUtc: endsAtUtc,
      attendees: attendees,
      totalPayablePaise: totalPayablePaise,
      status: status ?? this.status,
      version: version ?? this.version,
      needsPrincipal: needsPrincipal ?? this.needsPrincipal,
      escalationReasons: escalationReasons ?? this.escalationReasons,
      approvalProgress: approvalProgress ?? this.approvalProgress,
      checks: checks,
      quote: quote,
      addons: addons,
      documents: documents ?? this.documents,
      renterHistory: renterHistory,
      timeline: timeline ?? this.timeline,
      notes: notes ?? this.notes,
      callLogs: callLogs ?? this.callLogs,
      createdAtUtc: createdAtUtc,
      slaTargetHours: slaTargetHours,
      paymentDeadlineHours: paymentDeadlineHours ?? this.paymentDeadlineHours,
      paymentDeadlineUtc: clearPaymentDeadline
          ? null
          : (paymentDeadlineUtc ?? this.paymentDeadlineUtc),
      conditions: conditions ?? this.conditions,
      rejectionReason: clearRejectionReason
          ? null
          : (rejectionReason ?? this.rejectionReason),
      decidedByName: clearDecisionActor
          ? null
          : (decidedByName ?? this.decidedByName),
      decidedByRole: clearDecisionActor
          ? null
          : (decidedByRole ?? this.decidedByRole),
      decidedAtUtc:
          clearDecisionActor ? null : (decidedAtUtc ?? this.decidedAtUtc),
      isNewRealtime: isNewRealtime ?? this.isNewRealtime,
    );
  }
}

@immutable
class DecisionOutcome {
  const DecisionOutcome({
    required this.booking,
    this.undoToken,
    this.undoExpiresAtUtc,
  });

  final StaffConsoleBooking booking;
  final String? undoToken;
  final DateTime? undoExpiresAtUtc;
}

@immutable
class BulkDecisionItemStatus {
  const BulkDecisionItemStatus({
    required this.bookingId,
    required this.referenceCode,
    required this.ok,
    this.message,
  });

  final String bookingId;
  final String referenceCode;
  final bool ok;
  final String? message;
}

@immutable
class BulkDecisionOutcome {
  const BulkDecisionOutcome({
    required this.succeeded,
    required this.failed,
    required this.results,
  });

  final int succeeded;
  final int failed;
  final List<BulkDecisionItemStatus> results;
}

enum QueueTriageTab {
  needsDecision('Needs decision'),
  waitingRenter('Waiting for renter'),
  awaitingPayment('Approved awaiting payment'),
  confirmed('Confirmed'),
  all('All');

  const QueueTriageTab(this.label);
  final String label;
}

enum QueueSortOption {
  waitingDesc('Longest waiting'),
  createdDesc('Newest first'),
  dateAsc('Event date'),
  amountDesc('Highest amount');

  const QueueSortOption(this.label);
  final String label;
}

@immutable
class QueueFilterState {
  const QueueFilterState({
    this.triageTab = QueueTriageTab.needsDecision,
    this.status,
    this.venueId,
    this.renterCategory,
    this.needsPrincipalOnly = false,
    this.minAmountPaise,
    this.dateFromUtc,
    this.dateToUtc,
    this.searchQuery = '',
    this.sort = QueueSortOption.waitingDesc,
  });

  final QueueTriageTab triageTab;
  final BookingStatus? status;
  final String? venueId;
  final RenterCategory? renterCategory;
  final bool needsPrincipalOnly;
  final int? minAmountPaise;
  final DateTime? dateFromUtc;
  final DateTime? dateToUtc;
  final String searchQuery;
  final QueueSortOption sort;

  int get activeFilterCount {
    var count = 0;
    if (status != null) count++;
    if (venueId != null) count++;
    if (renterCategory != null) count++;
    if (needsPrincipalOnly) count++;
    if (minAmountPaise != null && minAmountPaise! > 0) count++;
    if (dateFromUtc != null || dateToUtc != null) count++;
    return count;
  }

  QueueFilterState copyWith({
    QueueTriageTab? triageTab,
    BookingStatus? status,
    bool clearStatus = false,
    String? venueId,
    bool clearVenue = false,
    RenterCategory? renterCategory,
    bool clearRenterCategory = false,
    bool? needsPrincipalOnly,
    int? minAmountPaise,
    bool clearMinAmount = false,
    DateTime? dateFromUtc,
    DateTime? dateToUtc,
    bool clearDateRange = false,
    String? searchQuery,
    QueueSortOption? sort,
  }) {
    return QueueFilterState(
      triageTab: triageTab ?? this.triageTab,
      status: clearStatus ? null : (status ?? this.status),
      venueId: clearVenue ? null : (venueId ?? this.venueId),
      renterCategory: clearRenterCategory
          ? null
          : (renterCategory ?? this.renterCategory),
      needsPrincipalOnly: needsPrincipalOnly ?? this.needsPrincipalOnly,
      minAmountPaise:
          clearMinAmount ? null : (minAmountPaise ?? this.minAmountPaise),
      dateFromUtc: clearDateRange ? null : (dateFromUtc ?? this.dateFromUtc),
      dateToUtc: clearDateRange ? null : (dateToUtc ?? this.dateToUtc),
      searchQuery: searchQuery ?? this.searchQuery,
      sort: sort ?? this.sort,
    );
  }
}

@immutable
class SavedQueueView {
  const SavedQueueView({
    required this.id,
    required this.name,
    required this.filters,
    this.isPinned = false,
  });

  final String id;
  final String name;
  final QueueFilterState filters;
  final bool isPinned;

  SavedQueueView copyWith({
    String? name,
    QueueFilterState? filters,
    bool? isPinned,
  }) {
    return SavedQueueView(
      id: id,
      name: name ?? this.name,
      filters: filters ?? this.filters,
      isPinned: isPinned ?? this.isPinned,
    );
  }
}

enum CalendarEventKind { booking, block }

enum CalendarColorKey {
  confirmed('Confirmed'),
  pendingHold('Pending hold'),
  internal('Internal event'),
  institutePriority('Institute priority'),
  maintenance('Maintenance / block');

  const CalendarColorKey(this.label);
  final String label;
}

@immutable
class StaffCalendarEvent {
  const StaffCalendarEvent({
    required this.id,
    required this.kind,
    required this.colorKey,
    required this.venueId,
    required this.venueName,
    required this.title,
    required this.startsAtUtc,
    required this.endsAtUtc,
    this.reference,
    this.status,
    this.renterName,
    this.needsPrincipal = false,
    this.blockReason,
    this.notes,
    this.bookingId,
  });

  final String id;
  final CalendarEventKind kind;
  final CalendarColorKey colorKey;
  final String venueId;
  final String venueName;
  final String title;
  final DateTime startsAtUtc;
  final DateTime endsAtUtc;
  final String? reference;
  final BookingStatus? status;
  final String? renterName;
  final bool needsPrincipal;
  final BlockReason? blockReason;
  final String? notes;
  final String? bookingId;
}

@immutable
class CalendarConflictInfo {
  const CalendarConflictInfo({
    required this.bookingId,
    required this.referenceCode,
    required this.renterName,
    required this.startsAtUtc,
    required this.endsAtUtc,
    required this.status,
    required this.options,
  });

  final String bookingId;
  final String referenceCode;
  final String renterName;
  final DateTime startsAtUtc;
  final DateTime endsAtUtc;
  final BookingStatus status;
  final List<String> options;
}

@immutable
class PriorityReservationOutcome {
  const PriorityReservationOutcome({
    required this.blockId,
    required this.event,
    required this.affectedBookings,
    required this.undoToken,
    required this.undoExpiresAtUtc,
  });

  final String blockId;
  final StaffCalendarEvent event;
  final List<CalendarConflictInfo> affectedBookings;
  final String undoToken;
  final DateTime undoExpiresAtUtc;
}

@immutable
class HeatmapCellData {
  const HeatmapCellData({
    required this.weekday,
    required this.hour,
    required this.bookingCount,
    required this.intensity,
  });

  final int weekday;
  final int hour;
  final int bookingCount;
  final double intensity;
}

@immutable
class RevenuePointData {
  const RevenuePointData({
    required this.label,
    required this.grossPaise,
    required this.netPaise,
  });

  final String label;
  final int grossPaise;
  final int netPaise;
}

@immutable
class ExecutiveHeadlineStats {
  const ExecutiveHeadlineStats({
    required this.totalBookings,
    required this.confirmedBookings,
    required this.netRevenuePaise,
    required this.utilisationPercent,
    required this.pendingPrincipalApprovals,
    required this.medianTurnaroundHours,
  });

  final int totalBookings;
  final int confirmedBookings;
  final int netRevenuePaise;
  final double utilisationPercent;
  final int pendingPrincipalApprovals;
  final double medianTurnaroundHours;
}

@immutable
class StaffDashboardRichData {
  const StaffDashboardRichData({
    required this.kpis,
    required this.utilisationKpi,
    required this.pendingQueue,
    required this.todaySchedule,
    required this.upcoming7Days,
    required this.recentActivity,
    required this.executiveSummaryParagraph,
    required this.executiveHeadline,
    required this.heatmap,
    required this.revenueSeries,
  });

  final List<KpiMetricDto> kpis;
  final KpiMetricDto utilisationKpi;
  final List<StaffConsoleBooking> pendingQueue;
  final List<StaffCalendarEvent> todaySchedule;
  final List<StaffCalendarEvent> upcoming7Days;
  final List<StaffTimelineEntry> recentActivity;
  final String executiveSummaryParagraph;
  final ExecutiveHeadlineStats executiveHeadline;
  final List<HeatmapCellData> heatmap;
  final List<RevenuePointData> revenueSeries;
}

@immutable
class StaffNotificationItem {
  const StaffNotificationItem({
    required this.id,
    required this.event,
    required this.title,
    required this.body,
    required this.isRead,
    required this.createdAtUtc,
    this.bookingId,
    this.bookingReference,
  });

  final String id;
  final NotificationEvent event;
  final String title;
  final String body;
  final bool isRead;
  final DateTime createdAtUtc;
  final String? bookingId;
  final String? bookingReference;

  StaffNotificationItem copyWith({bool? isRead}) {
    return StaffNotificationItem(
      id: id,
      event: event,
      title: title,
      body: body,
      isRead: isRead ?? this.isRead,
      createdAtUtc: createdAtUtc,
      bookingId: bookingId,
      bookingReference: bookingReference,
    );
  }
}

@immutable
class PassVerificationOutcome {
  const PassVerificationOutcome({
    required this.valid,
    required this.message,
    this.bookingId,
    this.referenceCode,
    this.venueName,
    this.renterName,
    this.startsAtUtc,
    this.endsAtUtc,
    this.attendees,
  });

  final bool valid;
  final String message;
  final String? bookingId;
  final String? referenceCode;
  final String? venueName;
  final String? renterName;
  final DateTime? startsAtUtc;
  final DateTime? endsAtUtc;
  final int? attendees;
}

@immutable
class StaffPaymentRecord {
  const StaffPaymentRecord({
    required this.id,
    required this.bookingId,
    required this.bookingReference,
    required this.venueName,
    required this.renterName,
    required this.amountPaise,
    required this.status,
    required this.method,
    required this.createdAtUtc,
    this.capturedAtUtc,
    this.providerOrderId,
  });

  final String id;
  final String bookingId;
  final String bookingReference;
  final String venueName;
  final String renterName;
  final int amountPaise;
  final PaymentStatus status;
  final PaymentMethodKind method;
  final DateTime createdAtUtc;
  final DateTime? capturedAtUtc;
  final String? providerOrderId;
}

@immutable
class StaffDepositRecord {
  const StaffDepositRecord({
    required this.id,
    required this.bookingId,
    required this.bookingReference,
    required this.venueName,
    required this.renterName,
    required this.amountPaise,
    required this.status,
    required this.eventEndsAtUtc,
    required this.eligibleAtUtc,
    required this.isDue,
    this.releasedAmountPaise = 0,
  });

  final String id;
  final String bookingId;
  final String bookingReference;
  final String venueName;
  final String renterName;
  final int amountPaise;
  final DepositStatus status;
  final DateTime eventEndsAtUtc;
  final DateTime eligibleAtUtc;
  final bool isDue;
  final int releasedAmountPaise;
}

@immutable
class StaffInvoiceRecord {
  const StaffInvoiceRecord({
    required this.id,
    required this.number,
    required this.bookingId,
    required this.bookingReference,
    required this.renterName,
    required this.venueName,
    required this.kind,
    required this.taxablePaise,
    required this.gstPaise,
    required this.depositPaise,
    required this.totalPaise,
    required this.issuedAtUtc,
    required this.gstSplitLabel,
  });

  final String id;
  final String number;
  final String bookingId;
  final String bookingReference;
  final String renterName;
  final String venueName;
  final String kind;
  final int taxablePaise;
  final int gstPaise;
  final int depositPaise;
  final int totalPaise;
  final DateTime issuedAtUtc;
  final String gstSplitLabel;
}

@immutable
class StaffReconciliationSummary {
  const StaffReconciliationSummary({
    required this.dateIst,
    required this.totalRecords,
    required this.matchedCount,
    required this.mismatchCount,
    required this.totalCapturedPaise,
  });

  final DateTime dateIst;
  final int totalRecords;
  final int matchedCount;
  final int mismatchCount;
  final int totalCapturedPaise;
}

enum RealtimeConnectionState { connected, reconnecting, offline }

enum StaffRealtimeEventType {
  requestCreated('request.created'),
  requestUpdated('request.updated'),
  requestDecided('request.decided'),
  calendarChanged('calendar.changed'),
  paymentCaptured('payment.captured'),
  notificationCreated('notification.created');

  const StaffRealtimeEventType(this.wireValue);
  final String wireValue;
}

@immutable
class StaffRealtimeEvent {
  const StaffRealtimeEvent({
    required this.id,
    required this.type,
    required this.summary,
    required this.occurredAtUtc,
    this.bookingId,
  });

  final String id;
  final StaffRealtimeEventType type;
  final String summary;
  final DateTime occurredAtUtc;
  final String? bookingId;
}
