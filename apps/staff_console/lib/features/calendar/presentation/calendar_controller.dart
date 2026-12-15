import 'dart:async';

import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/features/shell/data/staff_console_repository.dart';
import 'package:staff_console/features/shell/domain/staff_console_models.dart';

enum CalendarViewMode {
  month('Month'),
  day('Day'),
  week('Week');

  const CalendarViewMode(this.label);
  final String label;
}

@immutable
class CalendarQueryState {
  const CalendarQueryState({
    required this.focusedDateIst,
    this.mode = CalendarViewMode.month,
    this.selectedVenueIds = const <String>[],
    this.selectedVenueId,
    this.selectedDayIst,
  });

  final DateTime focusedDateIst;
  final CalendarViewMode mode;
  final List<String> selectedVenueIds;
  final String? selectedVenueId;
  final DateTime? selectedDayIst;

  CalendarQueryState copyWith({
    DateTime? focusedDateIst,
    CalendarViewMode? mode,
    List<String>? selectedVenueIds,
    String? selectedVenueId,
    bool clearSelectedVenueId = false,
    DateTime? selectedDayIst,
    bool clearSelectedDayIst = false,
  }) {
    return CalendarQueryState(
      focusedDateIst: focusedDateIst ?? this.focusedDateIst,
      mode: mode ?? this.mode,
      selectedVenueIds: selectedVenueIds ?? this.selectedVenueIds,
      selectedVenueId: clearSelectedVenueId
          ? null
          : (selectedVenueId ?? this.selectedVenueId),
      selectedDayIst:
          clearSelectedDayIst ? null : (selectedDayIst ?? this.selectedDayIst),
    );
  }
}

final calendarQueryProvider = StateProvider<CalendarQueryState>((ref) {
  final nowIst = toIstWallClock(DateTime.now().toUtc());
  return CalendarQueryState(
    focusedDateIst: DateTime.utc(nowIst.year, nowIst.month, nowIst.day),
  );
});

@immutable
class CalendarBundle {
  const CalendarBundle({
    required this.venues,
    required this.events,
    required this.fromUtc,
    required this.toUtc,
    this.bookingsById = const <String, StaffConsoleBooking>{},
  });

  final List<VenueSummaryDto> venues;
  final List<StaffCalendarEvent> events;
  final DateTime fromUtc;
  final DateTime toUtc;
  final Map<String, StaffConsoleBooking> bookingsById;
}

final staffCalendarProvider =
    AsyncNotifierProvider<StaffCalendarNotifier, CalendarBundle>(
  StaffCalendarNotifier.new,
);

class StaffCalendarNotifier extends AsyncNotifier<CalendarBundle> {
  StreamSubscription<StaffRealtimeEvent>? _sub;

  @override
  Future<CalendarBundle> build() async {
    final query = ref.watch(calendarQueryProvider);
    final auth = ref.watch(authControllerProvider);
    final repo = ref.watch(staffConsoleRepositoryProvider);

    unawaited(_sub?.cancel());
    _sub = repo.realtimeEvents.listen((ev) {
      if (ev.type == StaffRealtimeEventType.calendarChanged ||
          ev.type == StaffRealtimeEventType.requestDecided ||
          ev.type == StaffRealtimeEventType.requestCreated) {
        ref.invalidateSelf();
      }
    });
    ref.onDispose(() => _sub?.cancel());

    final (fromUtc, toUtc) = _windowFor(query);
    final venuesRes = await repo.listStaffVenues(staffMe: auth.staffMe);
    final venues = venuesRes.fold(ok: (v) => v, err: (e) => throw e);

    final filteredVenues = query.selectedVenueIds.isEmpty
        ? venues
        : venues
            .where((v) => query.selectedVenueIds.contains(v.id))
            .toList(growable: false);

    final eventsRes = await repo.getCalendarEvents(
      fromUtc: fromUtc,
      toUtc: toUtc,
      staffMe: auth.staffMe,
      venueIds: query.selectedVenueIds.isEmpty ? null : query.selectedVenueIds,
    );
    final events = eventsRes.fold(ok: (v) => v, err: (e) => throw e);

    final bookingsRes = await repo.listBookings(
      staffMe: auth.staffMe,
      filters: const QueueFilterState(triageTab: QueueTriageTab.all),
    );
    final bookingsById = bookingsRes.fold(
      ok: (items) => <String, StaffConsoleBooking>{
        for (final b in items) b.id: b,
      },
      err: (_) => const <String, StaffConsoleBooking>{},
    );

    return CalendarBundle(
      venues: filteredVenues,
      events: events,
      fromUtc: fromUtc,
      toUtc: toUtc,
      bookingsById: bookingsById,
    );
  }

  (DateTime, DateTime) _windowFor(CalendarQueryState q) {
    const istOffset = Duration(hours: 5, minutes: 30);
    final d = q.focusedDateIst;
    switch (q.mode) {
      case CalendarViewMode.day:
        final startIst = DateTime.utc(d.year, d.month, d.day);
        final from = startIst.subtract(istOffset);
        final to = from.add(const Duration(days: 1));
        return (from, to);
      case CalendarViewMode.week:
        final monday = d.subtract(Duration(days: d.weekday - 1));
        final from = DateTime.utc(monday.year, monday.month, monday.day)
            .subtract(istOffset);
        final to = from.add(const Duration(days: 7));
        return (from, to);
      case CalendarViewMode.month:
        final first = DateTime.utc(d.year, d.month);
        final nextMonth = DateTime.utc(d.year, d.month + 1);
        return (first.subtract(istOffset), nextMonth.subtract(istOffset));
    }
  }
}

/// Normalizes an IST wall-clock date to midnight UTC for date-only keys.
DateTime normalizeIstDate(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day);

/// Returns true when [a] and [b] represent the same calendar day.
bool isSameIstCalendarDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Returns all [events] overlapping [dayIst] in Asia/Kolkata (IST), optionally
/// filtered to [venueId], sorted chronologically by start time.
List<StaffCalendarEvent> eventsOnIstDay(
  List<StaffCalendarEvent> events,
  DateTime dayIst, {
  String? venueId,
}) {
  final target = normalizeIstDate(dayIst);
  final out = <StaffCalendarEvent>[];
  for (final ev in events) {
    if (venueId != null && ev.venueId != venueId) continue;
    final sIst = toIstWallClock(ev.startsAtUtc);
    final eIst = toIstWallClock(ev.endsAtUtc);
    final adjEnd = (eIst.hour == 0 &&
            eIst.minute == 0 &&
            eIst.second == 0 &&
            eIst.isAfter(sIst))
        ? eIst.subtract(const Duration(seconds: 1))
        : eIst;
    final sDay = DateTime.utc(sIst.year, sIst.month, sIst.day);
    final eDay = DateTime.utc(adjEnd.year, adjEnd.month, adjEnd.day);
    if (!target.isBefore(sDay) && !target.isAfter(eDay)) {
      out.add(ev);
    }
  }
  out.sort((a, b) => a.startsAtUtc.compareTo(b.startsAtUtc));
  return out;
}

/// Formats a list of calendar events into an RFC 5545 `.ics` string.
String buildCalendarIcs(List<StaffCalendarEvent> events) {
  final buf = StringBuffer()
    ..writeln('BEGIN:VCALENDAR')
    ..writeln('VERSION:2.0')
    ..writeln('PRODID:-//SJB Institute of Technology//Venue Hub//EN')
    ..writeln('CALSCALE:GREGORIAN');

  String fmtUtc(DateTime dt) {
    final u = dt.toUtc();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${u.year}${two(u.month)}${two(u.day)}T${two(u.hour)}${two(u.minute)}${two(u.second)}Z';
  }

  for (final ev in events) {
    buf
      ..writeln('BEGIN:VEVENT')
      ..writeln('UID:${ev.id}@venues.sjbit.edu.in')
      ..writeln('DTSTAMP:${fmtUtc(DateTime.now().toUtc())}')
      ..writeln('DTSTART:${fmtUtc(ev.startsAtUtc)}')
      ..writeln('DTEND:${fmtUtc(ev.endsAtUtc)}')
      ..writeln('SUMMARY:${ev.title} (${ev.venueName})')
      ..writeln('LOCATION:${ev.venueName}, SJBIT Kengeri')
      ..writeln('DESCRIPTION:${ev.renterName ?? ev.colorKey.label}')
      ..writeln('END:VEVENT');
  }
  buf.writeln('END:VCALENDAR');
  return buf.toString();
}
