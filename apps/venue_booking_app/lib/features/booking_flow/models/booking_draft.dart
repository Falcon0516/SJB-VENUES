import 'dart:convert';

import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/foundation.dart';

/// Slot selection granularity in step 1 of the booking flow.
enum BookingSlotMode {
  hourly('hourly', 'Hourly'),
  daily('daily', 'Daily');

  const BookingSlotMode(this.wireValue, this.label);
  final String wireValue;
  final String label;

  static BookingSlotMode fromWire(String? value) => values.firstWhere(
        (m) => m.wireValue == value,
        orElse: () => BookingSlotMode.hourly,
      );
}

/// Supported room seating arrangements in step 2.
enum SeatingLayout {
  theatre(
    wireValue: 'theatre',
    label: 'Theatre',
    description: 'Rows facing the stage for talks and ceremonies.',
    capacityFactor: 1,
    icon: AppIcons.seatingTheatre,
  ),
  classroom(
    wireValue: 'classroom',
    label: 'Classroom',
    description: 'Desks and chairs suited to workshops and exams.',
    capacityFactor: 0.60,
    icon: AppIcons.seatingClassroom,
  ),
  banquet(
    wireValue: 'banquet',
    label: 'Banquet',
    description: 'Round tables for formal dining and receptions.',
    capacityFactor: 0.45,
    icon: AppIcons.seatingBanquet,
  ),
  cabaret(
    wireValue: 'cabaret',
    label: 'Cabaret',
    description: 'Open-front tables ideal for panels and group collaboration.',
    capacityFactor: 0.40,
    icon: AppIcons.seatingCabaret,
  );

  const SeatingLayout({
    required this.wireValue,
    required this.label,
    required this.description,
    required this.capacityFactor,
    required this.icon,
  });

  final String wireValue;
  final String label;
  final String description;
  final double capacityFactor;
  final AppIcons icon;

  int effectiveCapacity(int venueMaxCapacity) =>
      (venueMaxCapacity * capacityFactor).floor().clamp(1, venueMaxCapacity);

  static SeatingLayout fromWire(String? value) => values.firstWhere(
        (l) => l.wireValue == value,
        orElse: () => SeatingLayout.theatre,
      );
}

/// Supported event types matching A08 decor event assets.
enum BookingEventKind {
  conference('conference', 'Conference / Symposium'),
  workshop('workshop', 'Workshop / Training'),
  ceremony('ceremony', 'Ceremony / Convocation'),
  cultural('cultural', 'Cultural Programme'),
  exhibition('exhibition', 'Exhibition / Expo'),
  reception('reception', 'Reception / Dinner'),
  sports('sports', 'Sports Tournament');

  const BookingEventKind(this.wireValue, this.label);
  final String wireValue;
  final String label;

  static BookingEventKind fromWire(String? value) => values.firstWhere(
        (e) => e.wireValue == value,
        orElse: () => BookingEventKind.conference,
      );
}

/// Indian GST billing states for intra-state (CGST+SGST) vs inter-state (IGST) display.
@immutable
class IndianBillingState {
  const IndianBillingState({
    required this.code,
    required this.name,
  });

  final String code;
  final String name;

  bool get isInstituteState => code == '29';

  static const String instituteStateCode = '29';
  static const String instituteStateName = 'Karnataka';

  static const List<IndianBillingState> commonStates = [
    IndianBillingState(code: '29', name: 'Karnataka'),
    IndianBillingState(code: '33', name: 'Tamil Nadu'),
    IndianBillingState(code: '27', name: 'Maharashtra'),
    IndianBillingState(code: '36', name: 'Telangana'),
    IndianBillingState(code: '32', name: 'Kerala'),
    IndianBillingState(code: '37', name: 'Andhra Pradesh'),
    IndianBillingState(code: '07', name: 'Delhi'),
    IndianBillingState(code: '24', name: 'Gujarat'),
    IndianBillingState(code: '09', name: 'Uttar Pradesh'),
    IndianBillingState(code: '19', name: 'West Bengal'),
  ];

  static IndianBillingState byCode(String? code) => commonStates.firstWhere(
        (s) => s.code == code,
        orElse: () => commonStates.first,
      );
}

/// Pre-fill payload passed from Customise recommendations or Venue Detail into Booking Flow.
@immutable
class BookingPrefillData {
  const BookingPrefillData({
    required this.venueId,
    required this.venueSlug,
    this.attendees,
    this.startsAtUtc,
    this.endsAtUtc,
    this.layout,
    this.eventType,
    this.addonQuantities = const <String, int>{},
  });

  final String venueId;
  final String venueSlug;
  final int? attendees;
  final DateTime? startsAtUtc;
  final DateTime? endsAtUtc;
  final SeatingLayout? layout;
  final BookingEventKind? eventType;
  final Map<String, int> addonQuantities;
}

/// Uploaded supporting document attached to a booking draft.
@immutable
class DraftDocumentItem {
  const DraftDocumentItem({
    required this.id,
    required this.kind,
    required this.fileName,
    required this.contentType,
    required this.byteSize,
    this.publicUrl,
    this.progress = 1.0,
    this.errorMessage,
    this.previewBytes,
  });

  factory DraftDocumentItem.fromJson(Map<String, dynamic> json) =>
      DraftDocumentItem(
        id: (json['id'] ?? '').toString(),
        kind: DocumentKind.fromWire((json['kind'] as String?) ?? 'other'),
        fileName: (json['file_name'] as String?) ?? 'document.pdf',
        contentType: (json['content_type'] as String?) ?? 'application/pdf',
        byteSize: (json['byte_size'] as num?)?.toInt() ?? 0,
        publicUrl: json['public_url'] as String?,
        progress: (json['progress'] as num?)?.toDouble() ?? 1.0,
        errorMessage: json['error_message'] as String?,
      );

  final String id;
  final DocumentKind kind;
  final String fileName;
  final String contentType;
  final int byteSize;
  final String? publicUrl;
  final double progress;
  final String? errorMessage;
  final Uint8List? previewBytes;

  bool get isUploading => progress < 1.0 && errorMessage == null;
  bool get isComplete => progress >= 1.0 && errorMessage == null;

  DraftDocumentItem copyWith({
    String? id,
    String? publicUrl,
    double? progress,
    String? errorMessage,
    bool clearError = false,
  }) {
    return DraftDocumentItem(
      id: id ?? this.id,
      kind: kind,
      fileName: fileName,
      contentType: contentType,
      byteSize: byteSize,
      publicUrl: publicUrl ?? this.publicUrl,
      progress: progress ?? this.progress,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      previewBytes: previewBytes,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind.wireValue,
        'file_name': fileName,
        'content_type': contentType,
        'byte_size': byteSize,
        'public_url': publicUrl,
        'progress': progress,
        'error_message': errorMessage,
      };
}

/// Persistent booking draft across the 4-step booking flow (Slot, Add-ons, Details, Review).
@immutable
class BookingDraft {
  const BookingDraft({
    required this.venueId,
    required this.venueSlug,
    required this.venueName,
    required this.venueCapacity,
    required this.bookingMode,
    required this.selectedDateIso,
    this.campusLocation = '',
    this.hourlyRatePaise = 0,
    this.halfDayRatePaise = 0,
    this.fullDayRatePaise = 0,
    this.cleaningFeePaise = 0,
    this.weekendSurchargePercent = 0,
    this.needsPrincipalAlways = false,
    this.operatingStartHour = 8.0,
    this.operatingEndHour = 20.0,
    this.slotMode = BookingSlotMode.hourly,
    this.rangeEndDateIso,
    this.startHour = 9.0,
    this.endHour = 15.0,
    this.holdId,
    this.holdExpiresAtIso,
    this.layout = SeatingLayout.theatre,
    this.addonQuantities = const <String, int>{},
    this.eventName = '',
    this.eventType = BookingEventKind.conference,
    this.attendees = 50,
    this.purpose = '',
    this.organiserNotes = '',
    this.documents = const <DraftDocumentItem>[],
    this.billingName = '',
    this.billingGstin = '',
    this.billingStateCode = IndianBillingState.instituteStateCode,
    this.acceptedTerms = false,
    this.acceptedCancellationPolicy = false,
    this.selectedMeetingSlotId,
    this.selectedMeetingSlotLabel,
    this.meetingLink,
    this.callbackRequested = false,
    this.currentStep = 0,
    this.editingBookingId,
    this.expectedVersion,
    this.idempotencyKey,
  });

  factory BookingDraft.fromVenue(
    VenueDetailDto detail, {
    required DateTime defaultIstDate,
    BookingPrefillData? prefill,
    AuthUserDto? user,
  }) {
    final summary = detail.summary;
    var date = DateTime.utc(
      defaultIstDate.year,
      defaultIstDate.month,
      defaultIstDate.day,
    );
    var startHour = 9.0;
    var endHour = 15.0;
    if (prefill?.startsAtUtc != null && prefill?.endsAtUtc != null) {
      final istStart = toIstWallClock(prefill!.startsAtUtc!);
      final istEnd = toIstWallClock(prefill.endsAtUtc!);
      date = DateTime.utc(istStart.year, istStart.month, istStart.day);
      startHour = (istStart.hour + istStart.minute / 60.0).clamp(8.0, 19.0);
      endHour = (istEnd.hour + istEnd.minute / 60.0).clamp(startHour + 1.0, 20.0);
    }

    final initialAttendees = (prefill?.attendees ??
            (summary.capacity >= 100 ? 100 : summary.capacity))
        .clamp(1, summary.capacity);

    return BookingDraft(
      venueId: summary.id,
      venueSlug: summary.slug,
      venueName: summary.name,
      campusLocation: summary.campusLocation,
      venueCapacity: summary.capacity,
      bookingMode: summary.bookingMode,
      hourlyRatePaise: summary.hourlyRatePaise,
      halfDayRatePaise: summary.halfDayRatePaise,
      fullDayRatePaise: summary.fullDayRatePaise,
      cleaningFeePaise: detail.cleaningFeePaise,
      weekendSurchargePercent: detail.weekendSurchargePercent,
      needsPrincipalAlways: detail.needsPrincipalAlways,
      selectedDateIso: _dateIso(date),
      startHour: startHour,
      endHour: endHour,
      layout: prefill?.layout ?? SeatingLayout.theatre,
      addonQuantities: Map<String, int>.from(prefill?.addonQuantities ?? const {}),
      eventType: prefill?.eventType ?? BookingEventKind.conference,
      attendees: initialAttendees,
      billingName: user?.organisationName ?? user?.name ?? '',
      billingGstin: user?.gstin ?? '',
      billingStateCode:
          user?.billingStateCode ?? IndianBillingState.instituteStateCode,
    );
  }

  factory BookingDraft.fromJson(Map<String, dynamic> json) {
    final rawAddons = (json['addon_quantities'] as Map?) ?? const {};
    final addonMap = <String, int>{};
    for (final e in rawAddons.entries) {
      final qty = (e.value as num?)?.toInt() ?? 0;
      if (qty > 0) addonMap[e.key.toString()] = qty;
    }

    final rawDocs = (json['documents'] as List?) ?? const [];
    final docs = rawDocs
        .whereType<Map<dynamic, dynamic>>()
        .map(
          (m) => DraftDocumentItem.fromJson(
            m.map((k, v) => MapEntry(k.toString(), v)),
          ),
        )
        .toList();

    return BookingDraft(
      venueId: (json['venue_id'] ?? '').toString(),
      venueSlug: (json['venue_slug'] ?? '').toString(),
      venueName: (json['venue_name'] ?? '').toString(),
      campusLocation: (json['campus_location'] ?? '').toString(),
      venueCapacity: (json['venue_capacity'] as num?)?.toInt() ?? 100,
      bookingMode: BookingMode.fromWire(
        (json['booking_mode'] as String?) ?? 'request',
      ),
      hourlyRatePaise: (json['hourly_rate_paise'] as num?)?.toInt() ?? 0,
      halfDayRatePaise: (json['half_day_rate_paise'] as num?)?.toInt() ?? 0,
      fullDayRatePaise: (json['full_day_rate_paise'] as num?)?.toInt() ?? 0,
      cleaningFeePaise: (json['cleaning_fee_paise'] as num?)?.toInt() ?? 0,
      weekendSurchargePercent:
          (json['weekend_surcharge_percent'] as num?)?.toInt() ?? 0,
      needsPrincipalAlways: (json['needs_principal_always'] as bool?) ?? false,
      operatingStartHour:
          (json['operating_start_hour'] as num?)?.toDouble() ?? 8.0,
      operatingEndHour: (json['operating_end_hour'] as num?)?.toDouble() ?? 20.0,
      slotMode: BookingSlotMode.fromWire(json['slot_mode'] as String?),
      selectedDateIso: (json['selected_date_iso'] as String?) ?? '2026-02-14',
      rangeEndDateIso: json['range_end_date_iso'] as String?,
      startHour: (json['start_hour'] as num?)?.toDouble() ?? 9.0,
      endHour: (json['end_hour'] as num?)?.toDouble() ?? 15.0,
      holdId: json['hold_id'] as String?,
      holdExpiresAtIso: json['hold_expires_at_iso'] as String?,
      layout: SeatingLayout.fromWire(json['layout'] as String?),
      addonQuantities: addonMap,
      eventName: (json['event_name'] as String?) ?? '',
      eventType: BookingEventKind.fromWire(json['event_type'] as String?),
      attendees: (json['attendees'] as num?)?.toInt() ?? 50,
      purpose: (json['purpose'] as String?) ?? '',
      organiserNotes: (json['organiser_notes'] as String?) ?? '',
      documents: docs,
      billingName: (json['billing_name'] as String?) ?? '',
      billingGstin: (json['billing_gstin'] as String?) ?? '',
      billingStateCode: (json['billing_state_code'] as String?) ??
          IndianBillingState.instituteStateCode,
      acceptedTerms: (json['accepted_terms'] as bool?) ?? false,
      acceptedCancellationPolicy:
          (json['accepted_cancellation_policy'] as bool?) ?? false,
      selectedMeetingSlotId: json['selected_meeting_slot_id'] as String?,
      selectedMeetingSlotLabel: json['selected_meeting_slot_label'] as String?,
      meetingLink: json['meeting_link'] as String?,
      callbackRequested: (json['callback_requested'] as bool?) ?? false,
      currentStep: (json['current_step'] as num?)?.toInt() ?? 0,
      editingBookingId: json['editing_booking_id'] as String?,
      expectedVersion: (json['expected_version'] as num?)?.toInt(),
      idempotencyKey: json['idempotency_key'] as String?,
    );
  }

  final String venueId;
  final String venueSlug;
  final String venueName;
  final String campusLocation;
  final int venueCapacity;
  final BookingMode bookingMode;
  final int hourlyRatePaise;
  final int halfDayRatePaise;
  final int fullDayRatePaise;
  final int cleaningFeePaise;
  final int weekendSurchargePercent;
  final bool needsPrincipalAlways;
  final double operatingStartHour;
  final double operatingEndHour;

  final BookingSlotMode slotMode;
  final String selectedDateIso;
  final String? rangeEndDateIso;
  final double startHour;
  final double endHour;
  final String? holdId;
  final String? holdExpiresAtIso;

  final SeatingLayout layout;
  final Map<String, int> addonQuantities;

  final String eventName;
  final BookingEventKind eventType;
  final int attendees;
  final String purpose;
  final String organiserNotes;
  final List<DraftDocumentItem> documents;

  final String billingName;
  final String billingGstin;
  final String billingStateCode;
  final bool acceptedTerms;
  final bool acceptedCancellationPolicy;

  final String? selectedMeetingSlotId;
  final String? selectedMeetingSlotLabel;
  final String? meetingLink;
  final bool callbackRequested;

  final int currentStep;
  final String? editingBookingId;
  final int? expectedVersion;
  final String? idempotencyKey;

  bool get isInstantBooking => bookingMode == BookingMode.instant;
  bool get isEditingExisting => editingBookingId != null;
  bool get isIntraState =>
      billingStateCode == IndianBillingState.instituteStateCode;

  DateTime get selectedDateLocal => _parseIsoDate(selectedDateIso);
  DateTime get rangeEndDateLocal =>
      rangeEndDateIso != null ? _parseIsoDate(rangeEndDateIso!) : selectedDateLocal;

  DateTime? get holdExpiresAtUtc =>
      holdExpiresAtIso == null ? null : DateTime.tryParse(holdExpiresAtIso!)?.toUtc();

  DateTime get startsAtUtc {
    final d = selectedDateLocal;
    if (slotMode == BookingSlotMode.daily) {
      final startMins = (operatingStartHour * 60).round();
      final istStart = DateTime.utc(d.year, d.month, d.day, startMins ~/ 60, startMins % 60);
      return istStart.subtract(istUtcOffset);
    }
    final startMins = (startHour * 60).round();
    final istStart = DateTime.utc(d.year, d.month, d.day, startMins ~/ 60, startMins % 60);
    return istStart.subtract(istUtcOffset);
  }

  DateTime get endsAtUtc {
    final endD = slotMode == BookingSlotMode.daily
        ? (rangeEndDateLocal.isBefore(selectedDateLocal)
            ? selectedDateLocal
            : rangeEndDateLocal)
        : selectedDateLocal;
    final effectiveHour =
        slotMode == BookingSlotMode.daily ? operatingEndHour : endHour;
    final endMins = (effectiveHour * 60).round();
    final istEnd = DateTime.utc(endD.year, endD.month, endD.day, endMins ~/ 60, endMins % 60);
    return istEnd.subtract(istUtcOffset);
  }

  int get selectedDaysCount {
    if (slotMode == BookingSlotMode.hourly) return 1;
    final diff = rangeEndDateLocal.difference(selectedDateLocal).inDays;
    return diff < 0 ? 1 : diff + 1;
  }

  Duration get selectedDuration => endsAtUtc.difference(startsAtUtc);

  bool get isSlotValid => endsAtUtc.isAfter(startsAtUtc);

  int get effectiveLayoutCapacity => layout.effectiveCapacity(venueCapacity);

  bool get exceedsVenueCapacity => attendees > venueCapacity;
  bool get exceedsLayoutCapacity => attendees > effectiveLayoutCapacity;

  bool get isDetailsValid {
    if (eventName.trim().length < 3) return false;
    if (purpose.trim().length < 10) return false;
    if (attendees < 1 || exceedsVenueCapacity) return false;
    if (billingName.trim().length < 2) return false;
    if (Validators.gstin(billingGstin) != null) return false;
    if (!acceptedTerms || !acceptedCancellationPolicy) return false;
    return true;
  }

  BookingDraft copyWith({
    BookingSlotMode? slotMode,
    String? selectedDateIso,
    String? rangeEndDateIso,
    bool clearRangeEnd = false,
    double? startHour,
    double? endHour,
    String? holdId,
    String? holdExpiresAtIso,
    bool clearHold = false,
    SeatingLayout? layout,
    Map<String, int>? addonQuantities,
    String? eventName,
    BookingEventKind? eventType,
    int? attendees,
    String? purpose,
    String? organiserNotes,
    List<DraftDocumentItem>? documents,
    String? billingName,
    String? billingGstin,
    String? billingStateCode,
    bool? acceptedTerms,
    bool? acceptedCancellationPolicy,
    String? selectedMeetingSlotId,
    String? selectedMeetingSlotLabel,
    String? meetingLink,
    bool? callbackRequested,
    int? currentStep,
    String? editingBookingId,
    int? expectedVersion,
    String? idempotencyKey,
    bool clearIdempotencyKey = false,
  }) {
    return BookingDraft(
      venueId: venueId,
      venueSlug: venueSlug,
      venueName: venueName,
      campusLocation: campusLocation,
      venueCapacity: venueCapacity,
      bookingMode: bookingMode,
      hourlyRatePaise: hourlyRatePaise,
      halfDayRatePaise: halfDayRatePaise,
      fullDayRatePaise: fullDayRatePaise,
      cleaningFeePaise: cleaningFeePaise,
      weekendSurchargePercent: weekendSurchargePercent,
      needsPrincipalAlways: needsPrincipalAlways,
      operatingStartHour: operatingStartHour,
      operatingEndHour: operatingEndHour,
      slotMode: slotMode ?? this.slotMode,
      selectedDateIso: selectedDateIso ?? this.selectedDateIso,
      rangeEndDateIso:
          clearRangeEnd ? null : (rangeEndDateIso ?? this.rangeEndDateIso),
      startHour: startHour ?? this.startHour,
      endHour: endHour ?? this.endHour,
      holdId: clearHold ? null : (holdId ?? this.holdId),
      holdExpiresAtIso:
          clearHold ? null : (holdExpiresAtIso ?? this.holdExpiresAtIso),
      layout: layout ?? this.layout,
      addonQuantities: addonQuantities ?? this.addonQuantities,
      eventName: eventName ?? this.eventName,
      eventType: eventType ?? this.eventType,
      attendees: attendees ?? this.attendees,
      purpose: purpose ?? this.purpose,
      organiserNotes: organiserNotes ?? this.organiserNotes,
      documents: documents ?? this.documents,
      billingName: billingName ?? this.billingName,
      billingGstin: billingGstin ?? this.billingGstin,
      billingStateCode: billingStateCode ?? this.billingStateCode,
      acceptedTerms: acceptedTerms ?? this.acceptedTerms,
      acceptedCancellationPolicy:
          acceptedCancellationPolicy ?? this.acceptedCancellationPolicy,
      selectedMeetingSlotId:
          selectedMeetingSlotId ?? this.selectedMeetingSlotId,
      selectedMeetingSlotLabel:
          selectedMeetingSlotLabel ?? this.selectedMeetingSlotLabel,
      meetingLink: meetingLink ?? this.meetingLink,
      callbackRequested: callbackRequested ?? this.callbackRequested,
      currentStep: currentStep ?? this.currentStep,
      editingBookingId: editingBookingId ?? this.editingBookingId,
      expectedVersion: expectedVersion ?? this.expectedVersion,
      idempotencyKey:
          clearIdempotencyKey ? null : (idempotencyKey ?? this.idempotencyKey),
    );
  }

  Map<String, dynamic> toJson() => {
        'venue_id': venueId,
        'venue_slug': venueSlug,
        'venue_name': venueName,
        'campus_location': campusLocation,
        'venue_capacity': venueCapacity,
        'booking_mode': bookingMode.wireValue,
        'hourly_rate_paise': hourlyRatePaise,
        'half_day_rate_paise': halfDayRatePaise,
        'full_day_rate_paise': fullDayRatePaise,
        'cleaning_fee_paise': cleaningFeePaise,
        'weekend_surcharge_percent': weekendSurchargePercent,
        'needs_principal_always': needsPrincipalAlways,
        'operating_start_hour': operatingStartHour,
        'operating_end_hour': operatingEndHour,
        'slot_mode': slotMode.wireValue,
        'selected_date_iso': selectedDateIso,
        'range_end_date_iso': rangeEndDateIso,
        'start_hour': startHour,
        'end_hour': endHour,
        'hold_id': holdId,
        'hold_expires_at_iso': holdExpiresAtIso,
        'layout': layout.wireValue,
        'addon_quantities': addonQuantities,
        'event_name': eventName,
        'event_type': eventType.wireValue,
        'attendees': attendees,
        'purpose': purpose,
        'organiser_notes': organiserNotes,
        'documents': documents.map((d) => d.toJson()).toList(),
        'billing_name': billingName,
        'billing_gstin': billingGstin,
        'billing_state_code': billingStateCode,
        'accepted_terms': acceptedTerms,
        'accepted_cancellation_policy': acceptedCancellationPolicy,
        'selected_meeting_slot_id': selectedMeetingSlotId,
        'selected_meeting_slot_label': selectedMeetingSlotLabel,
        'meeting_link': meetingLink,
        'callback_requested': callbackRequested,
        'current_step': currentStep,
        'editing_booking_id': editingBookingId,
        'expected_version': expectedVersion,
        'idempotency_key': idempotencyKey,
      };

  String encode() => jsonEncode(toJson());

  static BookingDraft? tryDecode(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final draft = BookingDraft.fromJson(decoded);
        return draft.venueId.isEmpty ? null : draft;
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  static String formatIsoDate(DateTime date) => _dateIso(date);

  static String _dateIso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static DateTime _parseIsoDate(String iso) {
    final parts = iso.split('-');
    if (parts.length != 3) {
      final now = toIstWallClock(DateTime.now()).add(const Duration(days: 2));
      return DateTime.utc(now.year, now.month, now.day);
    }
    final y = int.tryParse(parts[0]) ?? 2026;
    final m = int.tryParse(parts[1]) ?? 2;
    final d = int.tryParse(parts[2]) ?? 14;
    return DateTime.utc(y, m, d);
  }
}

/// Formats an existing [PriceQuoteDto] into [PriceLineItemData] rows with intra/inter-state GST split.
List<PriceLineItemData> buildPriceBreakdownLines(
  PriceQuoteDto quote, {
  required bool isIntraState,
}) {
  final items = <PriceLineItemData>[];
  for (final line in quote.lines) {
    if (line.key == 'gst') {
      if (quote.gstPaise <= 0) continue;
      if (isIntraState) {
        final cgst = quote.gstPaise ~/ 2;
        final sgst = quote.gstPaise - cgst;
        items
          ..add(
            PriceLineItemData(
              label: 'CGST (9%)',
              subtitle: 'Intra-state tax (Karnataka)',
              amountPaise: cgst,
            ),
          )
          ..add(
            PriceLineItemData(
              label: 'SGST (9%)',
              subtitle: 'Intra-state tax (Karnataka)',
              amountPaise: sgst,
            ),
          );
      } else {
        items.add(
          PriceLineItemData(
            label: 'IGST (18%)',
            subtitle: 'Inter-state supply tax',
            amountPaise: quote.gstPaise,
          ),
        );
      }
      continue;
    }
    items.add(
      PriceLineItemData(
        label: line.label,
        subtitle: line.subtitle,
        amountPaise: line.amountPaise,
      ),
    );
  }
  if (!quote.lines.any((l) => l.key == 'gst') && quote.gstPaise > 0) {
    if (isIntraState) {
      final cgst = quote.gstPaise ~/ 2;
      final sgst = quote.gstPaise - cgst;
      items
        ..add(PriceLineItemData(label: 'CGST (9%)', amountPaise: cgst))
        ..add(PriceLineItemData(label: 'SGST (9%)', amountPaise: sgst));
    } else {
      items.add(
        PriceLineItemData(label: 'IGST (18%)', amountPaise: quote.gstPaise),
      );
    }
  }
  return items;
}
