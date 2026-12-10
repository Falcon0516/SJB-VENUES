import 'package:core/src/clock.dart';
import 'package:intl/intl.dart';

/// Formats integer [paise] using Indian digit grouping (e.g. `₹1,24,500`, `₹12,34,567.50`).
///
/// Uses integer arithmetic only — never converts money through `double`.
String formatInrFromPaise(
  int paise, {
  bool includeSymbol = true,
  bool showDecimalsWhenExact = false,
}) {
  final negative = paise < 0;
  final absPaise = paise.abs();
  final rupees = absPaise ~/ 100;
  final remPaise = absPaise % 100;

  final groupedRupees = _formatIndianGrouping(rupees);
  final decimals = (remPaise > 0 || showDecimalsWhenExact)
      ? '.${remPaise.toString().padLeft(2, '0')}'
      : '';
  final symbol = includeSymbol ? '₹' : '';
  final sign = negative ? '-' : '';
  return '$sign$symbol$groupedRupees$decimals';
}

/// Formats integer [paise] in compact Indian notation (`₹1.2L`, `₹37.1K`, `₹1.5Cr`).
String formatInrCompactFromPaise(int paise, {bool includeSymbol = true}) {
  final negative = paise < 0;
  final absRupees = paise.abs() / 100.0;
  final symbol = includeSymbol ? '₹' : '';
  final sign = negative ? '-' : '';

  String formatted;
  if (absRupees >= 10000000) {
    formatted = '${_trimTrailingZero(absRupees / 10000000)}Cr';
  } else if (absRupees >= 100000) {
    formatted = '${_trimTrailingZero(absRupees / 100000)}L';
  } else if (absRupees >= 1000) {
    formatted = '${_trimTrailingZero(absRupees / 1000)}K';
  } else {
    return formatInrFromPaise(paise, includeSymbol: includeSymbol);
  }
  return '$sign$symbol$formatted';
}

String _trimTrailingZero(double value) {
  final fixed = value.toStringAsFixed(1);
  return fixed.endsWith('.0') ? fixed.substring(0, fixed.length - 2) : fixed;
}

String _formatIndianGrouping(int rupees) {
  final digits = rupees.toString();
  if (digits.length <= 3) return digits;
  final lastThree = digits.substring(digits.length - 3);
  final remaining = digits.substring(0, digits.length - 3);
  final pairs = <String>[];
  for (var i = remaining.length; i > 0; i -= 2) {
    final start = (i - 2) < 0 ? 0 : i - 2;
    pairs.add(remaining.substring(start, i));
  }
  return '${pairs.reversed.join(',')},$lastThree';
}

final DateFormat _weekdayDayMonth = DateFormat('EEE, d MMM');
final DateFormat _dayMonthYear = DateFormat('d MMM yyyy');

/// Formats [dateTime] in `Asia/Kolkata` (IST) as `Sat, 14 Feb`.
String formatDateIst(DateTime dateTime, {bool includeYear = false}) {
  final ist = toIstWallClock(dateTime);
  return includeYear
      ? '${_weekdayDayMonth.format(ist)} ${ist.year}'
      : _weekdayDayMonth.format(ist);
}

/// Formats [dateTime] in `Asia/Kolkata` (IST) as `9:00 am` or `9:00 am IST`.
String formatTimeIst(DateTime dateTime, {bool includeIstSuffix = true}) {
  final ist = toIstWallClock(dateTime);
  final hour24 = ist.hour;
  final period = hour24 >= 12 ? 'pm' : 'am';
  var hour12 = hour24 % 12;
  if (hour12 == 0) hour12 = 12;
  final minute = ist.minute.toString().padLeft(2, '0');
  final suffix = includeIstSuffix ? ' IST' : '';
  return '$hour12:$minute $period$suffix';
}

/// Formats a start/end window in IST (`Sat, 14 Feb · 9:00 am to 5:00 pm IST`).
String formatDateTimeRangeIst(
  DateTime start,
  DateTime end, {
  bool includeIstSuffix = true,
}) {
  final startIst = toIstWallClock(start);
  final endIst = toIstWallClock(end);
  final sameDay = startIst.year == endIst.year &&
      startIst.month == endIst.month &&
      startIst.day == endIst.day;

  if (sameDay) {
    final dateStr = formatDateIst(start);
    final startStr = formatTimeIst(start, includeIstSuffix: false);
    final endStr = formatTimeIst(end, includeIstSuffix: includeIstSuffix);
    return '$dateStr · $startStr to $endStr';
  }
  final suffix = includeIstSuffix ? ' IST' : '';
  return '${_dayMonthYear.format(startIst)}, ${formatTimeIst(start, includeIstSuffix: false)}'
      ' to ${_dayMonthYear.format(endIst)}, ${formatTimeIst(end, includeIstSuffix: false)}$suffix';
}

/// Formats a relative delta (e.g. `Waiting 2 days`, `In 4 days`, `Just now`).
String formatRelativeTime(
  DateTime target, {
  DateTime? now,
  bool pastAsWaiting = false,
}) {
  final ref = (now ?? DateTime.now()).toUtc();
  final diff = target.toUtc().difference(ref);

  if (diff.inSeconds.abs() < 60) {
    return 'Just now';
  }

  if (diff.isNegative) {
    final elapsed = diff.abs();
    final prefix = pastAsWaiting ? 'Waiting ' : '';
    final suffix = pastAsWaiting ? '' : ' ago';
    if (elapsed.inDays >= 1) {
      return '$prefix${formatPlural(elapsed.inDays, 'day')}$suffix';
    }
    if (elapsed.inHours >= 1) {
      return '$prefix${formatPlural(elapsed.inHours, 'hour')}$suffix';
    }
    return '$prefix${formatPlural(elapsed.inMinutes, 'min', 'mins')}$suffix';
  }

  if (diff.inDays >= 1) {
    return 'In ${formatPlural(diff.inDays, 'day')}';
  }
  if (diff.inHours >= 1) {
    return 'In ${formatPlural(diff.inHours, 'hour')}';
  }
  return 'In ${formatPlural(diff.inMinutes, 'minute')}';
}

/// Formats a duration concisely (`8 hours`, `1 hr 30 min`, `2 days`).
String formatDuration(Duration duration) {
  if (duration.inMinutes <= 0) return '0 min';
  final totalMinutes = duration.inMinutes;
  if (totalMinutes >= 24 * 60 && totalMinutes % (24 * 60) == 0) {
    return formatPlural(duration.inDays, 'day');
  }
  final hours = totalMinutes ~/ 60;
  final mins = totalMinutes % 60;
  if (hours == 0) return formatPlural(mins, 'min', 'mins');
  if (mins == 0) return formatPlural(hours, 'hour');
  return '$hours hr $mins min';
}

/// Pluralises [singular] / [plural] cleanly (`1 guest`, `600 guests`).
String formatPlural(int count, String singular, [String? plural]) {
  final word = count == 1 ? singular : (plural ?? '${singular}s');
  return '$count $word';
}

String formatGuests(int count) => formatPlural(count, 'guest');
