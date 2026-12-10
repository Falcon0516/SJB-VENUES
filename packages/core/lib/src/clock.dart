/// Deterministic clock abstraction for formatting, hold timers, and unit tests.
abstract interface class AppClock {
  DateTime nowUtc();
  DateTime nowIst();
}

const Duration istUtcOffset = Duration(hours: 5, minutes: 30);

/// Converts any [DateTime] into a UTC-flagged wall-clock representation shifted by +05:30 (IST).
DateTime toIstWallClock(DateTime dateTime) {
  final utc = dateTime.isUtc ? dateTime : dateTime.toUtc();
  return utc.add(istUtcOffset);
}

class SystemAppClock implements AppClock {
  const SystemAppClock();

  @override
  DateTime nowUtc() => DateTime.now().toUtc();

  @override
  DateTime nowIst() => toIstWallClock(nowUtc());
}

class FixedAppClock implements AppClock {
  const FixedAppClock(this.utcNow);

  final DateTime utcNow;

  @override
  DateTime nowUtc() => utcNow.toUtc();

  @override
  DateTime nowIst() => toIstWallClock(utcNow);
}
