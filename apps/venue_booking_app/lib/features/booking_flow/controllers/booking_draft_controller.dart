import 'dart:async';

import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';
import 'package:venue_booking_app/core/cms_text_utils.dart';
import 'package:venue_booking_app/features/booking_flow/data/booking_flow_service.dart';
import 'package:venue_booking_app/features/booking_flow/models/booking_draft.dart';
import 'package:venue_booking_app/features/explore/presentation/explore_providers.dart';
import 'package:venue_booking_app/features/notifications/notifications.dart';

const String kBookingDraftStorageKey = 'sjb.booking_draft.v1';

String bookingDraftStorageKeyForUser(String? userId) =>
    renterCacheKey(kBookingDraftStorageKey, userId);

@immutable
class BookingDraftState {
  const BookingDraftState({
    this.draft,
    this.venue,
    this.settings,
    this.contactInfo,
    this.availabilityByDate = const <DateTime, DayAvailabilityDto>{},
    this.quote,
    this.isLoading = false,
    this.isQuoting = false,
    this.isHolding = false,
    this.isSubmitting = false,
    this.isRequestingCallback = false,
    this.submittedBooking,
    this.slotAlternatives = const <SlotAlternativeDto>[],
    this.priceChangedMessage,
    this.error,
    this.loadFailure,
    this.offlineMode = false,
  });

  final BookingDraft? draft;
  final VenueDetailDto? venue;
  final PublicSettingsDto? settings;
  final ContactInfoDto? contactInfo;
  final Map<DateTime, DayAvailabilityDto> availabilityByDate;
  final PriceQuoteDto? quote;
  final bool isLoading;
  final bool isQuoting;
  final bool isHolding;
  final bool isSubmitting;
  final bool isRequestingCallback;
  final BookingDetailDto? submittedBooking;
  final List<SlotAlternativeDto> slotAlternatives;
  final String? priceChangedMessage;
  final AppFailure? error;
  final AppFailure? loadFailure;
  final bool offlineMode;

  int get advanceWindowDays => settings?.advanceWindowDays ?? 30;
  int get minLeadHours {
    final globalLead = settings?.minLeadHours ?? 24;
    final venueLead = venue?.minLeadHours;
    if (venueLead == null) return globalLead;
    return venueLead > globalLead ? venueLead : globalLead;
  }
  int get maxDurationHours => settings?.maxDurationHours ?? 72;
  int get holdMinutes => settings?.holdMinutes ?? 15;

  BookingDraftState copyWith({
    BookingDraft? draft,
    bool clearDraft = false,
    VenueDetailDto? venue,
    PublicSettingsDto? settings,
    ContactInfoDto? contactInfo,
    Map<DateTime, DayAvailabilityDto>? availabilityByDate,
    PriceQuoteDto? quote,
    bool clearQuote = false,
    bool? isLoading,
    bool? isQuoting,
    bool? isHolding,
    bool? isSubmitting,
    bool? isRequestingCallback,
    BookingDetailDto? submittedBooking,
    bool clearSubmitted = false,
    List<SlotAlternativeDto>? slotAlternatives,
    String? priceChangedMessage,
    bool clearPriceChanged = false,
    AppFailure? error,
    bool clearError = false,
    AppFailure? loadFailure,
    bool clearLoadFailure = false,
    bool? offlineMode,
  }) {
    return BookingDraftState(
      draft: clearDraft ? null : (draft ?? this.draft),
      venue: venue ?? this.venue,
      settings: settings ?? this.settings,
      contactInfo: contactInfo ?? this.contactInfo,
      availabilityByDate: availabilityByDate ?? this.availabilityByDate,
      quote: clearQuote ? null : (quote ?? this.quote),
      isLoading: isLoading ?? this.isLoading,
      isQuoting: isQuoting ?? this.isQuoting,
      isHolding: isHolding ?? this.isHolding,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      isRequestingCallback: isRequestingCallback ?? this.isRequestingCallback,
      submittedBooking: clearSubmitted
          ? null
          : (submittedBooking ?? this.submittedBooking),
      slotAlternatives: slotAlternatives ?? this.slotAlternatives,
      priceChangedMessage: clearPriceChanged
          ? null
          : (priceChangedMessage ?? this.priceChangedMessage),
      error: clearError ? null : (error ?? this.error),
      loadFailure: clearLoadFailure ? null : (loadFailure ?? this.loadFailure),
      offlineMode: offlineMode ?? this.offlineMode,
    );
  }
}

final bookingDraftControllerProvider =
    NotifierProvider<BookingDraftController, BookingDraftState>(
  BookingDraftController.new,
);

/// Manages persistent booking draft state, availability window validation,
/// debounced live quotes, instant holds, and idempotent booking submission.
class BookingDraftController extends Notifier<BookingDraftState> {
  Timer? _quoteTimer;

  BookingFlowService get _service => ref.read(bookingFlowServiceProvider);

  SharedPreferences? _tryPrefs() {
    try {
      return ref.read(sharedPreferencesProvider);
    } catch (_) {
      return null;
    }
  }

  @override
  BookingDraftState build() {
    ref.onDispose(() => _quoteTimer?.cancel());
    ref.listen<AuthState>(authControllerProvider, (prev, next) {
      final prevId = prev?.user?.id;
      final nextId = next.user?.id;
      if (prevId == nextId) return;

      if (prevId != null && !next.isSignedIn) {
        unawaited(clearPersistedDraft(userId: prevId));
        state = const BookingDraftState();
        return;
      }
      if (prevId != null && nextId != null && prevId != nextId) {
        final savedRaw =
            _tryPrefs()?.getString(bookingDraftStorageKeyForUser(nextId));
        state = BookingDraftState(draft: BookingDraft.tryDecode(savedRaw));
        return;
      }
      if (prevId == null && nextId != null && state.draft != null) {
        unawaited(_persistDraft(state.draft, userId: nextId));
      }
    });

    final auth = ref.read(authControllerProvider);
    final key = bookingDraftStorageKeyForUser(auth.user?.id);
    final savedRaw = _tryPrefs()?.getString(key);
    final restored = BookingDraft.tryDecode(savedRaw);
    return BookingDraftState(draft: restored);
  }

  String get _activeStorageKey =>
      bookingDraftStorageKeyForUser(ref.read(authControllerProvider).user?.id);

  Future<void> _persistDraft(BookingDraft? draft, {String? userId}) async {
    final prefs = _tryPrefs();
    if (prefs == null) return;
    final key = userId != null
        ? bookingDraftStorageKeyForUser(userId)
        : _activeStorageKey;
    if (draft == null) {
      await prefs.remove(key);
    } else {
      await prefs.setString(key, draft.encode());
    }
  }

  Future<void> clearPersistedDraft({String? userId}) async {
    await _persistDraft(null, userId: userId);
    if (userId == null || userId == ref.read(authControllerProvider).user?.id) {
      state = const BookingDraftState();
    }
  }

  void _updateDraft(BookingDraft next, {bool requote = false}) {
    state = state.copyWith(
      draft: next,
      clearError: true,
      slotAlternatives: const <SlotAlternativeDto>[],
      clearPriceChanged: true,
    );
    unawaited(_persistDraft(next));
    if (requote) {
      _scheduleQuote();
    }
  }

  /// Hydrates venue, public settings, availability, and contact info for [slug].
  /// Preserves any existing persisted draft for the same venue unless [prefill] or [forceReset] is supplied.
  Future<void> initializeForSlug(
    String slug, {
    BookingPrefillData? prefill,
    bool forceReset = false,
  }) async {
    state = state.copyWith(
      isLoading: true,
      clearLoadFailure: true,
      clearError: true,
      clearSubmitted: true,
    );

    final venueRes = await _service.loadVenueBySlug(slug);
    final settingsRes = await _service.loadPublicSettings();
    final contactRes = await _service.fetchContactInfo();

    final venue = venueRes.getOrNull;
    if (venue == null) {
      state = state.copyWith(
        isLoading: false,
        loadFailure: venueRes.errorOrNull ??
            const NotFoundFailure(message: 'Venue not found.'),
      );
      return;
    }

    final settings = settingsRes.getOrNull ??
        const PublicSettingsDto(
          institutionName: 'SJB Institute of Technology',
          advanceWindowDays: 30,
          minLeadHours: 24,
          maxDurationHours: 72,
          holdMinutes: 15,
          paymentDeadlineHours: 24,
          contactPhone: '+91 80 2861 2445',
          contactEmail: 'venues@sjbit.edu.in',
          aiCustomiserEnabled: true,
          instantBookingEnabled: true,
          maintenanceMode: false,
        );

    final existing = state.draft;
    final effectiveLeadHours =
        (venue.minLeadHours ?? 0) > settings.minLeadHours
            ? venue.minLeadHours!
            : settings.minLeadHours;
    final minLeadDays = effectiveLeadHours > 0
        ? (effectiveLeadHours / 24).ceil()
        : 0;
    final defaultLeadDays = minLeadDays > 2 ? minLeadDays : 2;
    final defaultIstDate = toIstWallClock(DateTime.now().toUtc())
        .add(Duration(days: defaultLeadDays));
    final adjustedIst = defaultIstDate.weekday == DateTime.sunday
        ? defaultIstDate.add(const Duration(days: 1))
        : defaultIstDate;

    final user = ref.read(authControllerProvider).user;
    final shouldReuse = !forceReset &&
        prefill == null &&
        existing != null &&
        existing.venueSlug == venue.summary.slug;

    final nextDraft = shouldReuse
        ? existing
        : BookingDraft.fromVenue(
            venue,
            defaultIstDate: adjustedIst,
            prefill: prefill,
            user: user,
          );

    state = state.copyWith(
      venue: venue,
      settings: settings,
      contactInfo: contactRes.getOrNull,
      draft: nextDraft,
      isLoading: false,
      offlineMode: venueRes.errorOrNull is NetworkFailure,
    );
    await _persistDraft(nextDraft);
    await Future.wait([
      refreshAvailability(),
      refreshQuote(),
    ]);
  }

  /// Loads an existing `needs_changes` booking into the draft for editing & resubmission.
  Future<void> loadForEdit(BookingDetailDto detail) async {
    state = state.copyWith(
      isLoading: true,
      clearLoadFailure: true,
      clearError: true,
      clearSubmitted: true,
    );
    final venueRes = await _service.loadVenueBySlug(detail.summary.venueId);
    final venue = venueRes.getOrNull;
    if (venue == null) {
      state = state.copyWith(
        isLoading: false,
        loadFailure: venueRes.errorOrNull ??
            const NotFoundFailure(message: 'Unable to load venue for edit.'),
      );
      return;
    }

    final settingsRes = await _service.loadPublicSettings();
    final contactRes = await _service.fetchContactInfo();
    final istStart = toIstWallClock(detail.summary.startsAtUtc);
    final istEnd = toIstWallClock(detail.summary.endsAtUtc);
    final user = ref.read(authControllerProvider).user;

    final draft = BookingDraft(
      venueId: venue.summary.id,
      venueSlug: venue.summary.slug,
      venueName: venue.summary.name,
      campusLocation: venue.summary.campusLocation,
      venueCapacity: venue.summary.capacity,
      bookingMode: venue.summary.bookingMode,
      hourlyRatePaise: venue.summary.hourlyRatePaise,
      halfDayRatePaise: venue.summary.halfDayRatePaise,
      fullDayRatePaise: venue.summary.fullDayRatePaise,
      cleaningFeePaise: venue.cleaningFeePaise,
      weekendSurchargePercent: venue.weekendSurchargePercent,
      needsPrincipalAlways: venue.needsPrincipalAlways,
      selectedDateIso: BookingDraft.formatIsoDate(istStart),
      startHour: (istStart.hour + istStart.minute / 60.0).clamp(8.0, 19.0),
      endHour: (istEnd.hour + istEnd.minute / 60.0).clamp(9.0, 20.0),
      eventName: detail.summary.eventName,
      attendees: detail.summary.attendees,
      purpose: detail.purpose,
      billingName: detail.summary.organisationName.isNotEmpty
          ? detail.summary.organisationName
          : (user?.name ?? ''),
      billingGstin: user?.gstin ?? '',
      billingStateCode:
          user?.billingStateCode ?? IndianBillingState.instituteStateCode,
      acceptedTerms: true,
      acceptedCancellationPolicy: true,
      editingBookingId: detail.summary.id,
      expectedVersion: 1,
      currentStep: 2,
    );

    state = state.copyWith(
      venue: venue,
      settings: settingsRes.getOrNull,
      contactInfo: contactRes.getOrNull,
      draft: draft,
      quote: detail.quote,
      isLoading: false,
    );
    await _persistDraft(draft);
    await refreshAvailability();
  }

  Future<void> refreshAvailability() async {
    final draft = state.draft;
    if (draft == null) return;
    final fromUtc = DateTime.now().toUtc();
    final toUtc = fromUtc.add(Duration(days: state.advanceWindowDays + 14));
    final res = await _service.loadMonthAvailability(
      venueId: draft.venueId,
      fromUtc: fromUtc,
      toUtc: toUtc,
    );
    res.fold(
      ok: (days) {
        final map = <DateTime, DayAvailabilityDto>{};
        for (final d in days) {
          final key = DateTime(d.date.year, d.date.month, d.date.day);
          map[key] = d;
        }
        state = state.copyWith(availabilityByDate: map);
      },
      err: (_) {},
    );
  }

  void _scheduleQuote() {
    _quoteTimer?.cancel();
    _quoteTimer = Timer(AppMotion.standard.slow, () {
      unawaited(refreshQuote());
    });
  }

  Future<void> refreshQuote() async {
    final draft = state.draft;
    if (draft == null || !draft.isSlotValid) return;
    state = state.copyWith(isQuoting: true);

    final user = ref.read(authControllerProvider).user;
    final category = user?.renterType == RenterType.externalIndividual
        ? RenterCategory.externalIndividual
        : RenterCategory.externalOrganisation;

    final res = await _service.quoteDraft(draft, category: category);
    res.fold(
      ok: (q) => state = state.copyWith(quote: q, isQuoting: false),
      err: (failure) => state = state.copyWith(
        isQuoting: false,
        error: failure,
      ),
    );
  }

  void setStep(int step) {
    final draft = state.draft;
    if (draft == null) return;
    _updateDraft(draft.copyWith(currentStep: step.clamp(0, 3)));
  }

  void setSlotMode(BookingSlotMode mode) {
    final draft = state.draft;
    if (draft == null) return;
    _updateDraft(
      draft.copyWith(
        slotMode: mode,
        clearRangeEnd: mode == BookingSlotMode.hourly,
        clearHold: true,
        clearIdempotencyKey: true,
      ),
      requote: true,
    );
  }

  void selectDate(DateTime date) {
    final draft = state.draft;
    if (draft == null) return;
    final iso = BookingDraft.formatIsoDate(date);
    if (draft.slotMode == BookingSlotMode.daily) {
      final currentStart = draft.selectedDateLocal;
      final selectedUtcDay = DateTime.utc(date.year, date.month, date.day);
      final hasSingleDay = draft.rangeEndDateIso == null ||
          draft.rangeEndDateIso == draft.selectedDateIso;
      if (hasSingleDay && !selectedUtcDay.isBefore(currentStart)) {
        final days = selectedUtcDay.difference(currentStart).inDays + 1;
        final maxDays = (state.maxDurationHours / 24).ceil().clamp(1, 7);
        if (days <= maxDays) {
          _updateDraft(
            draft.copyWith(
              rangeEndDateIso: iso,
              clearHold: true,
              clearIdempotencyKey: true,
            ),
            requote: true,
          );
          return;
        }
      }
      _updateDraft(
        draft.copyWith(
          selectedDateIso: iso,
          rangeEndDateIso: iso,
          clearHold: true,
          clearIdempotencyKey: true,
        ),
        requote: true,
      );
      return;
    }

    _updateDraft(
      draft.copyWith(
        selectedDateIso: iso,
        clearRangeEnd: true,
        clearHold: true,
        clearIdempotencyKey: true,
      ),
      requote: true,
    );
  }

  void setTimeRange(double startHour, double endHour) {
    final draft = state.draft;
    if (draft == null) return;
    _updateDraft(
      draft.copyWith(
        startHour: startHour,
        endHour: endHour,
        clearHold: true,
        clearIdempotencyKey: true,
      ),
      requote: true,
    );
  }

  void setLayout(SeatingLayout layout) {
    final draft = state.draft;
    if (draft == null) return;
    _updateDraft(draft.copyWith(layout: layout));
  }

  void setAddonQuantity(String addonId, int quantity) {
    final draft = state.draft;
    if (draft == null) return;
    final nextMap = Map<String, int>.from(draft.addonQuantities);
    if (quantity <= 0) {
      nextMap.remove(addonId);
    } else {
      nextMap[addonId] = quantity;
    }
    _updateDraft(
      draft.copyWith(
        addonQuantities: nextMap,
        clearIdempotencyKey: true,
      ),
      requote: true,
    );
  }

  void updateDetails({
    String? eventName,
    BookingEventKind? eventType,
    int? attendees,
    String? purpose,
    String? organiserNotes,
    String? billingName,
    String? billingGstin,
    String? billingStateCode,
    bool? acceptedTerms,
    bool? acceptedCancellationPolicy,
  }) {
    final draft = state.draft;
    if (draft == null) return;
    _updateDraft(
      draft.copyWith(
        eventName: eventName,
        eventType: eventType,
        attendees: attendees,
        purpose: purpose,
        organiserNotes: organiserNotes,
        billingName: billingName,
        billingGstin: billingGstin,
        billingStateCode: billingStateCode,
        acceptedTerms: acceptedTerms,
        acceptedCancellationPolicy: acceptedCancellationPolicy,
      ),
    );
  }

  Future<void> uploadDocument({
    required DocumentKind kind,
    required String fileName,
    required String contentType,
    required Uint8List bytes,
  }) async {
    final draft = state.draft;
    if (draft == null) return;
    final tempId = 'uploading-${DateTime.now().toUtc().millisecondsSinceEpoch}';
    final placeholder = DraftDocumentItem(
      id: tempId,
      kind: kind,
      fileName: fileName,
      contentType: contentType,
      byteSize: bytes.length,
      progress: 0.1,
      previewBytes: contentType.startsWith('image/') ? bytes : null,
    );
    final withoutSameKind =
        draft.documents.where((d) => d.kind != kind).toList()..add(placeholder);
    _updateDraft(draft.copyWith(documents: withoutSameKind));

    final res = await _service.uploadPrivateDocument(
      kind: kind,
      fileName: fileName,
      contentType: contentType,
      bytes: bytes,
      onProgress: (p) {
        final current = state.draft;
        if (current == null) return;
        final updated = current.documents
            .map((d) => d.id == tempId ? d.copyWith(progress: p) : d)
            .toList();
        state = state.copyWith(draft: current.copyWith(documents: updated));
      },
    );

    final latest = state.draft;
    if (latest == null) return;
    res.fold(
      ok: (uploaded) {
        final updated = latest.documents
            .map((d) => d.id == tempId ? uploaded : d)
            .toList();
        _updateDraft(latest.copyWith(documents: updated));
      },
      err: (failure) {
        final updated = latest.documents
            .map(
              (d) => d.id == tempId
                  ? d.copyWith(progress: 1, errorMessage: failure.message)
                  : d,
            )
            .toList();
        _updateDraft(latest.copyWith(documents: updated));
      },
    );
  }

  void removeDocument(String docId) {
    final draft = state.draft;
    if (draft == null) return;
    final next = draft.documents.where((d) => d.id != docId).toList();
    _updateDraft(draft.copyWith(documents: next));
  }

  void selectMeetingSlot(MeetingSlotOption slot) {
    final draft = state.draft;
    if (draft == null) return;
    final template = state.contactInfo?.meetingLinkTemplate ??
        'https://meet.sjbit.edu.in/atrium-desk/{slot_id}';
    final link = template.replaceAll('{slot_id}', slot.id);
    _updateDraft(
      draft.copyWith(
        selectedMeetingSlotId: slot.id,
        selectedMeetingSlotLabel: slot.label,
        meetingLink: link,
      ),
    );
  }

  Future<bool> submitCallbackRequest({
    required String name,
    required String phone,
    String? notes,
  }) async {
    final draft = state.draft;
    if (draft == null) return false;
    state = state.copyWith(isRequestingCallback: true, clearError: true);
    final res = await _service.requestCallback(
      name: name,
      phone: phone,
      preferredSlot: draft.selectedMeetingSlotLabel,
      notes: notes,
    );
    return res.fold(
      ok: (_) {
        state = state.copyWith(isRequestingCallback: false);
        _updateDraft(draft.copyWith(callbackRequested: true));
        return true;
      },
      err: (failure) {
        state = state.copyWith(isRequestingCallback: false, error: failure);
        return false;
      },
    );
  }

  Future<bool> createInstantHold() async {
    final draft = state.draft;
    if (draft == null || !draft.isInstantBooking) return false;
    state = state.copyWith(isHolding: true, clearError: true);
    final res = await _service.createInstantHold(
      venueId: draft.venueId,
      startsAtUtc: draft.startsAtUtc,
      endsAtUtc: draft.endsAtUtc,
      holdMinutes: state.holdMinutes,
    );
    return res.fold(
      ok: (hold) {
        state = state.copyWith(isHolding: false);
        _updateDraft(
          draft.copyWith(
            holdId: hold.holdId,
            holdExpiresAtIso: hold.expiresAtUtc.toIso8601String(),
          ),
        );
        return true;
      },
      err: (failure) {
        state = state.copyWith(isHolding: false, error: failure);
        return false;
      },
    );
  }

  Future<void> applyAlternativeSlot(SlotAlternativeDto alt) async {
    final draft = state.draft;
    if (draft == null) return;
    final istStart = toIstWallClock(alt.startsAtUtc);
    final istEnd = toIstWallClock(alt.endsAtUtc);
    final next = draft.copyWith(
      selectedDateIso: BookingDraft.formatIsoDate(istStart),
      startHour: (istStart.hour + istStart.minute / 60.0).clamp(8.0, 19.0),
      endHour: (istEnd.hour + istEnd.minute / 60.0).clamp(9.0, 20.0),
      clearHold: true,
      clearIdempotencyKey: true,
    );
    _updateDraft(next);
    await refreshQuote();
  }

  /// Explains why a calendar date is disabled on tap ("Beyond the 30-day booking window", etc.).
  String? disabledDateReason(DateTime day) {
    final nowIst = toIstWallClock(DateTime.now().toUtc());
    final today = DateTime(nowIst.year, nowIst.month, nowIst.day);
    final target = DateTime(day.year, day.month, day.day);
    final minDate = today.add(
      Duration(hours: state.minLeadHours) > Duration.zero
          ? Duration(days: (state.minLeadHours / 24).ceil())
          : Duration.zero,
    );
    final maxDate = today.add(Duration(days: state.advanceWindowDays));

    if (target.isBefore(today)) {
      return 'Past dates cannot be booked.';
    }
    if (target.isBefore(minDate)) {
      final leadHours = state.minLeadHours;
      if (leadHours >= 24 && leadHours % 24 == 0) {
        final days = leadHours ~/ 24;
        return 'Must be booked at least $days days in advance.';
      }
      return 'Requires at least $leadHours hours advance notice.';
    }
    if (target.isAfter(maxDate)) {
      return 'Beyond the ${state.advanceWindowDays}-day booking window.';
    }
    final avail = state.availabilityByDate[target];
    if (avail != null && (avail.isBlackout || !avail.isAvailable)) {
      return target.weekday == DateTime.sunday
          ? 'Campus venues are closed on Sundays.'
          : 'Unavailable due to an institutional blackout or block.';
    }
    return null;
  }

  Future<BookingDetailDto?> submitBooking() async {
    var draft = state.draft;
    if (draft == null) return null;
    if (!draft.isSlotValid) {
      state = state.copyWith(
        error: const ValidationFailure(
          message: 'Please select a valid start and end time.',
        ),
      );
      return null;
    }
    if (!draft.isDetailsValid) {
      state = state.copyWith(
        error: const ValidationFailure(
          message: 'Please complete required event and billing details.',
        ),
      );
      return null;
    }

    if (draft.isInstantBooking && draft.holdId == null) {
      final held = await createInstantHold();
      if (!held) return null;
      draft = state.draft!;
    }

    final key = draft.idempotencyKey ?? newIdempotencyKey();
    if (draft.idempotencyKey == null) {
      draft = draft.copyWith(idempotencyKey: key);
      _updateDraft(draft);
    }

    state = state.copyWith(
      isSubmitting: true,
      clearError: true,
      clearPriceChanged: true,
      slotAlternatives: const <SlotAlternativeDto>[],
    );

    final res = await _service.submitBooking(
      draft: draft,
      idempotencyKey: key,
    );

    return res.fold(
      ok: (booking) {
        state = state.copyWith(
          isSubmitting: false,
          submittedBooking: booking,
        );
        unawaited(_persistDraft(null));
        ref.invalidate(unreadNotificationCountProvider);
        if (ref.exists(notificationsControllerProvider)) {
          unawaited(
            ref
                .read(notificationsControllerProvider.notifier)
                .refreshSilently(),
          );
        }
        return booking;
      },
      err: (failure) {
        if (failure is SlotUnavailableFailure) {
          state = state.copyWith(
            isSubmitting: false,
            error: failure,
            slotAlternatives: _service.extractAlternatives(failure, draft!),
          );
        } else if (failure is PriceChangedFailure) {
          state = state.copyWith(
            isSubmitting: false,
            error: failure,
            priceChangedMessage:
                'Rates or taxes updated while reviewing. We refreshed the quote below — confirm to continue.',
          );
          unawaited(refreshQuote());
        } else {
          state = state.copyWith(
            isSubmitting: false,
            error: failure,
          );
        }
        return null;
      },
    );
  }

  Future<void> clearDraft() async {
    final holdId = state.draft?.holdId;
    if (holdId != null) {
      unawaited(_service.releaseHold(holdId));
    }
    state = const BookingDraftState();
    await _persistDraft(null);
  }
}
