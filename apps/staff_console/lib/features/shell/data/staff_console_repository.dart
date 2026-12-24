import 'dart:async';

import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/features/shell/data/http_staff_console_repository.dart';
import 'package:staff_console/features/shell/domain/staff_console_models.dart';

abstract interface class StaffConsoleRepository {
  Stream<StaffRealtimeEvent> get realtimeEvents;

  void dispose();

  Future<Result<List<VenueSummaryDto>, AppFailure>> listStaffVenues({
    required StaffMeDto? staffMe,
  });

  Future<Result<AdminVenueRecordDto, AppFailure>> createVenue(
    AdminVenueCreateDto request,
  );

  Future<Result<StaffDashboardRichData, AppFailure>> getDashboard({
    required StaffMeDto? staffMe,
    bool refresh = false,
  });

  Future<Result<List<StaffConsoleBooking>, AppFailure>> listBookings({
    required StaffMeDto? staffMe,
    QueueFilterState filters = const QueueFilterState(),
  });

  Future<Result<StaffConsoleBooking, AppFailure>> getBookingDetail(
    String bookingId, {
    required StaffMeDto? staffMe,
  });

  Future<Result<StaffConsoleBooking, AppFailure>> openForReview({
    required String bookingId,
    required int expectedVersion,
    required StaffMeDto? staffMe,
  });

  Future<Result<DecisionOutcome, AppFailure>> decideBooking({
    required String bookingId,
    required ApprovalDecision decision,
    required int expectedVersion,
    required StaffMeDto? staffMe,
    int? paymentDeadlineHours,
    String? note,
    List<String> conditions = const <String>[],
    String? reason,
  });

  Future<Result<StaffConsoleBooking, AppFailure>> undoDecision({
    required String bookingId,
    required String undoToken,
    required StaffMeDto? staffMe,
  });

  Future<Result<BulkDecisionOutcome, AppFailure>> bulkDecide({
    required List<String> bookingIds,
    required ApprovalDecision decision,
    required StaffMeDto? staffMe,
    String? reason,
  });

  Future<Result<StaffTimelineEntry, AppFailure>> addNote({
    required String bookingId,
    required String note,
    required StaffMeDto? staffMe,
  });

  Future<Result<StaffTimelineEntry, AppFailure>> logCall({
    required String bookingId,
    required String outcome,
    required StaffMeDto? staffMe,
    String? notes,
    int? durationMinutes,
    String? contactPhone,
  });

  Future<Result<StaffConsoleBooking, AppFailure>> overrideBooking({
    required String bookingId,
    required String action,
    required String reason,
    required StaffMeDto? staffMe,
  });

  Future<Result<List<SavedQueueView>, AppFailure>> listSavedViews();

  Future<Result<SavedQueueView, AppFailure>> saveQueueView({
    required String name,
    required QueueFilterState filters,
    String? existingId,
    bool isPinned = false,
  });

  Future<Result<void, AppFailure>> deleteSavedView(String viewId);

  Future<Result<List<StaffCalendarEvent>, AppFailure>> getCalendarEvents({
    required DateTime fromUtc,
    required DateTime toUtc,
    required StaffMeDto? staffMe,
    List<String>? venueIds,
  });

  Future<Result<List<CalendarConflictInfo>, AppFailure>> previewConflicts({
    required String venueId,
    required DateTime startsAtUtc,
    required DateTime endsAtUtc,
    int recurringWeeks = 1,
  });

  Future<Result<List<StaffCalendarEvent>, AppFailure>> createBlocks({
    required String venueId,
    required DateTime startsAtUtc,
    required DateTime endsAtUtc,
    required BlockReason reason,
    required String title,
    required StaffMeDto? staffMe,
    String? notes,
    int recurringWeeks = 1,
    bool allowConflicts = false,
  });

  Future<Result<StaffCalendarEvent, AppFailure>> createInternalBooking({
    required String venueId,
    required DateTime startsAtUtc,
    required DateTime endsAtUtc,
    required String title,
    required int attendees,
    required StaffMeDto? staffMe,
    String? notes,
  });

  Future<Result<void, AppFailure>> deleteBlock({
    required String blockId,
    required StaffMeDto? staffMe,
  });

  Future<Result<PriorityReservationOutcome, AppFailure>>
      createPriorityReservation({
    required String venueId,
    required DateTime startsAtUtc,
    required DateTime endsAtUtc,
    required String title,
    required StaffMeDto? staffMe,
    String? notes,
  });

  Future<Result<void, AppFailure>> undoPriorityReservation({
    required String blockId,
    required String undoToken,
    required StaffMeDto? staffMe,
  });

  Future<Result<PassVerificationOutcome, AppFailure>> verifyPass(
    String token, {
    required StaffMeDto? staffMe,
  });

  Future<Result<List<StaffNotificationItem>, AppFailure>> listNotifications();
  Future<Result<void, AppFailure>> markNotificationRead(String id);
  Future<Result<void, AppFailure>> markAllNotificationsRead();
  Future<Result<void, AppFailure>> registerPushDevice(String token);

  Future<Result<List<StaffPaymentRecord>, AppFailure>> listPayments({
    required StaffMeDto? staffMe,
  });

  Future<Result<List<StaffDepositRecord>, AppFailure>> listDeposits({
    required StaffMeDto? staffMe,
  });

  Future<Result<List<StaffInvoiceRecord>, AppFailure>> listInvoices({
    required StaffMeDto? staffMe,
  });

  Future<Result<StaffReconciliationSummary, AppFailure>> getReconciliation(
    DateTime dateIst, {
    required StaffMeDto? staffMe,
  });

  Future<Result<StaffBookingDocument, AppFailure>> verifyDocument({
    required String bookingId,
    required String documentId,
    required bool verified,
    required StaffMeDto? staffMe,
    String? note,
  });

  Future<Result<Uint8List, AppFailure>> downloadDocumentBytes({
    required String documentId,
    required StaffMeDto? staffMe,
    String? fallbackUrl,
  });

  Future<Result<void, AppFailure>> refundPayment({
    required String paymentId,
    required int amountPaise,
    required String reason,
    required StaffMeDto? staffMe,
  });

  Future<Result<void, AppFailure>> releaseDeposit({
    required String depositId,
    required int deductionPaise,
    required StaffMeDto? staffMe,
    String? notes,
  });

  Future<Result<void, AppFailure>> reissueInvoice({
    required String invoiceId,
    required String reason,
    required StaffMeDto? staffMe,
  });

  Future<Result<Uint8List, AppFailure>> downloadInvoicePdfBytes({
    required String invoiceId,
    required StaffMeDto? staffMe,
  });

  Future<Result<void, AppFailure>> requestEmailTwoFactorCode(String tempToken);
  Future<Result<void, AppFailure>> requestPasswordReset(String email);
  Future<Result<void, AppFailure>> confirmPasswordReset({
    required String email,
    required String code,
    required String newPassword,
  });
  Future<Result<String, AppFailure>> enrollTotp();
  Future<Result<void, AppFailure>> confirmTotp(String code);
}

final staffConsoleRepositoryProvider = Provider<StaffConsoleRepository>((ref) {
  final config = ref.watch(apiConfigProvider);
  if (config.useFakeApi) {
    final repo = FakeStaffConsoleRepository(
      staffRepo: ref.watch(staffRepositoryProvider),
      venuesRepo: ref.watch(venuesRepositoryProvider),
      bookingsRepo: ref.watch(bookingsRepositoryProvider),
      adminApi: ref.watch(adminApiProvider),
    );
    ref.onDispose(repo.dispose);
    return repo;
  }
  final repo = HttpStaffConsoleRepository(ref);
  ref.onDispose(repo.dispose);
  return repo;
});

class _UndoSnapshot {
  const _UndoSnapshot({
    required this.bookingId,
    required this.previousBooking,
    required this.expiresAtUtc,
  });

  final String bookingId;
  final StaffConsoleBooking previousBooking;
  final DateTime expiresAtUtc;
}

class FakeStaffConsoleRepository implements StaffConsoleRepository {
  FakeStaffConsoleRepository({
    required StaffRepository staffRepo,
    required VenuesRepository venuesRepo,
    required BookingsRepository bookingsRepo,
    AdminApi? adminApi,
    AppClock clock = const SystemAppClock(),
  })  : _staffRepo = staffRepo,
        _venuesRepo = venuesRepo,
        _bookingsRepo = bookingsRepo,
        _adminApi = adminApi,
        _clock = clock;

  final StaffRepository _staffRepo;
  final VenuesRepository _venuesRepo;
  final BookingsRepository _bookingsRepo;
  final AdminApi? _adminApi;
  final AppClock _clock;

  final StreamController<StaffRealtimeEvent> _realtimeController =
      StreamController<StaffRealtimeEvent>.broadcast();

  bool _seeded = false;
  bool simulatedOffline = false;

  final List<VenueSummaryDto> _venues = [];
  final Map<String, StaffConsoleBooking> _bookings = {};
  final Map<String, _UndoSnapshot> _undoSnapshots = {};
  final Map<String, StaffCalendarEvent> _blocks = {};
  final Map<String, List<StaffCalendarEvent>> _priorityUndoSnapshots = {};
  final List<SavedQueueView> _savedViews = [];
  final List<StaffNotificationItem> _notifications = [];
  final List<StaffPaymentRecord> _payments = [];
  final List<StaffDepositRecord> _deposits = [];
  final List<StaffInvoiceRecord> _invoices = [];
  int _seq = 100;

  @override
  Stream<StaffRealtimeEvent> get realtimeEvents => _realtimeController.stream;

  @override
  void dispose() {
    _realtimeController.close();
  }

  /// Allows tests and dev tools to simulate an incoming request over SSE.
  Future<void> simulateIncomingRequest({
    String eventName = 'Kengeri Alumni Annual Meet',
    String organisationName = 'SJBIT Alumni Association',
    int attendees = 240,
  }) async {
    await _ensureSeeded();
    final now = _clock.nowUtc();
    final venue = _venues.length > 2 ? _venues[2] : _venues.first;
    final id = 'bk-rt-${_seq++}';
    final ref = 'VH-2026-0${450 + _seq}';
    final booking = _buildRichBooking(
      id: id,
      referenceCode: ref,
      venue: venue,
      eventName: eventName,
      eventType: 'Conference',
      purpose:
          'Annual alumni keynote, placement mentorship panels, and networking lunch.',
      layoutLabel: 'Theatre seating',
      renterId: 'usr-renter-alumni',
      renterName: 'Siddharth Kulkarni',
      organisationName: organisationName,
      renterEmail: 'convenor@sjbitalumni.org',
      renterPhone: '+91 98451 22334',
      renterCategory: RenterCategory.externalOrganisation,
      renterVerified: true,
      startsAtUtc: DateTime.utc(now.year, now.month, now.day, 4)
          .add(const Duration(days: 6)),
      endsAtUtc: DateTime.utc(now.year, now.month, now.day, 9)
          .add(const Duration(days: 6)),
      attendees: attendees,
      totalPayablePaise: 1490000,
      status: BookingStatus.requested,
      needsPrincipal: attendees > 500 || venue.id == 'ven-main-auditorium',
      escalationReasons: attendees > 500
          ? const ['Needs Principal because: Attendance above 500.']
          : const [],
      createdAtUtc: now,
      isNewRealtime: true,
    );
    _bookings[id] = booking;
    _notifications.insert(
      0,
      StaffNotificationItem(
        id: 'notif-$id',
        event: NotificationEvent.requestReceivedStaff,
        title: 'New request: $ref',
        body: booking.plainEnglishSummary,
        isRead: false,
        createdAtUtc: now,
        bookingId: id,
        bookingReference: ref,
      ),
    );
    _realtimeController.add(
      StaffRealtimeEvent(
        id: 'evt-${_seq++}',
        type: StaffRealtimeEventType.requestCreated,
        summary: 'New request $ref from $organisationName',
        occurredAtUtc: now,
        bookingId: id,
      ),
    );
  }

  /// Simulates another staff member deciding a request concurrently (for `ALREADY_DECIDED` tests).
  Future<void> simulateExternalDecision({
    required String bookingId,
    required String actorName,
    required String actorRole,
    ApprovalDecision decision = ApprovalDecision.approve,
  }) async {
    await _ensureSeeded();
    final current = _bookings[bookingId];
    if (current == null) return;
    final now = _clock.nowUtc();
    final nextStatus = switch (decision) {
      ApprovalDecision.approve ||
      ApprovalDecision.approveWithConditions =>
        BookingStatus.approved,
      ApprovalDecision.requestChanges => BookingStatus.needsChanges,
      ApprovalDecision.reject => BookingStatus.rejected,
      ApprovalDecision.forward => BookingStatus.underReview,
    };
    _bookings[bookingId] = current.copyWith(
      status: nextStatus,
      version: current.version + 1,
      decidedByName: actorName,
      decidedByRole: actorRole,
      decidedAtUtc: now,
      approvalProgress: StaffApprovalProgress(
        policyName: current.approvalProgress.policyName,
        mode: current.approvalProgress.mode,
        steps: [
          for (final step in current.approvalProgress.steps)
            step.copyWith(
              state: ApprovalStepState.approved,
              decidedByName: actorName,
              decidedAtUtc: now,
            ),
        ],
        allowedRolesNow: const [],
        blockAdminOnly: current.approvalProgress.blockAdminOnly,
        isSatisfied: nextStatus == BookingStatus.approved,
        isRejected: nextStatus == BookingStatus.rejected,
        summaryText: 'Decided by $actorName ($actorRole).',
      ),
      timeline: [
        ...current.timeline,
        StaffTimelineEntry(
          id: 'ev-ext-${_seq++}',
          type: BookingEventType.approved,
          title: 'Approved by $actorName',
          actorName: actorName,
          occurredAtUtc: now,
        ),
      ],
    );
    _realtimeController.add(
      StaffRealtimeEvent(
        id: 'evt-${_seq++}',
        type: StaffRealtimeEventType.requestDecided,
        summary: '${current.referenceCode} decided by $actorName',
        occurredAtUtc: now,
        bookingId: bookingId,
      ),
    );
  }

  Future<void> _ensureSeeded() async {
    if (_seeded) return;
    final venuesRes = await _venuesRepo.listVenues();
    final venueItems = venuesRes.getOrNull?.items ?? const <VenueSummaryDto>[];
    _venues
      ..clear()
      ..addAll(venueItems);

    final queueRes = await _staffRepo.listStaffQueue();
    final baseSummaries =
        queueRes.getOrNull?.items ?? const <BookingSummaryDto>[];
    final now = _clock.nowUtc();

    for (final s in baseSummaries) {
      final detailRes = await _bookingsRepo.getBookingDetail(s.id);
      final detail = detailRes.getOrNull;
      final venue = _venues.firstWhere(
        (v) => v.id == s.venueId,
        orElse: () => _venues.first,
      );
      _bookings[s.id] = _enrichFromFakeApi(s, detail, venue, now);
    }

    // Add extra pending items so queue, bulk selection, and triage tabs feel realistic
    if (_venues.length >= 4) {
      final extra1 = _buildRichBooking(
        id: 'bk-012',
        referenceCode: 'VH-2026-0416',
        venue: _venues[2],
        eventName: 'Bengaluru Rust & Systems Workshop',
        eventType: 'Technical Workshop',
        purpose: 'Hands-on compiler and embedded systems workshop for 95 engineers.',
        aiSummary:
            'SJBIT IEEE Student Branch hands-on Rust & systems workshop for 95 engineers.',
        aiKeyword: 'Systems Workshop',
        layoutLabel: 'Classroom',
        renterId: 'usr-renter-002',
        renterName: 'Ananya Deshmukh',
        organisationName: 'SJBIT IEEE Student Branch',
        renterEmail: 'ananya.d@ieee-blr.org',
        renterPhone: '+91 99001 44556',
        renterCategory: RenterCategory.externalOrganisation,
        renterVerified: true,
        renterGstin: '29AAACI1234F1Z2',
        startsAtUtc: DateTime.utc(now.year, now.month, now.day, 4)
            .add(const Duration(days: 5)),
        endsAtUtc: DateTime.utc(now.year, now.month, now.day, 10)
            .add(const Duration(days: 5)),
        attendees: 95,
        totalPayablePaise: 1580000,
        status: BookingStatus.requested,
        needsPrincipal: false,
        escalationReasons: const [],
        createdAtUtc: now.subtract(const Duration(hours: 14)),
      );

      final extra2 = _buildRichBooking(
        id: 'bk-013',
        referenceCode: 'VH-2026-0417',
        venue: _venues[1],
        eventName: 'Karnataka Architects Guild Exhibition',
        eventType: 'Exhibition',
        purpose: 'Two-day sustainable campus architecture and timber craft showcase.',
        aiSummary:
            'Karnataka Architects Guild sustainable timber & campus showcase for 140 guests.',
        aiKeyword: 'Guild Exhibition',
        layoutLabel: 'Gallery exhibition',
        renterId: 'usr-renter-003',
        renterName: 'Vikramaditya Joshi',
        organisationName: 'Karnataka Architects Guild',
        renterEmail: 'guild@ka-architects.in',
        renterPhone: '+91 98802 77889',
        renterCategory: RenterCategory.externalOrganisation,
        renterVerified: true,
        startsAtUtc: DateTime.utc(now.year, now.month, now.day, 4, 30)
            .add(const Duration(days: 8)),
        endsAtUtc: DateTime.utc(now.year, now.month, now.day, 11, 30)
            .add(const Duration(days: 8)),
        attendees: 140,
        totalPayablePaise: 2450000,
        status: BookingStatus.requested,
        needsPrincipal: true,
        escalationReasons: const [
          'Needs Principal because: Sequential approval flow (Administration then Principal).',
        ],
        policyMode: ApprovalPolicyMode.sequential,
        policyName: 'Administration then Principal',
        blockAdminOnly: true,
        createdAtUtc: now.subtract(const Duration(days: 3)),
      );

      final extra3 = _buildRichBooking(
        id: 'bk-014',
        referenceCode: 'VH-2026-0418',
        venue: _venues[5],
        eventName: 'Kengeri Startup Founders Forum',
        eventType: 'Conference',
        purpose: 'Afternoon executive roundtable with angel investors.',
        aiSummary:
            'Mysore Road Founders executive roundtable for 22 angel-investor attendees.',
        aiKeyword: 'Founders Forum',
        layoutLabel: 'Boardroom',
        renterId: 'usr-renter-004',
        renterName: 'Deepak Menon',
        organisationName: 'Mysore Road Founders',
        renterEmail: 'deepak@mrfounders.in',
        renterPhone: '+91 97410 33221',
        renterCategory: RenterCategory.externalIndividual,
        renterVerified: false,
        startsAtUtc: DateTime.utc(now.year, now.month, now.day, 8, 30)
            .add(const Duration(days: 9)),
        endsAtUtc: DateTime.utc(now.year, now.month, now.day, 11, 30)
            .add(const Duration(days: 9)),
        attendees: 22,
        totalPayablePaise: 866000,
        status: BookingStatus.requested,
        needsPrincipal: false,
        escalationReasons: const [],
        renterDocPending: true,
        createdAtUtc: now.subtract(const Duration(hours: 6)),
      );

      final extra4 = _buildRichBooking(
        id: 'bk-015',
        referenceCode: 'VH-2026-0420',
        venue: _venues[2],
        eventName: 'Autonomous Drone & Edge AI Colloquium',
        eventType: 'Technical Seminar',
        purpose:
            'Departmental research colloquium on autonomous UAV perception and edge inference.',
        aiSummary:
            'CSE Research & Dev Forum UAV and edge AI colloquium for 105 attendees.',
        aiKeyword: 'Edge AI Colloquium',
        layoutLabel: 'Seminar hall',
        renterId: 'usr-renter-003',
        renterName: 'Dr. Kavitha Shetty',
        organisationName: 'CSE Research & Dev Forum',
        renterEmail: 'kavitha@csedev.sjbit.edu.in',
        renterPhone: '+91 98450 22310',
        renterCategory: RenterCategory.internal,
        renterVerified: true,
        startsAtUtc: DateTime.utc(now.year, now.month, now.day, 4, 30)
            .add(const Duration(days: 6)),
        endsAtUtc: DateTime.utc(now.year, now.month, now.day, 9)
            .add(const Duration(days: 6)),
        attendees: 105,
        totalPayablePaise: 980000,
        status: BookingStatus.requested,
        needsPrincipal: false,
        escalationReasons: const [],
        createdAtUtc: now.subtract(const Duration(hours: 4)),
      );

      final extra5 = _buildRichBooking(
        id: 'bk-016',
        referenceCode: 'VH-2026-0421',
        venue: _venues[4],
        eventName: 'South Zone Inter-Collegiate Volleyball Trials',
        eventType: 'Sports Trials',
        purpose:
            'Regional university selection trials and physiotherapy station setup.',
        aiSummary:
            'Bengaluru District Sports Academy south zone trials for 220 athletes.',
        aiKeyword: 'Volleyball Trials',
        layoutLabel: 'Court & gallery',
        renterId: 'usr-renter-004',
        renterName: 'Vikram Hegde',
        organisationName: 'Bengaluru District Sports Academy',
        renterEmail: 'vikram@blrsports.org',
        renterPhone: '+91 99002 55110',
        renterCategory: RenterCategory.externalOrganisation,
        renterVerified: true,
        startsAtUtc: DateTime.utc(now.year, now.month, now.day, 3, 30)
            .add(const Duration(days: 11)),
        endsAtUtc: DateTime.utc(now.year, now.month, now.day, 11)
            .add(const Duration(days: 11)),
        attendees: 220,
        totalPayablePaise: 1940000,
        status: BookingStatus.approved,
        needsPrincipal: false,
        escalationReasons: const [],
        createdAtUtc: now.subtract(const Duration(days: 2)),
      );

      _bookings[extra1.id] = extra1;
      _bookings[extra2.id] = extra2;
      _bookings[extra3.id] = extra3;
      _bookings[extra4.id] = extra4;
      _bookings[extra5.id] = extra5;
    }

    // Seed blocks for calendar
    if (_venues.isNotEmpty) {
      final todayStart = DateTime.utc(now.year, now.month, now.day, 3, 30);
      _blocks['blk-001'] = StaffCalendarEvent(
        id: 'blk-001',
        kind: CalendarEventKind.block,
        colorKey: CalendarColorKey.maintenance,
        venueId: _venues[0].id,
        venueName: _venues[0].name,
        title: 'Acoustic rig calibration',
        startsAtUtc: todayStart.add(const Duration(days: 1, hours: 1)),
        endsAtUtc: todayStart.add(const Duration(days: 1, hours: 3)),
        blockReason: BlockReason.maintenance,
        notes: 'Scheduled line-array check before weekend conclave.',
      );
      _blocks['blk-002'] = StaffCalendarEvent(
        id: 'blk-002',
        kind: CalendarEventKind.block,
        colorKey: CalendarColorKey.internal,
        venueId: _venues.length > 2 ? _venues[2].id : _venues[0].id,
        venueName: _venues.length > 2 ? _venues[2].name : _venues[0].name,
        title: 'Department NBA Accreditation Briefing',
        startsAtUtc: todayStart.add(const Duration(hours: 1)),
        endsAtUtc: todayStart.add(const Duration(hours: 3)),
        blockReason: BlockReason.institute,
        renterName: 'Internal · CSE Department',
        notes: 'Internal institute block (no charge).',
      );
      _blocks['blk-003'] = StaffCalendarEvent(
        id: 'blk-003',
        kind: CalendarEventKind.booking,
        colorKey: CalendarColorKey.confirmed,
        venueId: _venues.length > 1 ? _venues[1].id : _venues[0].id,
        venueName: _venues.length > 1 ? _venues[1].name : _venues[0].name,
        title: 'Design Jury Exhibition Walkthrough',
        reference: 'VH-2026-0419',
        status: BookingStatus.confirmed,
        renterName: 'SJBIT Architecture Chapter',
        startsAtUtc: todayStart.add(const Duration(hours: 5)),
        endsAtUtc: todayStart.add(const Duration(hours: 8)),
      );
    }

    // Seed saved views
    _savedViews.addAll([
      const SavedQueueView(
        id: 'view-principal',
        name: 'Needs Principal',
        isPinned: true,
        filters: QueueFilterState(
          needsPrincipalOnly: true,
        ),
      ),
      const SavedQueueView(
        id: 'view-high-value',
        name: 'Above ₹20,000',
        isPinned: true,
        filters: QueueFilterState(
          minAmountPaise: 2000000,
        ),
      ),
      if (_venues.isNotEmpty)
        SavedQueueView(
          id: 'view-auditorium',
          name: 'Main Auditorium',
          filters: QueueFilterState(
            triageTab: QueueTriageTab.all,
            venueId: _venues.first.id,
          ),
        ),
    ]);

    // Seed staff notifications
    _notifications.addAll([
      StaffNotificationItem(
        id: 'notif-1',
        event: NotificationEvent.requestWaitingTooLong,
        title: 'Waiting over 48 hours: VH-2026-0412',
        body:
            'Kengeri Civic Leadership Conclave · Rotary Club of Kengeri for Main Auditorium (600 guests) is awaiting decision.',
        isRead: false,
        createdAtUtc: now.subtract(const Duration(hours: 2)),
        bookingId: 'bk-001',
        bookingReference: 'VH-2026-0412',
      ),
      StaffNotificationItem(
        id: 'notif-2',
        event: NotificationEvent.requestReceivedStaff,
        title: 'New request: VH-2026-0416',
        body:
            'Bengaluru Rust & Systems Workshop · SJBIT IEEE Student Branch requested CSC Seminar Hall for 95 guests.',
        isRead: false,
        createdAtUtc: now.subtract(const Duration(hours: 14)),
        bookingId: 'bk-012',
        bookingReference: 'VH-2026-0416',
      ),
      StaffNotificationItem(
        id: 'notif-3',
        event: NotificationEvent.paymentReceived,
        title: 'Payment captured: VH-2026-0413',
        body: 'SJBIT IEEE Student Branch paid ₹18,400 via UPI. Entry pass issued.',
        isRead: true,
        createdAtUtc: now.subtract(const Duration(days: 1)),
        bookingId: 'bk-002',
        bookingReference: 'VH-2026-0413',
      ),
    ]);

    // Seed payments, deposits, invoices
    _payments.addAll([
      StaffPaymentRecord(
        id: 'pay-001',
        bookingId: 'bk-002',
        bookingReference: 'VH-2026-0413',
        venueName: 'SJBIT Gallery',
        renterName: 'Arjun Mehta · SJBIT IEEE Student Branch',
        amountPaise: 1840000,
        status: PaymentStatus.captured,
        method: PaymentMethodKind.upi,
        providerOrderId: 'order_SJB_20260413',
        createdAtUtc: now.subtract(const Duration(days: 2)),
        capturedAtUtc: now.subtract(const Duration(days: 2)),
      ),
      StaffPaymentRecord(
        id: 'pay-002',
        bookingId: 'bk-005',
        bookingReference: 'VH-2026-0401',
        venueName: 'Executive Board Room',
        renterName: 'Arjun Mehta · SJBIT IEEE Student Branch',
        amountPaise: 472000,
        status: PaymentStatus.captured,
        method: PaymentMethodKind.card,
        providerOrderId: 'order_SJB_20260401',
        createdAtUtc: now.subtract(const Duration(days: 15)),
        capturedAtUtc: now.subtract(const Duration(days: 15)),
      ),
      StaffPaymentRecord(
        id: 'pay-003',
        bookingId: 'bk-009',
        bookingReference: 'VH-2026-0388',
        venueName: 'Executive Board Room',
        renterName: 'Ananya Rao · Kengeri Fine Arts Collective',
        amountPaise: 240000,
        status: PaymentStatus.refunded,
        method: PaymentMethodKind.netbanking,
        providerOrderId: 'order_SJB_20260388',
        createdAtUtc: now.subtract(const Duration(days: 10)),
        capturedAtUtc: now.subtract(const Duration(days: 10)),
      ),
      StaffPaymentRecord(
        id: 'pay-004',
        bookingId: 'bk-004',
        bookingReference: 'VH-2026-0415',
        venueName: 'Dr. Prabhakar Kore Seminar Hall',
        renterName: 'Dr. Kavitha Shetty · CSE Research & Dev Forum',
        amountPaise: 460200,
        status: PaymentStatus.created,
        method: PaymentMethodKind.upi,
        providerOrderId: 'order_SJB_20260415',
        createdAtUtc: now.subtract(const Duration(hours: 3)),
      ),
    ]);

    _deposits.addAll([
      StaffDepositRecord(
        id: 'dep-001',
        bookingId: 'bk-005',
        bookingReference: 'VH-2026-0401',
        venueName: 'Executive Board Room',
        renterName: 'Arjun Mehta · SJBIT IEEE Student Branch',
        amountPaise: 500000,
        status: DepositStatus.held,
        eventEndsAtUtc: now.subtract(const Duration(days: 12)),
        eligibleAtUtc: now.subtract(const Duration(days: 9)),
        isDue: true,
      ),
      StaffDepositRecord(
        id: 'dep-002',
        bookingId: 'bk-002',
        bookingReference: 'VH-2026-0413',
        venueName: 'SJBIT Gallery',
        renterName: 'Arjun Mehta · SJBIT IEEE Student Branch',
        amountPaise: 500000,
        status: DepositStatus.held,
        eventEndsAtUtc: now.add(const Duration(days: 4)),
        eligibleAtUtc: now.add(const Duration(days: 7)),
        isDue: false,
      ),
    ]);

    _invoices.addAll([
      StaffInvoiceRecord(
        id: 'inv-001',
        number: 'SJB/2025-26/00042',
        bookingId: 'bk-002',
        bookingReference: 'VH-2026-0413',
        renterName: 'SJBIT IEEE Student Branch',
        venueName: 'SJBIT Gallery',
        kind: 'tax_invoice',
        taxablePaise: 1135600,
        gstPaise: 204400,
        depositPaise: 500000,
        totalPaise: 1840000,
        issuedAtUtc: now.subtract(const Duration(days: 2)),
        gstSplitLabel: '9% CGST + 9% SGST (Karnataka 29)',
      ),
      StaffInvoiceRecord(
        id: 'inv-002',
        number: 'SJB/2025-26/00039',
        bookingId: 'bk-005',
        bookingReference: 'VH-2026-0401',
        renterName: 'SJBIT IEEE Student Branch',
        venueName: 'Executive Board Room',
        kind: 'tax_invoice',
        taxablePaise: 400000,
        gstPaise: 72000,
        depositPaise: 500000,
        totalPaise: 972000,
        issuedAtUtc: now.subtract(const Duration(days: 15)),
        gstSplitLabel: '9% CGST + 9% SGST (Karnataka 29)',
      ),
      StaffInvoiceRecord(
        id: 'inv-003',
        number: 'SJB/CN/2025-26/00008',
        bookingId: 'bk-009',
        bookingReference: 'VH-2026-0388',
        renterName: 'Kengeri Fine Arts Collective',
        venueName: 'Executive Board Room',
        kind: 'credit_note',
        taxablePaise: 203400,
        gstPaise: 36600,
        depositPaise: 0,
        totalPaise: 240000,
        issuedAtUtc: now.subtract(const Duration(days: 6)),
        gstSplitLabel: '100% cancellation credit note',
      ),
    ]);

    _seeded = true;
  }

  static const Map<String, ({String keyword, String summary, String eventType})>
      _seedAiMeta = {
    'bk-001': (
      keyword: 'Civic Conclave',
      summary:
          'Rotary Club civic leadership summit for 600 guests; exceeds 500-seat Principal threshold.',
      eventType: 'Leadership Conclave',
    ),
    'bk-002': (
      keyword: 'Architecture Expo',
      summary:
          'SJBIT IEEE Student Branch regional architecture showcase for 130 attendees.',
      eventType: 'Exhibition',
    ),
    'bk-003': (
      keyword: 'Cloud Symposium',
      summary:
          'CSE Research & Dev Forum cloud systems symposium for 110 researchers.',
      eventType: 'Academic Symposium',
    ),
    'bk-004': (
      keyword: 'Industry Panel',
      summary:
          'CSE Research & Dev Forum faculty-industry roundtable for 45 participants.',
      eventType: 'Roundtable',
    ),
    'bk-005': (
      keyword: 'Board Review',
      summary:
          'SJBIT IEEE Student Branch quarterly advisory board review for 18 members.',
      eventType: 'Executive Meeting',
    ),
    'bk-006': (
      keyword: 'Sports Invitational',
      summary:
          'Bengaluru District Sports Academy inter-club badminton tournament for 450 attendees.',
      eventType: 'Sports Tournament',
    ),
    'bk-007': (
      keyword: 'Robotics Camp',
      summary:
          'SJBIT IEEE Student Branch weekend robotics boot camp for 80 students.',
      eventType: 'Technical Workshop',
    ),
    'bk-008': (
      keyword: 'Cultural Recital',
      summary:
          'Kengeri Fine Arts Collective evening jazz recital for 140 guests.',
      eventType: 'Cultural Recital',
    ),
    'bk-009': (
      keyword: 'Music Rehearsal',
      summary:
          'Kengeri Fine Arts Collective acoustic ensemble rehearsal for 16 musicians.',
      eventType: 'Arts Rehearsal',
    ),
    'bk-010': (
      keyword: 'Design Critique',
      summary:
          'Kengeri Fine Arts Collective design critique session for 30 participants.',
      eventType: 'Workshop',
    ),
    'bk-011': (
      keyword: 'Chess Qualifiers',
      summary:
          'Bengaluru District Sports Academy district chess qualifiers for 40 players.',
      eventType: 'Sports Qualifiers',
    ),
  };

  StaffConsoleBooking _enrichFromFakeApi(
    BookingSummaryDto s,
    BookingDetailDto? detail,
    VenueSummaryDto venue,
    DateTime now,
  ) {
    final isMainAud = s.venueId == 'ven-main-auditorium';
    final aiMeta = _seedAiMeta[s.id];
    final escalationReasons = <String>[
      if (s.escalationReason != null && s.escalationReason!.isNotEmpty)
        s.escalationReason!,
      if (isMainAud && (s.escalationReason == null || s.escalationReason!.isEmpty))
        'Needs Principal because: Main Auditorium always requires Principal approval.',
    ];
    final blockAdminOnly = s.needsPrincipal && (isMainAud || s.attendees > 500);
    final policyMode = isMainAud
        ? ApprovalPolicyMode.allRequired
        : ApprovalPolicyMode.anyOne;
    final policyName = isMainAud
        ? 'Principal & Administration (Principal mandatory)'
        : 'Standard (either can approve)';

    return _buildRichBooking(
      id: s.id,
      referenceCode: s.referenceCode,
      venue: venue,
      eventName: s.eventName,
      eventType: aiMeta?.eventType ??
          (isMainAud ? 'Leadership Conclave' : 'Institutional Event'),
      purpose: detail?.purpose ??
          'Institutional gathering hosted by ${s.organisationName} at ${s.venueName}.',
      aiSummary: aiMeta?.summary ??
          '${s.organisationName} event for ${s.attendees} guests at ${s.venueName}.',
      aiKeyword: aiMeta?.keyword ?? (isMainAud ? 'Leadership' : 'Campus Event'),
      layoutLabel: isMainAud ? 'Tiered auditorium' : 'Theatre seating',
      renterId: 'usr-${s.id}',
      renterName: s.renterName,
      organisationName: s.organisationName,
      renterEmail: 'events@${s.organisationName.toLowerCase().replaceAll(' ', '')}.org',
      renterPhone: '+91 98450 12345',
      renterCategory: s.organisationName == 'External Individual'
          ? RenterCategory.externalIndividual
          : RenterCategory.externalOrganisation,
      renterVerified: true,
      renterGstin: '29AABCR4821K1Z9',
      startsAtUtc: s.startsAtUtc,
      endsAtUtc: s.endsAtUtc,
      attendees: s.attendees,
      totalPayablePaise: s.totalPayablePaise,
      status: s.status,
      needsPrincipal: s.needsPrincipal,
      escalationReasons: escalationReasons,
      policyMode: policyMode,
      policyName: policyName,
      blockAdminOnly: blockAdminOnly,
      quote: detail?.quote,
      createdAtUtc: s.createdAtUtc,
      paymentDeadlineUtc: detail?.paymentDeadlineUtc,
      conditionsText: detail?.conditionsText,
      rejectionReason: detail?.rejectionReason,
    );
  }

  StaffConsoleBooking _buildRichBooking({
    required String id,
    required String referenceCode,
    required VenueSummaryDto venue,
    required String eventName,
    required String eventType,
    required String purpose,
    required String layoutLabel,
    required String renterId,
    required String renterName,
    required String organisationName,
    required String renterEmail,
    required String renterPhone,
    required RenterCategory renterCategory,
    required bool renterVerified,
    required DateTime startsAtUtc,
    required DateTime endsAtUtc,
    required int attendees,
    required int totalPayablePaise,
    required BookingStatus status,
    required bool needsPrincipal,
    required List<String> escalationReasons,
    required DateTime createdAtUtc,
    String aiSummary = '',
    String aiKeyword = '',
    String? renterGstin,
    ApprovalPolicyMode policyMode = ApprovalPolicyMode.anyOne,
    String policyName = 'Standard (either can approve)',
    bool blockAdminOnly = false,
    bool renterDocPending = false,
    PriceQuoteDto? quote,
    DateTime? paymentDeadlineUtc,
    String? conditionsText,
    String? rejectionReason,
    bool isNewRealtime = false,
  }) {
    final isApprovedLike = status == BookingStatus.approved ||
        status == BookingStatus.confirmed ||
        status == BookingStatus.completed;
    final isRejected = status == BookingStatus.rejected;

    final steps = switch (policyMode) {
      ApprovalPolicyMode.anyOne => [
          StaffApprovalStep(
            stepOrder: 1,
            requiredRole: 'administration or principal',
            state: isApprovedLike
                ? ApprovalStepState.approved
                : (isRejected
                    ? ApprovalStepState.rejected
                    : ApprovalStepState.pending),
            decidedByName: isApprovedLike || isRejected ? 'Campus Administration' : null,
            decidedAtUtc: isApprovedLike || isRejected
                ? createdAtUtc.add(const Duration(hours: 4))
                : null,
          ),
        ],
      ApprovalPolicyMode.sequential => [
          StaffApprovalStep(
            stepOrder: 1,
            requiredRole: 'administration',
            state: isApprovedLike
                ? ApprovalStepState.approved
                : ApprovalStepState.pending,
          ),
          StaffApprovalStep(
            stepOrder: 2,
            requiredRole: 'principal',
            state: isApprovedLike
                ? ApprovalStepState.approved
                : ApprovalStepState.pending,
          ),
        ],
      ApprovalPolicyMode.allRequired => [
          StaffApprovalStep(
            stepOrder: 1,
            requiredRole: 'administration',
            state: isApprovedLike
                ? ApprovalStepState.approved
                : ApprovalStepState.pending,
          ),
          StaffApprovalStep(
            stepOrder: 1,
            requiredRole: 'principal',
            state: isApprovedLike
                ? ApprovalStepState.approved
                : ApprovalStepState.pending,
          ),
        ],
    };

    final summaryText = switch (policyMode) {
      ApprovalPolicyMode.anyOne => blockAdminOnly
          ? 'Principal approval required due to escalation rule.'
          : 'Either Administration or Principal can decide.',
      ApprovalPolicyMode.sequential =>
        'Step 1 of ${steps.length}: with Administration, then Principal.',
      ApprovalPolicyMode.allRequired =>
        'Both Administration and Principal must approve.',
    };

    final effectiveQuote = quote ??
        PriceQuoteDto(
          lines: [
            PriceQuoteLineDto(
              key: 'rental',
              label: '${venue.name} slot rental',
              amountPaise: (totalPayablePaise - 500000) * 100 ~/ 118,
            ),
            PriceQuoteLineDto(
              key: 'gst',
              label: 'GST (9% CGST + 9% SGST)',
              amountPaise: (totalPayablePaise - 500000) -
                  ((totalPayablePaise - 500000) * 100 ~/ 118),
            ),
          ],
          taxableSubtotalPaise: (totalPayablePaise - 500000) * 100 ~/ 118,
          gstPaise: (totalPayablePaise - 500000) -
              ((totalPayablePaise - 500000) * 100 ~/ 118),
          depositPaise: 500000,
          totalPayablePaise: totalPayablePaise,
          taxSummaryNote:
              'Default GST/SAC configuration — to be confirmed with the college accounts office.',
        );

    return StaffConsoleBooking(
      id: id,
      referenceCode: referenceCode,
      venueId: venue.id,
      venueName: venue.name,
      venueCapacity: venue.capacity,
      venueCategory: venue.category,
      eventName: eventName,
      eventType: eventType,
      purpose: purpose,
      aiSummary: aiSummary.isNotEmpty ? aiSummary : purpose,
      aiKeyword: aiKeyword.isNotEmpty ? aiKeyword : eventType,
      layoutLabel: layoutLabel,
      renterId: renterId,
      renterName: renterName,
      organisationName: organisationName,
      renterCategory: renterCategory,
      renterVerified: renterVerified,
      renterEmail: renterEmail,
      renterPhone: renterPhone,
      renterGstin: renterGstin,
      venueThumbUrl: venue.coverMedia.cardUrl,
      startsAtUtc: startsAtUtc,
      endsAtUtc: endsAtUtc,
      attendees: attendees,
      totalPayablePaise: totalPayablePaise,
      status: status,
      version: 1,
      needsPrincipal: needsPrincipal,
      escalationReasons: escalationReasons,
      approvalProgress: StaffApprovalProgress(
        policyName: policyName,
        mode: policyMode,
        steps: steps,
        allowedRolesNow: blockAdminOnly
            ? const ['principal', 'super_admin']
            : const ['administration', 'principal', 'super_admin'],
        blockAdminOnly: blockAdminOnly,
        isSatisfied: isApprovedLike,
        isRejected: isRejected,
        summaryText: summaryText,
        nextActor: blockAdminOnly ? 'Principal' : 'Administration or Principal',
      ),
      checks: [
        StaffAutomaticCheck(
          key: 'conflict',
          title: 'Schedule availability',
          explanation: '${venue.name} is free for the requested time and buffer.',
          status: AutomaticCheckStatus.pass,
        ),
        StaffAutomaticCheck(
          key: 'capacity',
          title: 'Venue capacity',
          explanation:
              '$attendees guests fits inside the ${venue.capacity}-seat limit.',
          status: attendees <= venue.capacity
              ? AutomaticCheckStatus.pass
              : AutomaticCheckStatus.fail,
        ),
        const StaffAutomaticCheck(
          key: 'hours',
          title: 'Operating hours',
          explanation: 'Within Mon–Sat 08:00 am to 08:00 pm IST campus hours.',
          status: AutomaticCheckStatus.pass,
        ),
        const StaffAutomaticCheck(
          key: 'window',
          title: 'Advance window',
          explanation: 'Inside the 30-day advance booking window.',
          status: AutomaticCheckStatus.pass,
        ),
        StaffAutomaticCheck(
          key: 'documents',
          title: 'Organiser documents',
          explanation: renterDocPending
              ? 'ID proof uploaded; organisation letter still pending review.'
              : 'Authorisation letter and coordinator ID attached.',
          status: renterDocPending
              ? AutomaticCheckStatus.warn
              : AutomaticCheckStatus.pass,
        ),
        const StaffAutomaticCheck(
          key: 'blackout',
          title: 'Blackout calendar',
          explanation: 'No academic holiday or examination hold on this date.',
          status: AutomaticCheckStatus.pass,
        ),
        const StaffAutomaticCheck(
          key: 'addon_stock',
          title: 'Add-on stock',
          explanation: 'Requested chairs and AV equipment are in stock.',
          status: AutomaticCheckStatus.pass,
        ),
        StaffAutomaticCheck(
          key: 'renter_verified',
          title: 'Renter verification',
          explanation: renterVerified
              ? 'Organiser profile and phone verified.'
              : 'First-time external organiser; profile pending manual check.',
          status: renterVerified
              ? AutomaticCheckStatus.pass
              : AutomaticCheckStatus.warn,
        ),
      ],
      quote: effectiveQuote,
      addons: const [
        StaffBookingAddonItem(
          id: 'addon-chairs',
          name: 'Extra banquet chairs',
          quantity: 25,
          unit: AddonUnit.piece,
          unitPricePaise: 2500,
        ),
        StaffBookingAddonItem(
          id: 'addon-wireless-mic',
          name: 'Wireless handheld microphone',
          quantity: 2,
          unit: AddonUnit.event,
          unitPricePaise: 50000,
        ),
      ],
      documents: [
        StaffBookingDocument(
          id: 'doc-$id-1',
          kind: DocumentKind.orgLetter,
          filename: '${referenceCode}_request_letter.pdf',
          mime: 'application/pdf',
          sizeBytes: 248120,
          status:
              renterDocPending ? DocumentStatus.pending : DocumentStatus.verified,
          previewUrl: venue.coverMedia.heroUrl,
          summaryNote:
              'Official letterhead signed by $renterName for $eventName.',
        ),
        StaffBookingDocument(
          id: 'doc-$id-2',
          kind: DocumentKind.idProof,
          filename: 'coordinator_id_card.webp',
          mime: 'image/webp',
          sizeBytes: 112400,
          status: DocumentStatus.verified,
          previewUrl: venue.coverMedia.cardUrl,
          summaryNote: 'Verified government photo ID on file.',
        ),
      ],
      renterHistory: const StaffRenterHistory(
        totalBookings: 4,
        completedBookings: 3,
        cancelledBookings: 1,
        rejectedBookings: 0,
      ),
      timeline: [
        StaffTimelineEntry(
          id: '$id-t1',
          type: BookingEventType.created,
          title: 'Booking draft created',
          actorName: renterName,
          occurredAtUtc: createdAtUtc.subtract(const Duration(minutes: 12)),
        ),
        StaffTimelineEntry(
          id: '$id-t2',
          type: BookingEventType.submitted,
          title: 'Submitted for approval',
          actorName: renterName,
          occurredAtUtc: createdAtUtc,
        ),
      ],
      notes: [
        StaffTimelineEntry(
          id: '$id-n1',
          type: BookingEventType.noteAdded,
          title: 'Administration note',
          actorName: 'Campus Administration',
          note: 'Checked AV readiness with academic block technician.',
          occurredAtUtc: createdAtUtc.add(const Duration(hours: 2)),
        ),
      ],
      callLogs: const [],
      createdAtUtc: createdAtUtc,
      slaTargetHours: 48,
      paymentDeadlineUtc: paymentDeadlineUtc,
      conditions: conditionsText != null && conditionsText.isNotEmpty
          ? [conditionsText]
          : const [],
      rejectionReason: rejectionReason,
      decidedByName: isApprovedLike
          ? 'Dr. Mahendra Prashanth'
          : (isRejected ? 'Campus Administration' : null),
      decidedByRole: isApprovedLike
          ? 'Principal'
          : (isRejected ? 'Administration' : null),
      decidedAtUtc: isApprovedLike || isRejected
          ? createdAtUtc.add(const Duration(hours: 5))
          : null,
      isNewRealtime: isNewRealtime,
    );
  }

  bool _canAccessVenue(StaffMeDto? staffMe, String venueId) {
    final assigned = staffMe?.assignedVenueIds;
    if (assigned == null) return true;
    return assigned.contains(venueId);
  }

  bool _hasPermission(StaffMeDto? staffMe, String permission) =>
      staffMe?.hasPermission(permission) ?? false;

  @override
  Future<Result<List<VenueSummaryDto>, AppFailure>> listStaffVenues({
    required StaffMeDto? staffMe,
  }) async {
    if (simulatedOffline) return const Result.err(OfflineFailure());
    await _ensureSeeded();
    final latestRes = await _venuesRepo.listVenues();
    if (latestRes.isOk) {
      final latestItems = latestRes.getOrNull!.items;
      final latestById = <String, VenueSummaryDto>{
        for (final item in latestItems) item.id: item,
      };
      final merged = <VenueSummaryDto>[
        for (final existing in _venues)
          latestById.remove(existing.id) ?? existing,
        ...latestById.values,
      ];
      _venues
        ..clear()
        ..addAll(merged);
    }
    final filtered = _venues
        .where((v) => _canAccessVenue(staffMe, v.id))
        .toList(growable: false);
    return Result.ok(filtered);
  }

  @override
  Future<Result<AdminVenueRecordDto, AppFailure>> createVenue(
    AdminVenueCreateDto request,
  ) async {
    if (simulatedOffline) return const Result.err(OfflineFailure());
    await _ensureSeeded();
    final api = _adminApi ?? (_venuesRepo is AdminApi ? _venuesRepo as AdminApi : null);
    if (api == null) {
      return const Result.err(
        UnexpectedFailure(message: 'Admin venue creation API is unavailable.'),
      );
    }
    final res = await api.createVenue(request);
    res.fold(
      ok: (record) {
        final summary = record.detail.summary;
        final idx = _venues.indexWhere((v) => v.id == summary.id);
        if (idx >= 0) {
          _venues[idx] = summary;
        } else {
          _venues.add(summary);
        }
        _realtimeController.add(
          StaffRealtimeEvent(
            id: 'evt-${_seq++}',
            type: StaffRealtimeEventType.calendarChanged,
            summary: 'Added campus venue: ${summary.name}',
            occurredAtUtc: _clock.nowUtc(),
          ),
        );
      },
      err: (_) {},
    );
    return res;
  }

  @override
  Future<Result<StaffDashboardRichData, AppFailure>> getDashboard({
    required StaffMeDto? staffMe,
    bool refresh = false,
  }) async {
    if (simulatedOffline) return const Result.err(OfflineFailure());
    if (!_hasPermission(staffMe, PermissionCode.bookingsView) &&
        !_hasPermission(staffMe, PermissionCode.reportsView) &&
        !_hasPermission(staffMe, PermissionCode.paymentsView)) {
      return const Result.err(ForbiddenFailure());
    }
    await _ensureSeeded();
    final now = _clock.nowUtc();
    final scopedBookings = _bookings.values
        .where((b) => _canAccessVenue(staffMe, b.venueId))
        .toList();
    final pending = scopedBookings.where((b) => b.needsDecision).toList()
      ..sort((a, b) {
        if (a.needsPrincipal != b.needsPrincipal) {
          return a.needsPrincipal ? -1 : 1;
        }
        return a.createdAtUtc.compareTo(b.createdAtUtc);
      });

    final principalCount = pending.where((b) => b.needsPrincipal).length;
    final confirmedCount = scopedBookings
        .where(
          (b) =>
              b.status == BookingStatus.confirmed ||
              b.status == BookingStatus.completed,
        )
        .length;

    final calRes = await getCalendarEvents(
      fromUtc: DateTime.utc(now.year, now.month, now.day),
      toUtc: DateTime.utc(now.year, now.month, now.day).add(
        const Duration(days: 7),
      ),
      staffMe: staffMe,
    );
    final calEvents = calRes.getOrNull ?? const <StaffCalendarEvent>[];
    final todayIst = toIstWallClock(now);
    final todayEvents = calEvents.where((e) {
      final ist = toIstWallClock(e.startsAtUtc);
      return ist.year == todayIst.year &&
          ist.month == todayIst.month &&
          ist.day == todayIst.day;
    }).toList();

    final recent = <StaffTimelineEntry>[
      for (final b in scopedBookings.take(6))
        if (b.timeline.isNotEmpty) b.timeline.last,
    ]..sort((a, b) => b.occurredAtUtc.compareTo(a.occurredAtUtc));

    final kpis = [
      KpiMetricDto(
        label: 'Awaiting decision',
        valueLabel: '${pending.length}',
        deltaLabel: '$principalCount flagged Needs Principal',
        deltaPositive: principalCount == 0,
        sparkline: const [3, 4, 5, 4, 6, 5, 4],
      ),
      KpiMetricDto(
        label: 'Needs Principal',
        valueLabel: '$principalCount',
        deltaLabel: 'Within 48 hr target',
        deltaPositive: true,
        sparkline: const [1, 2, 2, 3, 2, 2, 2],
      ),
      KpiMetricDto(
        label: "Today's events",
        valueLabel: '${todayEvents.length}',
        deltaLabel: 'Across ${_venues.length} campus venues',
        deltaPositive: true,
        sparkline: const [2, 1, 3, 2, 4, 2, 2],
      ),
      const KpiMetricDto(
        label: 'Revenue this month',
        valueLabel: '₹4,82,500',
        deltaLabel: '+18% vs last month',
        deltaPositive: true,
        sparkline: [12, 18, 25, 31, 38, 44, 48],
      ),
    ];

    const utilisationKpi = KpiMetricDto(
      label: 'Campus utilisation',
      valueLabel: '68%',
      deltaLabel: 'Mon–Sat peak 10:00 am – 4:00 pm',
      deltaPositive: true,
      sparkline: [52, 58, 61, 64, 66, 65, 68],
    );

    final heatmap = <HeatmapCellData>[];
    for (var day = 0; day < 7; day++) {
      for (var hour = 8; hour <= 19; hour++) {
        final isSunday = day == 6;
        final isPeak = !isSunday && hour >= 9 && hour <= 16;
        final count = isSunday
            ? 0
            : (isPeak ? ((day + hour) % 4) + 1 : ((day + hour) % 2));
        heatmap.add(
          HeatmapCellData(
            weekday: day,
            hour: hour,
            bookingCount: count,
            intensity: (count / 4.0).clamp(0.0, 1.0),
          ),
        );
      }
    }

    const revenueSeries = [
      RevenuePointData(label: 'Wk 1', grossPaise: 9500000, netPaise: 8800000),
      RevenuePointData(label: 'Wk 2', grossPaise: 12400000, netPaise: 11800000),
      RevenuePointData(label: 'Wk 3', grossPaise: 14100000, netPaise: 13200000),
      RevenuePointData(label: 'Wk 4', grossPaise: 18400000, netPaise: 14450000),
    ];

    final leadItem = pending.isNotEmpty ? pending.first : null;
    final execSummary = leadItem == null
        ? 'All venue requests are reviewed. $confirmedCount events are confirmed this month with ₹4,82,500 in net venue revenue.'
        : '${pending.length} requests await review ($principalCount flagged Needs Principal), led by ${leadItem.eventName} (${leadItem.displayOrganiser}) at ${leadItem.venueName} for ${formatGuests(leadItem.attendees)}.';

    return Result.ok(
      StaffDashboardRichData(
        kpis: kpis,
        utilisationKpi: utilisationKpi,
        pendingQueue: pending,
        todaySchedule: todayEvents,
        upcoming7Days: calEvents,
        recentActivity: recent.take(8).toList(growable: false),
        executiveSummaryParagraph: execSummary,
        executiveHeadline: ExecutiveHeadlineStats(
          totalBookings: scopedBookings.length + 12,
          confirmedBookings: confirmedCount + 16,
          netRevenuePaise: 48250000,
          utilisationPercent: 68.4,
          pendingPrincipalApprovals: principalCount,
          medianTurnaroundHours: 6.4,
        ),
        heatmap: heatmap,
        revenueSeries: revenueSeries,
      ),
    );
  }

  @override
  Future<Result<List<StaffConsoleBooking>, AppFailure>> listBookings({
    required StaffMeDto? staffMe,
    QueueFilterState filters = const QueueFilterState(),
  }) async {
    if (simulatedOffline) return const Result.err(OfflineFailure());
    if (!_hasPermission(staffMe, PermissionCode.bookingsView)) {
      return const Result.err(ForbiddenFailure());
    }
    await _ensureSeeded();
    final q = filters.searchQuery.trim().toLowerCase();

    final items = _bookings.values.where((b) {
      if (!_canAccessVenue(staffMe, b.venueId)) return false;

      // Triage tab filter
      switch (filters.triageTab) {
        case QueueTriageTab.needsDecision:
          if (!b.needsDecision) return false;
        case QueueTriageTab.waitingRenter:
          if (b.status != BookingStatus.needsChanges) return false;
        case QueueTriageTab.awaitingPayment:
          if (b.status != BookingStatus.approved &&
              b.status != BookingStatus.paymentPending) {
            return false;
          }
        case QueueTriageTab.confirmed:
          if (b.status != BookingStatus.confirmed &&
              b.status != BookingStatus.completed) {
            return false;
          }
        case QueueTriageTab.all:
          break;
      }

      if (filters.status != null && b.status != filters.status) return false;
      if (filters.venueId != null && b.venueId != filters.venueId) return false;
      if (filters.renterCategory != null &&
          b.renterCategory != filters.renterCategory) {
        return false;
      }
      if (filters.needsPrincipalOnly && !b.needsPrincipal) return false;
      if (filters.minAmountPaise != null &&
          b.totalPayablePaise < filters.minAmountPaise!) {
        return false;
      }
      if (filters.dateFromUtc != null &&
          b.startsAtUtc.isBefore(filters.dateFromUtc!)) {
        return false;
      }
      if (filters.dateToUtc != null &&
          b.startsAtUtc.isAfter(filters.dateToUtc!)) {
        return false;
      }
      if (q.isNotEmpty) {
        final match = b.referenceCode.toLowerCase().contains(q) ||
            b.eventName.toLowerCase().contains(q) ||
            b.venueName.toLowerCase().contains(q) ||
            b.renterName.toLowerCase().contains(q) ||
            b.organisationName.toLowerCase().contains(q);
        if (!match) return false;
      }
      return true;
    }).toList()
      ..sort((a, b) {
        switch (filters.sort) {
          case QueueSortOption.waitingDesc:
            return a.createdAtUtc.compareTo(b.createdAtUtc);
          case QueueSortOption.createdDesc:
            return b.createdAtUtc.compareTo(a.createdAtUtc);
          case QueueSortOption.dateAsc:
            return a.startsAtUtc.compareTo(b.startsAtUtc);
          case QueueSortOption.amountDesc:
            return b.totalPayablePaise.compareTo(a.totalPayablePaise);
        }
      });

    return Result.ok(items);
  }

  @override
  Future<Result<StaffConsoleBooking, AppFailure>> getBookingDetail(
    String bookingId, {
    required StaffMeDto? staffMe,
  }) async {
    if (simulatedOffline) return const Result.err(OfflineFailure());
    if (!_hasPermission(staffMe, PermissionCode.bookingsView)) {
      return const Result.err(ForbiddenFailure());
    }
    await _ensureSeeded();
    for (final b in _bookings.values) {
      if (b.id == bookingId || b.referenceCode == bookingId) {
        if (!_canAccessVenue(staffMe, b.venueId)) {
          return const Result.err(ForbiddenFailure());
        }
        return Result.ok(b);
      }
    }
    return const Result.err(NotFoundFailure(message: 'Booking request not found.'));
  }

  @override
  Future<Result<StaffConsoleBooking, AppFailure>> openForReview({
    required String bookingId,
    required int expectedVersion,
    required StaffMeDto? staffMe,
  }) async {
    if (simulatedOffline) return const Result.err(OfflineFailure());
    if (!_hasPermission(staffMe, PermissionCode.bookingsApprove)) {
      return const Result.err(ForbiddenFailure());
    }
    await _ensureSeeded();
    final existing = _bookings[bookingId];
    if (existing == null) {
      return const Result.err(NotFoundFailure());
    }
    if (existing.status != BookingStatus.requested) {
      return Result.ok(existing);
    }
    if (existing.version != expectedVersion) {
      return const Result.err(
        ConflictFailure(
          code: ErrorCode.versionConflict,
          message: 'This request was updated by someone else. Reloaded latest details.',
        ),
      );
    }
    final now = _clock.nowUtc();
    final updated = existing.copyWith(
      status: BookingStatus.underReview,
      version: existing.version + 1,
      timeline: [
        ...existing.timeline,
        StaffTimelineEntry(
          id: 'ev-${_seq++}',
          type: BookingEventType.openedForReview,
          title: 'Opened for review',
          actorName: staffMe?.user.name ?? 'Staff',
          occurredAtUtc: now,
        ),
      ],
    );
    _bookings[bookingId] = updated;
    return Result.ok(updated);
  }

  bool _callerIsPrincipalOrSuper(StaffMeDto? staffMe) {
    if (staffMe == null) return false;
    return staffMe.roles.contains(StaffRoleName.principal.wireValue) ||
        staffMe.roles.contains(StaffRoleName.superAdmin.wireValue) ||
        staffMe.hasPermission(PermissionCode.bookingsOverride);
  }

  @override
  Future<Result<DecisionOutcome, AppFailure>> decideBooking({
    required String bookingId,
    required ApprovalDecision decision,
    required int expectedVersion,
    required StaffMeDto? staffMe,
    int? paymentDeadlineHours,
    String? note,
    List<String> conditions = const <String>[],
    String? reason,
  }) async {
    if (simulatedOffline) return const Result.err(OfflineFailure());
    if (!_hasPermission(staffMe, PermissionCode.bookingsApprove)) {
      return const Result.err(ForbiddenFailure());
    }
    await _ensureSeeded();
    final existing = _bookings[bookingId];
    if (existing == null) {
      return const Result.err(NotFoundFailure(message: 'Booking request not found.'));
    }
    if (!_canAccessVenue(staffMe, existing.venueId)) {
      return const Result.err(ForbiddenFailure());
    }

    if (!existing.needsDecision && existing.status != BookingStatus.needsChanges) {
      final who = existing.decidedByName ?? 'another reviewer';
      return Result.err(
        ConflictFailure(
          code: ErrorCode.alreadyDecided,
          message: 'Already decided by $who.',
          details: {
            'decided_by': who,
            'status': existing.status.wireValue,
          },
        ),
      );
    }

    if (existing.version != expectedVersion) {
      return Result.err(
        ConflictFailure(
          code: ErrorCode.versionConflict,
          message:
              'This request changed while you were reviewing (version mismatch). Please reload.',
          details: {'current_version': existing.version},
        ),
      );
    }

    if (decision == ApprovalDecision.reject &&
        (reason == null || reason.trim().length < 10)) {
      return const Result.err(
        ValidationFailure(
          message: 'Please provide a rejection reason of at least 10 characters.',
        ),
      );
    }

    if (decision == ApprovalDecision.requestChanges &&
        (reason == null || reason.trim().isEmpty) &&
        (note == null || note.trim().isEmpty)) {
      return const Result.err(
        ValidationFailure(
          message: 'Please explain what the organiser needs to update.',
        ),
      );
    }

    final isPrincipal = _callerIsPrincipalOrSuper(staffMe);
    if ((decision == ApprovalDecision.approve ||
            decision == ApprovalDecision.approveWithConditions) &&
        existing.approvalProgress.blockAdminOnly &&
        !isPrincipal) {
      return const Result.err(
        ForbiddenFailure(
          code: ErrorCode.approvalStepNotAllowed,
          message:
              'Administration cannot give final approval alone when Principal review is required. Forward to Principal instead.',
        ),
      );
    }

    // Sync with underlying FakeApi when possible so Renter views reflect changes immediately
    await _staffRepo.decideBooking(
      bookingId: bookingId,
      decision: decision,
      note: note,
      conditions: conditions.isEmpty ? null : conditions.join('; '),
      reason: reason,
    );

    final now = _clock.nowUtc();
    final actorName = staffMe?.user.name ?? 'Staff';
    final actorRole = (staffMe?.roles.isNotEmpty ?? false)
        ? staffMe!.roles.first
        : 'administration';
    final deadlineHrs = paymentDeadlineHours ?? existing.paymentDeadlineHours;

    final nextStatus = switch (decision) {
      ApprovalDecision.approve ||
      ApprovalDecision.approveWithConditions =>
        BookingStatus.approved,
      ApprovalDecision.requestChanges => BookingStatus.needsChanges,
      ApprovalDecision.reject => BookingStatus.rejected,
      ApprovalDecision.forward => BookingStatus.underReview,
    };

    final eventType = switch (decision) {
      ApprovalDecision.approve => BookingEventType.approved,
      ApprovalDecision.approveWithConditions =>
        BookingEventType.approvedWithConditions,
      ApprovalDecision.requestChanges => BookingEventType.changesRequested,
      ApprovalDecision.reject => BookingEventType.rejected,
      ApprovalDecision.forward => BookingEventType.forwarded,
    };

    final eventTitle = switch (decision) {
      ApprovalDecision.approve => 'Approved by $actorName',
      ApprovalDecision.approveWithConditions =>
        'Approved with conditions by $actorName',
      ApprovalDecision.requestChanges => 'Changes requested by $actorName',
      ApprovalDecision.reject => 'Rejected by $actorName',
      ApprovalDecision.forward => 'Forwarded to Principal by $actorName',
    };

    final nextSteps = [
      for (final step in existing.approvalProgress.steps)
        step.copyWith(
          state: switch (decision) {
            ApprovalDecision.approve ||
            ApprovalDecision.approveWithConditions =>
              ApprovalStepState.approved,
            ApprovalDecision.reject => ApprovalStepState.rejected,
            ApprovalDecision.requestChanges ||
            ApprovalDecision.forward =>
              step.state,
          },
          decidedByName: decision == ApprovalDecision.forward ? null : actorName,
          decidedAtUtc: decision == ApprovalDecision.forward ? null : now,
        ),
    ];

    final updated = existing.copyWith(
      status: nextStatus,
      version: existing.version + 1,
      needsPrincipal:
          decision == ApprovalDecision.forward || existing.needsPrincipal,
      escalationReasons: decision == ApprovalDecision.forward &&
              existing.escalationReasons.isEmpty
          ? const ['Forwarded to Principal for final decision.']
          : existing.escalationReasons,
      paymentDeadlineHours: deadlineHrs,
      paymentDeadlineUtc: nextStatus == BookingStatus.approved
          ? now.add(Duration(hours: deadlineHrs))
          : null,
      conditions: conditions,
      rejectionReason: decision == ApprovalDecision.reject ? reason : null,
      decidedByName: decision == ApprovalDecision.forward ? null : actorName,
      decidedByRole: decision == ApprovalDecision.forward ? null : actorRole,
      decidedAtUtc: decision == ApprovalDecision.forward ? null : now,
      isNewRealtime: false,
      approvalProgress: StaffApprovalProgress(
        policyName: existing.approvalProgress.policyName,
        mode: existing.approvalProgress.mode,
        steps: nextSteps,
        allowedRolesNow: nextStatus == BookingStatus.approved ||
                nextStatus == BookingStatus.rejected
            ? const []
            : existing.approvalProgress.allowedRolesNow,
        blockAdminOnly: existing.approvalProgress.blockAdminOnly,
        isSatisfied: nextStatus == BookingStatus.approved,
        isRejected: nextStatus == BookingStatus.rejected,
        summaryText: switch (decision) {
          ApprovalDecision.approve ||
          ApprovalDecision.approveWithConditions =>
            'Approved by $actorName · Payment due in $deadlineHrs hours.',
          ApprovalDecision.requestChanges =>
            'Waiting for organiser to update and resubmit.',
          ApprovalDecision.reject => 'Rejected by $actorName.',
          ApprovalDecision.forward =>
            'Forwarded to Principal for final review.',
        },
      ),
      timeline: [
        ...existing.timeline,
        StaffTimelineEntry(
          id: 'ev-${_seq++}',
          type: eventType,
          title: eventTitle,
          actorName: actorName,
          note: reason ?? note ?? (conditions.isEmpty ? null : conditions.join('; ')),
          occurredAtUtc: now,
        ),
      ],
    );

    final undoToken = 'undo_${bookingId}_${_seq++}';
    final undoExpires = now.add(const Duration(seconds: 6));
    _undoSnapshots[undoToken] = _UndoSnapshot(
      bookingId: bookingId,
      previousBooking: existing,
      expiresAtUtc: undoExpires,
    );
    _bookings[bookingId] = updated;

    _realtimeController.add(
      StaffRealtimeEvent(
        id: 'evt-${_seq++}',
        type: StaffRealtimeEventType.requestDecided,
        summary: '${updated.referenceCode} updated: $eventTitle',
        occurredAtUtc: now,
        bookingId: bookingId,
      ),
    );

    return Result.ok(
      DecisionOutcome(
        booking: updated,
        undoToken: undoToken,
        undoExpiresAtUtc: undoExpires,
      ),
    );
  }

  @override
  Future<Result<StaffConsoleBooking, AppFailure>> undoDecision({
    required String bookingId,
    required String undoToken,
    required StaffMeDto? staffMe,
  }) async {
    if (simulatedOffline) return const Result.err(OfflineFailure());
    if (!_hasPermission(staffMe, PermissionCode.bookingsApprove)) {
      return const Result.err(ForbiddenFailure());
    }
    final snap = _undoSnapshots.remove(undoToken);
    if (snap == null || snap.bookingId != bookingId) {
      return const Result.err(
        ConflictFailure(
          code: ErrorCode.invalidTransition,
          message: 'The 6-second undo window has expired.',
        ),
      );
    }
    final now = _clock.nowUtc();
    if (now.isAfter(snap.expiresAtUtc)) {
      return const Result.err(
        ConflictFailure(
          code: ErrorCode.invalidTransition,
          message: 'The 6-second undo window has expired.',
        ),
      );
    }
    final restored = snap.previousBooking.copyWith(
      version: (_bookings[bookingId]?.version ?? snap.previousBooking.version) + 1,
      timeline: [
        ...snap.previousBooking.timeline,
        StaffTimelineEntry(
          id: 'ev-undo-${_seq++}',
          type: BookingEventType.openedForReview,
          title: 'Decision undone within 6-second window',
          actorName: staffMe?.user.name ?? 'Staff',
          occurredAtUtc: now,
        ),
      ],
    );
    _bookings[bookingId] = restored;
    _realtimeController.add(
      StaffRealtimeEvent(
        id: 'evt-${_seq++}',
        type: StaffRealtimeEventType.requestUpdated,
        summary: '${restored.referenceCode} decision undone',
        occurredAtUtc: now,
        bookingId: bookingId,
      ),
    );
    return Result.ok(restored);
  }

  @override
  Future<Result<BulkDecisionOutcome, AppFailure>> bulkDecide({
    required List<String> bookingIds,
    required ApprovalDecision decision,
    required StaffMeDto? staffMe,
    String? reason,
  }) async {
    if (simulatedOffline) return const Result.err(OfflineFailure());
    if (!_hasPermission(staffMe, PermissionCode.bookingsApprove)) {
      return const Result.err(ForbiddenFailure());
    }
    await _ensureSeeded();
    final results = <BulkDecisionItemStatus>[];
    var succeeded = 0;
    var failed = 0;

    for (final id in bookingIds) {
      final b = _bookings[id];
      if (b == null) {
        failed++;
        results.add(
          BulkDecisionItemStatus(
            bookingId: id,
            referenceCode: id,
            ok: false,
            message: 'Booking not found.',
          ),
        );
        continue;
      }
      if (decision == ApprovalDecision.approve && b.needsPrincipal) {
        failed++;
        results.add(
          BulkDecisionItemStatus(
            bookingId: id,
            referenceCode: b.referenceCode,
            ok: false,
            message: 'Flagged Needs Principal — review individually.',
          ),
        );
        continue;
      }
      if (decision == ApprovalDecision.approve && b.hasFailingChecks) {
        failed++;
        results.add(
          BulkDecisionItemStatus(
            bookingId: id,
            referenceCode: b.referenceCode,
            ok: false,
            message: 'Failed an automatic check — review individually.',
          ),
        );
        continue;
      }
      final res = await decideBooking(
        bookingId: id,
        decision: decision,
        expectedVersion: b.version,
        staffMe: staffMe,
        reason: reason,
      );
      res.fold(
        ok: (_) {
          succeeded++;
          results.add(
            BulkDecisionItemStatus(
              bookingId: id,
              referenceCode: b.referenceCode,
              ok: true,
              message: decision == ApprovalDecision.approve
                  ? 'Approved'
                  : 'Rejected',
            ),
          );
        },
        err: (err) {
          failed++;
          results.add(
            BulkDecisionItemStatus(
              bookingId: id,
              referenceCode: b.referenceCode,
              ok: false,
              message: err.message,
            ),
          );
        },
      );
    }

    return Result.ok(
      BulkDecisionOutcome(
        succeeded: succeeded,
        failed: failed,
        results: results,
      ),
    );
  }

  @override
  Future<Result<StaffTimelineEntry, AppFailure>> addNote({
    required String bookingId,
    required String note,
    required StaffMeDto? staffMe,
  }) async {
    if (simulatedOffline) return const Result.err(OfflineFailure());
    if (!_hasPermission(staffMe, PermissionCode.bookingsView)) {
      return const Result.err(ForbiddenFailure());
    }
    final clean = note.trim();
    if (clean.isEmpty) {
      return const Result.err(ValidationFailure(message: 'Enter a note first.'));
    }
    final existing = _bookings[bookingId];
    if (existing == null) return const Result.err(NotFoundFailure());
    final entry = StaffTimelineEntry(
      id: 'note-${_seq++}',
      type: BookingEventType.noteAdded,
      title: 'Staff note',
      actorName: staffMe?.user.name ?? 'Staff',
      note: clean,
      occurredAtUtc: _clock.nowUtc(),
    );
    _bookings[bookingId] = existing.copyWith(
      notes: [...existing.notes, entry],
      timeline: [...existing.timeline, entry],
    );
    return Result.ok(entry);
  }

  @override
  Future<Result<StaffTimelineEntry, AppFailure>> logCall({
    required String bookingId,
    required String outcome,
    required StaffMeDto? staffMe,
    String? notes,
    int? durationMinutes,
    String? contactPhone,
  }) async {
    if (simulatedOffline) return const Result.err(OfflineFailure());
    if (!_hasPermission(staffMe, PermissionCode.bookingsView)) {
      return const Result.err(ForbiddenFailure());
    }
    final existing = _bookings[bookingId];
    if (existing == null) return const Result.err(NotFoundFailure());
    final detailParts = <String>[
      outcome,
      if (durationMinutes != null) '$durationMinutes min',
      if (notes != null && notes.trim().isNotEmpty) notes.trim(),
    ];
    final entry = StaffTimelineEntry(
      id: 'call-${_seq++}',
      type: BookingEventType.callLogged,
      title: 'Phone call logged',
      actorName: staffMe?.user.name ?? 'Staff',
      note: detailParts.join(' · '),
      occurredAtUtc: _clock.nowUtc(),
      metadata: {
        'outcome': outcome,
        if (durationMinutes != null) 'duration_minutes': durationMinutes,
        if (contactPhone != null) 'contact_phone': contactPhone,
      },
    );
    _bookings[bookingId] = existing.copyWith(
      callLogs: [...existing.callLogs, entry],
      timeline: [...existing.timeline, entry],
    );
    return Result.ok(entry);
  }

  @override
  Future<Result<StaffConsoleBooking, AppFailure>> overrideBooking({
    required String bookingId,
    required String action,
    required String reason,
    required StaffMeDto? staffMe,
  }) async {
    if (simulatedOffline) return const Result.err(OfflineFailure());
    if (!_hasPermission(staffMe, PermissionCode.bookingsOverride)) {
      return const Result.err(
        ForbiddenFailure(
          message: 'Principal override permission is required.',
        ),
      );
    }
    final existing = _bookings[bookingId];
    if (existing == null) return const Result.err(NotFoundFailure());
    final now = _clock.nowUtc();
    final nextStatus = action == 'cancel'
        ? BookingStatus.cancelled
        : BookingStatus.approved;
    final actor = staffMe?.user.name ?? 'Principal';
    final updated = existing.copyWith(
      status: nextStatus,
      version: existing.version + 1,
      decidedByName: actor,
      decidedByRole: 'Principal (Override)',
      decidedAtUtc: now,
      timeline: [
        ...existing.timeline,
        StaffTimelineEntry(
          id: 'ev-ovr-${_seq++}',
          type: action == 'cancel'
              ? BookingEventType.cancelled
              : BookingEventType.approved,
          title: 'Principal override ($action)',
          actorName: actor,
          note: reason,
          occurredAtUtc: now,
        ),
      ],
    );
    _bookings[bookingId] = updated;
    return Result.ok(updated);
  }

  @override
  Future<Result<List<SavedQueueView>, AppFailure>> listSavedViews() async {
    if (simulatedOffline) return const Result.err(OfflineFailure());
    await _ensureSeeded();
    return Result.ok(List<SavedQueueView>.unmodifiable(_savedViews));
  }

  @override
  Future<Result<SavedQueueView, AppFailure>> saveQueueView({
    required String name,
    required QueueFilterState filters,
    String? existingId,
    bool isPinned = false,
  }) async {
    if (simulatedOffline) return const Result.err(OfflineFailure());
    await _ensureSeeded();
    if (existingId != null) {
      final idx = _savedViews.indexWhere((v) => v.id == existingId);
      if (idx >= 0) {
        final updated = _savedViews[idx].copyWith(
          name: name,
          filters: filters,
          isPinned: isPinned,
        );
        _savedViews[idx] = updated;
        return Result.ok(updated);
      }
    }
    final created = SavedQueueView(
      id: 'view-${_seq++}',
      name: name,
      filters: filters,
      isPinned: isPinned,
    );
    _savedViews.add(created);
    return Result.ok(created);
  }

  @override
  Future<Result<void, AppFailure>> deleteSavedView(String viewId) async {
    if (simulatedOffline) return const Result.err(OfflineFailure());
    _savedViews.removeWhere((v) => v.id == viewId);
    return const Result.ok(null);
  }

  @override
  Future<Result<List<StaffCalendarEvent>, AppFailure>> getCalendarEvents({
    required DateTime fromUtc,
    required DateTime toUtc,
    required StaffMeDto? staffMe,
    List<String>? venueIds,
  }) async {
    if (simulatedOffline) return const Result.err(OfflineFailure());
    if (!_hasPermission(staffMe, PermissionCode.bookingsView)) {
      return const Result.err(ForbiddenFailure());
    }
    await _ensureSeeded();

    final events = <StaffCalendarEvent>[];
    for (final b in _bookings.values) {
      if (!_canAccessVenue(staffMe, b.venueId)) continue;
      if (venueIds != null &&
          venueIds.isNotEmpty &&
          !venueIds.contains(b.venueId)) {
        continue;
      }
      if (!b.status.isSlotBlocking && b.status != BookingStatus.completed) {
        continue;
      }
      if (b.endsAtUtc.isBefore(fromUtc) || b.startsAtUtc.isAfter(toUtc)) {
        continue;
      }
      final colorKey = switch (b.status) {
        BookingStatus.confirmed ||
        BookingStatus.completed =>
          CalendarColorKey.confirmed,
        BookingStatus.requested ||
        BookingStatus.underReview ||
        BookingStatus.needsChanges ||
        BookingStatus.approved ||
        BookingStatus.paymentPending =>
          CalendarColorKey.pendingHold,
        _ => CalendarColorKey.pendingHold,
      };
      events.add(
        StaffCalendarEvent(
          id: 'cal-${b.id}',
          kind: CalendarEventKind.booking,
          colorKey: b.renterCategory == RenterCategory.internal
              ? CalendarColorKey.internal
              : colorKey,
          venueId: b.venueId,
          venueName: b.venueName,
          title: b.eventName,
          reference: b.referenceCode,
          status: b.status,
          renterName: b.displayOrganiser,
          needsPrincipal: b.needsPrincipal,
          startsAtUtc: b.startsAtUtc,
          endsAtUtc: b.endsAtUtc,
          bookingId: b.id,
        ),
      );
    }

    for (final blk in _blocks.values) {
      if (!_canAccessVenue(staffMe, blk.venueId)) continue;
      if (venueIds != null &&
          venueIds.isNotEmpty &&
          !venueIds.contains(blk.venueId)) {
        continue;
      }
      if (blk.endsAtUtc.isBefore(fromUtc) || blk.startsAtUtc.isAfter(toUtc)) {
        continue;
      }
      events.add(blk);
    }

    events.sort((a, b) => a.startsAtUtc.compareTo(b.startsAtUtc));
    return Result.ok(events);
  }

  @override
  Future<Result<List<CalendarConflictInfo>, AppFailure>> previewConflicts({
    required String venueId,
    required DateTime startsAtUtc,
    required DateTime endsAtUtc,
    int recurringWeeks = 1,
  }) async {
    await _ensureSeeded();
    final conflicts = <CalendarConflictInfo>[];
    for (var w = 0; w < recurringWeeks; w++) {
      final s = startsAtUtc.add(Duration(days: w * 7));
      final e = endsAtUtc.add(Duration(days: w * 7));
      for (final b in _bookings.values) {
        if (b.venueId != venueId || !b.status.isSlotBlocking) continue;
        if (s.isBefore(b.endsAtUtc) && b.startsAtUtc.isBefore(e)) {
          conflicts.add(
            CalendarConflictInfo(
              bookingId: b.id,
              referenceCode: b.referenceCode,
              renterName: b.displayOrganiser,
              startsAtUtc: b.startsAtUtc,
              endsAtUtc: b.endsAtUtc,
              status: b.status,
              options: const [
                'Offer nearest available date',
                'Full refund if cancelled',
              ],
            ),
          );
        }
      }
    }
    return Result.ok(conflicts);
  }

  @override
  Future<Result<List<StaffCalendarEvent>, AppFailure>> createBlocks({
    required String venueId,
    required DateTime startsAtUtc,
    required DateTime endsAtUtc,
    required BlockReason reason,
    required String title,
    required StaffMeDto? staffMe,
    String? notes,
    int recurringWeeks = 1,
    bool allowConflicts = false,
  }) async {
    if (simulatedOffline) return const Result.err(OfflineFailure());
    if (!_hasPermission(staffMe, PermissionCode.bookingsInternalCreate)) {
      return const Result.err(ForbiddenFailure());
    }
    if (!_canAccessVenue(staffMe, venueId)) {
      return const Result.err(ForbiddenFailure());
    }
    await _ensureSeeded();
    final conflictsRes = await previewConflicts(
      venueId: venueId,
      startsAtUtc: startsAtUtc,
      endsAtUtc: endsAtUtc,
      recurringWeeks: recurringWeeks,
    );
    final conflicts = conflictsRes.getOrNull ?? const [];
    if (conflicts.isNotEmpty && !allowConflicts) {
      return Result.err(
        SlotUnavailableFailure(
          message:
              'Overlaps with ${conflicts.first.referenceCode} (${conflicts.first.renterName}).',
          details: {'conflict_count': conflicts.length},
        ),
      );
    }
    final venue = _venues.firstWhere(
      (v) => v.id == venueId,
      orElse: () => _venues.first,
    );
    final created = <StaffCalendarEvent>[];
    final colorKey = switch (reason) {
      BlockReason.priorityReservation => CalendarColorKey.institutePriority,
      BlockReason.institute => CalendarColorKey.internal,
      _ => CalendarColorKey.maintenance,
    };
    for (var w = 0; w < recurringWeeks; w++) {
      final id = 'blk-${_seq++}';
      final ev = StaffCalendarEvent(
        id: id,
        kind: CalendarEventKind.block,
        colorKey: colorKey,
        venueId: venueId,
        venueName: venue.name,
        title: title,
        startsAtUtc: startsAtUtc.add(Duration(days: w * 7)),
        endsAtUtc: endsAtUtc.add(Duration(days: w * 7)),
        blockReason: reason,
        notes: notes,
        renterName: 'Staff · ${staffMe?.user.name ?? 'Admin'}',
      );
      _blocks[id] = ev;
      created.add(ev);
    }
    _realtimeController.add(
      StaffRealtimeEvent(
        id: 'evt-${_seq++}',
        type: StaffRealtimeEventType.calendarChanged,
        summary: 'Block added on ${venue.name}: $title',
        occurredAtUtc: _clock.nowUtc(),
      ),
    );
    return Result.ok(created);
  }

  @override
  Future<Result<StaffCalendarEvent, AppFailure>> createInternalBooking({
    required String venueId,
    required DateTime startsAtUtc,
    required DateTime endsAtUtc,
    required String title,
    required int attendees,
    required StaffMeDto? staffMe,
    String? notes,
  }) async {
    if (simulatedOffline) return const Result.err(OfflineFailure());
    if (!_hasPermission(staffMe, PermissionCode.bookingsInternalCreate)) {
      return const Result.err(ForbiddenFailure());
    }
    if (!_canAccessVenue(staffMe, venueId)) {
      return const Result.err(ForbiddenFailure());
    }
    await _ensureSeeded();
    final conflictsRes = await previewConflicts(
      venueId: venueId,
      startsAtUtc: startsAtUtc,
      endsAtUtc: endsAtUtc,
    );
    final conflicts = conflictsRes.getOrNull ?? const [];
    if (conflicts.isNotEmpty) {
      return Result.err(
        SlotUnavailableFailure(
          message:
              'This slot overlaps ${conflicts.first.referenceCode} (${conflicts.first.renterName}).',
        ),
      );
    }
    final venue = _venues.firstWhere(
      (v) => v.id == venueId,
      orElse: () => _venues.first,
    );
    final now = _clock.nowUtc();
    final id = 'bk-int-${_seq++}';
    final ref = 'VH-2026-0${500 + _seq}';
    final booking = _buildRichBooking(
      id: id,
      referenceCode: ref,
      venue: venue,
      eventName: title,
      eventType: 'Internal college event',
      purpose: (notes?.trim().isNotEmpty ?? false)
          ? notes!.trim()
          : 'Internal college booking created from the master calendar.',
      layoutLabel: 'Standard campus setup',
      renterId: staffMe?.user.id ?? 'usr-staff',
      renterName: staffMe?.user.name ?? 'Dr. Mahendra Prashanth',
      organisationName: 'SJB Institute of Technology (Internal)',
      renterEmail: staffMe?.user.email ?? 'principal@sjbit.edu.in',
      renterPhone: '+91 80 2861 2445',
      renterCategory: RenterCategory.internal,
      renterVerified: true,
      startsAtUtc: startsAtUtc,
      endsAtUtc: endsAtUtc,
      attendees: attendees,
      totalPayablePaise: 0,
      status: BookingStatus.confirmed,
      needsPrincipal: false,
      escalationReasons: const [],
      createdAtUtc: now,
    );
    _bookings[id] = booking;
    final calEv = StaffCalendarEvent(
      id: 'cal-$id',
      kind: CalendarEventKind.booking,
      colorKey: CalendarColorKey.internal,
      venueId: venue.id,
      venueName: venue.name,
      title: title,
      reference: ref,
      status: BookingStatus.confirmed,
      renterName: booking.displayOrganiser,
      startsAtUtc: startsAtUtc,
      endsAtUtc: endsAtUtc,
      bookingId: id,
    );
    _realtimeController.add(
      StaffRealtimeEvent(
        id: 'evt-${_seq++}',
        type: StaffRealtimeEventType.calendarChanged,
        summary: 'Internal booking $ref on ${venue.name}',
        occurredAtUtc: now,
        bookingId: id,
      ),
    );
    return Result.ok(calEv);
  }

  @override
  Future<Result<void, AppFailure>> deleteBlock({
    required String blockId,
    required StaffMeDto? staffMe,
  }) async {
    if (simulatedOffline) return const Result.err(OfflineFailure());
    if (!_hasPermission(staffMe, PermissionCode.bookingsInternalCreate)) {
      return const Result.err(ForbiddenFailure());
    }
    _blocks.remove(blockId);
    _realtimeController.add(
      StaffRealtimeEvent(
        id: 'evt-${_seq++}',
        type: StaffRealtimeEventType.calendarChanged,
        summary: 'Calendar block removed',
        occurredAtUtc: _clock.nowUtc(),
      ),
    );
    return const Result.ok(null);
  }

  @override
  Future<Result<PriorityReservationOutcome, AppFailure>>
      createPriorityReservation({
    required String venueId,
    required DateTime startsAtUtc,
    required DateTime endsAtUtc,
    required String title,
    required StaffMeDto? staffMe,
    String? notes,
  }) async {
    if (simulatedOffline) return const Result.err(OfflineFailure());
    if (!_hasPermission(staffMe, PermissionCode.priorityReserve)) {
      return const Result.err(
        ForbiddenFailure(
          message: 'Only the Principal can create institute priority reservations.',
        ),
      );
    }
    await _ensureSeeded();
    final affectedRes = await previewConflicts(
      venueId: venueId,
      startsAtUtc: startsAtUtc,
      endsAtUtc: endsAtUtc,
    );
    final affected = affectedRes.getOrNull ?? const [];
    final venue = _venues.firstWhere(
      (v) => v.id == venueId,
      orElse: () => _venues.first,
    );
    final now = _clock.nowUtc();
    final blockId = 'prio-${_seq++}';
    final ev = StaffCalendarEvent(
      id: blockId,
      kind: CalendarEventKind.block,
      colorKey: CalendarColorKey.institutePriority,
      venueId: venueId,
      venueName: venue.name,
      title: title,
      startsAtUtc: startsAtUtc,
      endsAtUtc: endsAtUtc,
      blockReason: BlockReason.priorityReservation,
      notes: notes,
      renterName: 'Principal · Institute Priority',
    );
    _blocks[blockId] = ev;
    final undoToken = 'prio_undo_${_seq++}';
    _priorityUndoSnapshots[undoToken] = [ev];
    _realtimeController.add(
      StaffRealtimeEvent(
        id: 'evt-${_seq++}',
        type: StaffRealtimeEventType.calendarChanged,
        summary: 'Institute priority reserved on ${venue.name}',
        occurredAtUtc: now,
      ),
    );
    return Result.ok(
      PriorityReservationOutcome(
        blockId: blockId,
        event: ev,
        affectedBookings: affected,
        undoToken: undoToken,
        undoExpiresAtUtc: now.add(const Duration(seconds: 30)),
      ),
    );
  }

  @override
  Future<Result<void, AppFailure>> undoPriorityReservation({
    required String blockId,
    required String undoToken,
    required StaffMeDto? staffMe,
  }) async {
    if (simulatedOffline) return const Result.err(OfflineFailure());
    if (!_hasPermission(staffMe, PermissionCode.priorityReserve)) {
      return const Result.err(ForbiddenFailure());
    }
    _priorityUndoSnapshots.remove(undoToken);
    _blocks.remove(blockId);
    _realtimeController.add(
      StaffRealtimeEvent(
        id: 'evt-${_seq++}',
        type: StaffRealtimeEventType.calendarChanged,
        summary: 'Priority reservation undone',
        occurredAtUtc: _clock.nowUtc(),
      ),
    );
    return const Result.ok(null);
  }

  @override
  Future<Result<PassVerificationOutcome, AppFailure>> verifyPass(
    String token, {
    required StaffMeDto? staffMe,
  }) async {
    if (simulatedOffline) return const Result.err(OfflineFailure());
    if (!_hasPermission(staffMe, PermissionCode.bookingsView) &&
        !_hasPermission(staffMe, PermissionCode.venuesView)) {
      return const Result.err(ForbiddenFailure());
    }
    await _ensureSeeded();
    final clean = token.trim();
    if (clean.isEmpty) {
      return const Result.ok(
        PassVerificationOutcome(
          valid: false,
          message: 'Enter or scan a pass code to verify.',
        ),
      );
    }
    for (final b in _bookings.values) {
      if (clean == b.referenceCode ||
          clean.contains(b.referenceCode) ||
          clean.contains(b.id)) {
        if (b.status != BookingStatus.confirmed &&
            b.status != BookingStatus.completed) {
          return Result.ok(
            PassVerificationOutcome(
              valid: false,
              message:
                  'Booking ${b.referenceCode} is ${b.status.wireValue}, not confirmed for entry.',
              bookingId: b.id,
              referenceCode: b.referenceCode,
              venueName: b.venueName,
              renterName: b.displayOrganiser,
            ),
          );
        }
        return Result.ok(
          PassVerificationOutcome(
            valid: true,
            message: 'Valid entry pass for ${b.venueName}.',
            bookingId: b.id,
            referenceCode: b.referenceCode,
            venueName: b.venueName,
            renterName: b.displayOrganiser,
            startsAtUtc: b.startsAtUtc,
            endsAtUtc: b.endsAtUtc,
            attendees: b.attendees,
          ),
        );
      }
    }
    return const Result.ok(
      PassVerificationOutcome(
        valid: false,
        message: 'Pass token could not be verified or has expired.',
      ),
    );
  }

  @override
  Future<Result<List<StaffNotificationItem>, AppFailure>>
      listNotifications() async {
    if (simulatedOffline) return const Result.err(OfflineFailure());
    await _ensureSeeded();
    return Result.ok(List<StaffNotificationItem>.unmodifiable(_notifications));
  }

  @override
  Future<Result<void, AppFailure>> markNotificationRead(String id) async {
    final idx = _notifications.indexWhere((n) => n.id == id);
    if (idx >= 0) {
      _notifications[idx] = _notifications[idx].copyWith(isRead: true);
    }
    return const Result.ok(null);
  }

  @override
  Future<Result<void, AppFailure>> markAllNotificationsRead() async {
    for (var i = 0; i < _notifications.length; i++) {
      _notifications[i] = _notifications[i].copyWith(isRead: true);
    }
    return const Result.ok(null);
  }

  @override
  Future<Result<void, AppFailure>> registerPushDevice(String token) async {
    if (simulatedOffline) return const Result.err(OfflineFailure());
    return const Result.ok(null);
  }

  @override
  Future<Result<List<StaffPaymentRecord>, AppFailure>> listPayments({
    required StaffMeDto? staffMe,
  }) async {
    if (simulatedOffline) return const Result.err(OfflineFailure());
    if (!_hasPermission(staffMe, PermissionCode.paymentsView)) {
      return const Result.err(
        ForbiddenFailure(
          message:
              'Payments view requires Finance or Administration permission.',
        ),
      );
    }
    await _ensureSeeded();
    return Result.ok(List<StaffPaymentRecord>.unmodifiable(_payments));
  }

  @override
  Future<Result<List<StaffDepositRecord>, AppFailure>> listDeposits({
    required StaffMeDto? staffMe,
  }) async {
    if (simulatedOffline) return const Result.err(OfflineFailure());
    if (!_hasPermission(staffMe, PermissionCode.paymentsView) &&
        !_hasPermission(staffMe, PermissionCode.depositsRelease)) {
      return const Result.err(
        ForbiddenFailure(
          message:
              'Deposit records require Finance or Administration permission.',
        ),
      );
    }
    await _ensureSeeded();
    return Result.ok(List<StaffDepositRecord>.unmodifiable(_deposits));
  }

  @override
  Future<Result<List<StaffInvoiceRecord>, AppFailure>> listInvoices({
    required StaffMeDto? staffMe,
  }) async {
    if (simulatedOffline) return const Result.err(OfflineFailure());
    if (!_hasPermission(staffMe, PermissionCode.invoicesView) &&
        !_hasPermission(staffMe, PermissionCode.paymentsView)) {
      return const Result.err(
        ForbiddenFailure(
          message:
              'Invoices require Finance or Administration permission.',
        ),
      );
    }
    await _ensureSeeded();
    return Result.ok(List<StaffInvoiceRecord>.unmodifiable(_invoices));
  }

  @override
  Future<Result<StaffReconciliationSummary, AppFailure>> getReconciliation(
    DateTime dateIst, {
    required StaffMeDto? staffMe,
  }) async {
    if (simulatedOffline) return const Result.err(OfflineFailure());
    if (!_hasPermission(staffMe, PermissionCode.paymentsView)) {
      return const Result.err(ForbiddenFailure());
    }
    await _ensureSeeded();
    return Result.ok(
      StaffReconciliationSummary(
        dateIst: dateIst,
        totalRecords: _payments.length,
        matchedCount: _payments.length,
        mismatchCount: 0,
        totalCapturedPaise: _payments
            .where((p) => p.status == PaymentStatus.captured)
            .fold(0, (sum, p) => sum + p.amountPaise),
      ),
    );
  }

  @override
  Future<Result<void, AppFailure>> requestEmailTwoFactorCode(
    String tempToken,
  ) async {
    if (simulatedOffline) return const Result.err(OfflineFailure());
    return const Result.ok(null);
  }

  @override
  Future<Result<void, AppFailure>> requestPasswordReset(String email) async {
    if (simulatedOffline) return const Result.err(OfflineFailure());
    if (Validators.email(email) != null) {
      return const Result.err(
        ValidationFailure(message: 'Enter a valid official staff email address.'),
      );
    }
    return const Result.ok(null);
  }

  @override
  Future<Result<void, AppFailure>> confirmPasswordReset({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    if (simulatedOffline) return const Result.err(OfflineFailure());
    if (code != '000000' && code != '123456') {
      return const Result.err(
        OtpFailure(
          code: ErrorCode.otpInvalid,
          message: 'Reset code does not match. Use 000000 in local dev mode.',
        ),
      );
    }
    final pwdErr = Validators.passwordStrength(newPassword);
    if (pwdErr != null) {
      return Result.err(ValidationFailure(message: pwdErr));
    }
    return const Result.ok(null);
  }

  @override
  Future<Result<String, AppFailure>> enrollTotp() async {
    if (simulatedOffline) return const Result.err(OfflineFailure());
    return const Result.ok('otpauth://totp/SJBVenueHub:staff?secret=JBSWY3DPEHPK3PXP');
  }

  @override
  Future<Result<void, AppFailure>> confirmTotp(String code) async {
    if (simulatedOffline) return const Result.err(OfflineFailure());
    if (code.trim().length != 6) {
      return const Result.err(
        OtpFailure(
          code: ErrorCode.otpInvalid,
          message: 'Enter the 6-digit code from your authenticator app.',
        ),
      );
    }
    return const Result.ok(null);
  }

  @override
  Future<Result<StaffBookingDocument, AppFailure>> verifyDocument({
    required String bookingId,
    required String documentId,
    required bool verified,
    required StaffMeDto? staffMe,
    String? note,
  }) async {
    if (simulatedOffline) return const Result.err(OfflineFailure());
    if (!_hasPermission(staffMe, PermissionCode.bookingsApprove) &&
        !_hasPermission(staffMe, PermissionCode.usersManage)) {
      return const Result.err(ForbiddenFailure());
    }
    await _ensureSeeded();
    final existing = _bookings[bookingId];
    if (existing != null) {
      StaffBookingDocument? matched;
      final nextDocs = <StaffBookingDocument>[];
      for (final d in existing.documents) {
        if (d.id == documentId) {
          matched = StaffBookingDocument(
            id: d.id,
            kind: d.kind,
            filename: d.filename,
            mime: d.mime,
            sizeBytes: d.sizeBytes,
            status: verified ? DocumentStatus.verified : DocumentStatus.rejected,
            previewUrl: d.previewUrl,
            summaryNote: (note?.trim().isNotEmpty ?? false)
                ? note!.trim()
                : d.summaryNote,
          );
          nextDocs.add(matched);
        } else {
          nextDocs.add(d);
        }
      }
      if (matched != null) {
        _bookings[bookingId] = existing.copyWith(documents: nextDocs);
        return Result.ok(matched);
      }
    }
    return Result.ok(
      StaffBookingDocument(
        id: documentId,
        kind: DocumentKind.other,
        filename: 'document.pdf',
        mime: 'application/pdf',
        sizeBytes: 1024,
        status: verified ? DocumentStatus.verified : DocumentStatus.rejected,
        previewUrl: '',
        summaryNote: note,
      ),
    );
  }

  @override
  Future<Result<Uint8List, AppFailure>> downloadDocumentBytes({
    required String documentId,
    required StaffMeDto? staffMe,
    String? fallbackUrl,
  }) async {
    if (simulatedOffline) return const Result.err(OfflineFailure());
    return Result.ok(
      Uint8List.fromList(
        '%PDF-1.4\n% SJB Venue Hub Document ($documentId)\n'.codeUnits,
      ),
    );
  }

  @override
  Future<Result<void, AppFailure>> refundPayment({
    required String paymentId,
    required int amountPaise,
    required String reason,
    required StaffMeDto? staffMe,
  }) async {
    if (simulatedOffline) return const Result.err(OfflineFailure());
    if (!_hasPermission(staffMe, PermissionCode.paymentsRefund)) {
      return const Result.err(ForbiddenFailure());
    }
    if (reason.trim().length < 3 || amountPaise <= 0) {
      return const Result.err(
        ValidationFailure(message: 'Enter a valid refund amount and reason.'),
      );
    }
    await _ensureSeeded();
    final idx = _payments.indexWhere((p) => p.id == paymentId);
    if (idx >= 0) {
      final p = _payments[idx];
      _payments[idx] = StaffPaymentRecord(
        id: p.id,
        bookingId: p.bookingId,
        bookingReference: p.bookingReference,
        venueName: p.venueName,
        renterName: p.renterName,
        amountPaise: p.amountPaise,
        status: PaymentStatus.refunded,
        method: p.method,
        createdAtUtc: p.createdAtUtc,
        capturedAtUtc: p.capturedAtUtc,
        providerOrderId: p.providerOrderId,
      );
    }
    return const Result.ok(null);
  }

  @override
  Future<Result<void, AppFailure>> releaseDeposit({
    required String depositId,
    required int deductionPaise,
    required StaffMeDto? staffMe,
    String? notes,
  }) async {
    if (simulatedOffline) return const Result.err(OfflineFailure());
    if (!_hasPermission(staffMe, PermissionCode.depositsRelease)) {
      return const Result.err(ForbiddenFailure());
    }
    await _ensureSeeded();
    final idx = _deposits.indexWhere((d) => d.id == depositId);
    if (idx >= 0) {
      final d = _deposits[idx];
      final released = (d.amountPaise - deductionPaise).clamp(0, d.amountPaise);
      _deposits[idx] = StaffDepositRecord(
        id: d.id,
        bookingId: d.bookingId,
        bookingReference: d.bookingReference,
        venueName: d.venueName,
        renterName: d.renterName,
        amountPaise: d.amountPaise,
        status: DepositStatus.released,
        eventEndsAtUtc: d.eventEndsAtUtc,
        eligibleAtUtc: d.eligibleAtUtc,
        isDue: false,
        releasedAmountPaise: released,
      );
    }
    return const Result.ok(null);
  }

  @override
  Future<Result<void, AppFailure>> reissueInvoice({
    required String invoiceId,
    required String reason,
    required StaffMeDto? staffMe,
  }) async {
    if (simulatedOffline) return const Result.err(OfflineFailure());
    if (!_hasPermission(staffMe, PermissionCode.invoicesReissue)) {
      return const Result.err(ForbiddenFailure());
    }
    if (reason.trim().length < 5) {
      return const Result.err(
        ValidationFailure(message: 'Provide a reason for invoice reissue.'),
      );
    }
    return const Result.ok(null);
  }

  @override
  Future<Result<Uint8List, AppFailure>> downloadInvoicePdfBytes({
    required String invoiceId,
    required StaffMeDto? staffMe,
  }) async {
    if (simulatedOffline) return const Result.err(OfflineFailure());
    await _ensureSeeded();
    return Result.ok(
      Uint8List.fromList(
        '%PDF-1.4\n% SJB Institute of Technology Tax Invoice ($invoiceId)\n'
            .codeUnits,
      ),
    );
  }
}
