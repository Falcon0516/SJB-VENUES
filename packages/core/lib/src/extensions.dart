import 'package:core/src/clock.dart';
import 'package:flutter/material.dart';

/// Canonical layout breakpoints per blueprint §12.5.
enum AppBreakpoint { compact, medium, expanded, large }

extension CoreBuildContextX on BuildContext {
  double get screenWidth => MediaQuery.sizeOf(this).width;

  AppBreakpoint get breakpoint {
    final w = screenWidth;
    if (w < 600) return AppBreakpoint.compact;
    if (w < 1024) return AppBreakpoint.medium;
    if (w < 1440) return AppBreakpoint.expanded;
    return AppBreakpoint.large;
  }

  bool get isCompact => breakpoint == AppBreakpoint.compact;
  bool get isMedium => breakpoint == AppBreakpoint.medium;
  bool get isExpanded =>
      breakpoint == AppBreakpoint.expanded || breakpoint == AppBreakpoint.large;
  bool get isLarge => breakpoint == AppBreakpoint.large;

  double get textScale => MediaQuery.textScalerOf(this).scale(1);
}

extension CoreDateTimeRangeX on DateTimeRange {
  bool containsInstant(DateTime instant) {
    final u = instant.toUtc();
    return !u.isBefore(start.toUtc()) && u.isBefore(end.toUtc());
  }

  bool overlapsRange(DateTimeRange other) {
    return start.toUtc().isBefore(other.end.toUtc()) &&
        other.start.toUtc().isBefore(end.toUtc());
  }

  bool get isSameIstDay {
    final a = toIstWallClock(start);
    final b = toIstWallClock(end);
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  int get inclusiveDaysSpan {
    final a = toIstWallClock(start);
    final b = toIstWallClock(end);
    final d1 = DateTime.utc(a.year, a.month, a.day);
    final d2 = DateTime.utc(b.year, b.month, b.day);
    return d2.difference(d1).inDays + 1;
  }
}
