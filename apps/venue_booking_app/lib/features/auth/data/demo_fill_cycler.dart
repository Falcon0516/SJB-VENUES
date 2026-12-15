import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// SharedPreferences key storing the next index into [kDemoRenterPersonas].
const String kDemoUserCycleIndexKey = 'sjb_demo_user_cycle_index';

/// Deterministically cycles through the 5 canonical seeded renter personas
/// (`0 -> 1 -> 2 -> 3 -> 4 -> 0`) across all Demo Fill entry points.
abstract final class DemoFillCycler {
  static int _readNormalizedIndex(SharedPreferences prefs) {
    if (kDemoRenterPersonas.isEmpty) return 0;
    final raw = prefs.getInt(kDemoUserCycleIndexKey) ?? 0;
    final mod = raw % kDemoRenterPersonas.length;
    return mod < 0 ? mod + kDemoRenterPersonas.length : mod;
  }

  /// Returns the currently active persona without advancing `sjb_demo_user_cycle_index`.
  static DemoRenterPersona peekActivePersona(SharedPreferences prefs) {
    final idx = _readNormalizedIndex(prefs);
    return kDemoRenterPersonas[idx];
  }

  /// Returns the next persona in `[kDemoRenterPersonas]` order and persists the
  /// incremented index `(idx + 1) % 5` into `sjb_demo_user_cycle_index`.
  static Future<DemoRenterPersona> advanceAndGetPersona(
    SharedPreferences prefs,
  ) async {
    final idx = _readNormalizedIndex(prefs);
    final persona = kDemoRenterPersonas[idx];
    final nextIdx = (idx + 1) % kDemoRenterPersonas.length;
    await prefs.setInt(kDemoUserCycleIndexKey, nextIdx);
    return persona;
  }

  /// Advances the cycle index so the next [advanceAndGetPersona] call follows [persona].
  static Future<void> setNextAfterPersona(
    SharedPreferences prefs,
    DemoRenterPersona persona,
  ) async {
    final idx = kDemoRenterPersonas.indexWhere((p) => p.id == persona.id);
    if (idx < 0) return;
    await prefs.setInt(
      kDemoUserCycleIndexKey,
      (idx + 1) % kDemoRenterPersonas.length,
    );
  }

  /// Finds a matching seeded persona by user ID or email (case-insensitive).
  static DemoRenterPersona? personaForUser(AuthUserDto? user) {
    if (user == null) return null;
    final email = user.email?.trim().toLowerCase();
    for (final persona in kDemoRenterPersonas) {
      if (persona.id == user.id) return persona;
      if (email != null &&
          email.isNotEmpty &&
          persona.email.toLowerCase() == email) {
        return persona;
      }
    }
    return null;
  }

  /// Finds a matching seeded persona by email (case-insensitive).
  static DemoRenterPersona? personaForEmail(String? email) {
    final trimmed = email?.trim().toLowerCase() ?? '';
    if (trimmed.isEmpty) return null;
    for (final persona in kDemoRenterPersonas) {
      if (persona.email.toLowerCase() == trimmed) return persona;
    }
    return null;
  }

  /// Extracts the 10-digit Indian mobile number for phone input fields.
  static String local10DigitPhone(DemoRenterPersona persona) {
    final digits = persona.phone.replaceAll(RegExp('[^0-9]'), '');
    if (digits.length > 10) {
      return digits.substring(digits.length - 10);
    }
    return digits;
  }

  /// Ensures any non-empty GSTIN passes MOD-36 checksum validation.
  static String validGstinOrEmpty(DemoRenterPersona persona) {
    final raw = persona.gstin.trim().toUpperCase();
    if (raw.isEmpty) return '';
    if (Validators.gstin(raw) == null) return raw;
    if (raw.length >= 14) {
      final prefix14 = raw.substring(0, 14);
      return '$prefix14${Validators.computeGstinCheckChar(prefix14)}';
    }
    return '';
  }
}
