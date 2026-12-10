import 'dart:async';

import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/features/shell/data/staff_console_repository.dart';
import 'package:staff_console/features/shell/domain/staff_console_models.dart';

enum CalendarViewMode {
  day('Day'),
  week('Week'),
  month('Month');

  const CalendarViewMode(this.label);
  final String label;
}

@immutable
class CalendarQueryState {
  const CalendarQueryState({
    required this.focusedDateIst,
    this.mode = CalendarViewMode.day,
    this.selectedVenueIds = const <String>[],
  });

  final DateTime focusedDateIst;
  final CalendarViewMode mode;
  final List<String> selectedVenueIds;

  CalendarQueryState copyWith({
    DateTime? focusedDateIst,
    CalendarViewMode? mode,
    List<String>? selectedVenueIds,
  }) {
    return CalendarQueryState(
      focusedDateIst: focusedDateIst ?? this.focusedDateIst,
      mode: mode ?? this.mode,
      selectedVenueIds: selectedVenueIds ?? this.selectedVenueIds,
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
  });

  final List<VenueSummaryDto> venues;
  final List<StaffCalendarEvent> events;
  final DateTime fromUtc;
  final DateTime toUtc;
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

    return CalendarBundle(
      venues: filteredVenues,
      events: events,
      fromUtc: fromUtc,
      toUtc: toUtc,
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
