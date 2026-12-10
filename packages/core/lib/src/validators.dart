/// Form validators matching backend constraints (India +91, GSTIN MOD-36, email, password).
abstract final class Validators {
  static final RegExp _emailRegex = RegExp(
    r'^[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}$',
  );
  static final RegExp _localEmailRegex = RegExp(
    r'^[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.local$',
  );
  static final RegExp _gstinRegex = RegExp(
    r'^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z]{1}[1-9A-Z]{1}Z[0-9A-Z]{1}$',
  );

  static const String _gstinCharset = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ';

  static String? requiredField(String? value, {String label = 'This field'}) {
    if (value == null || value.trim().isEmpty) {
      return '$label is required.';
    }
    return null;
  }

  static String? email(String? value, {bool allowLocalDomain = true}) {
    final clean = value?.trim() ?? '';
    if (clean.isEmpty) return 'Email address is required.';
    if (_emailRegex.hasMatch(clean)) return null;
    if (allowLocalDomain && _localEmailRegex.hasMatch(clean)) return null;
    return 'Enter a valid email address.';
  }

  /// Normalizes a 10-digit or `+91` Indian mobile number to `+91XXXXXXXXXX`, or returns null if invalid.
  static String? normalizeIndianPhone(String? raw) {
    if (raw == null) return null;
    final digits = raw.replaceAll(RegExp(r'[\s\-\(\)]'), '');
    String localTen;
    if (digits.startsWith('+91')) {
      localTen = digits.substring(3);
    } else if (digits.startsWith('91') && digits.length == 12) {
      localTen = digits.substring(2);
    } else if (digits.startsWith('0') && digits.length == 11) {
      localTen = digits.substring(1);
    } else {
      localTen = digits;
    }
    if (!RegExp(r'^[6-9][0-9]{9}$').hasMatch(localTen)) {
      return null;
    }
    return '+91$localTen';
  }

  static String? indianPhone(String? value) {
    final clean = value?.trim() ?? '';
    if (clean.isEmpty) return 'Mobile number is required.';
    if (normalizeIndianPhone(clean) == null) {
      return 'Enter a valid 10-digit Indian mobile number (+91).';
    }
    return null;
  }

  /// Validates an optional or required 15-character Indian GSTIN including MOD-36 checksum.
  static String? gstin(String? value, {bool isRequired = false}) {
    final clean = value?.trim().toUpperCase() ?? '';
    if (clean.isEmpty) {
      return isRequired ? 'GSTIN is required.' : null;
    }
    if (!_gstinRegex.hasMatch(clean)) {
      return 'GSTIN must be 15 characters (e.g. 29AAACB1234F1Z5).';
    }
    if (!isValidGstinChecksum(clean)) {
      return 'GSTIN checksum is invalid. Please double-check the characters.';
    }
    return null;
  }

  static bool isValidGstinChecksum(String gstin) {
    final upper = gstin.trim().toUpperCase();
    if (!_gstinRegex.hasMatch(upper)) return false;
    var sum = 0;
    for (var i = 0; i < 14; i++) {
      final codePoint = _gstinCharset.indexOf(upper[i]);
      if (codePoint < 0) return false;
      final factor = i.isEven ? 1 : 2;
      final product = codePoint * factor;
      sum += (product ~/ 36) + (product % 36);
    }
    final checkIndex = (36 - (sum % 36)) % 36;
    return upper[14] == _gstinCharset[checkIndex];
  }

  /// Computes the 15th GSTIN checksum character for a 14-character prefix (useful in tests & forms).
  static String computeGstinCheckChar(String prefix14) {
    final upper = prefix14.trim().toUpperCase();
    assert(upper.length == 14, 'GSTIN prefix must be 14 characters.');
    var sum = 0;
    for (var i = 0; i < 14; i++) {
      final codePoint = _gstinCharset.indexOf(upper[i]);
      final factor = i.isEven ? 1 : 2;
      final product = codePoint * factor;
      sum += (product ~/ 36) + (product % 36);
    }
    final checkIndex = (36 - (sum % 36)) % 36;
    return _gstinCharset[checkIndex];
  }

  static String? passwordStrength(String? value) {
    final v = value ?? '';
    if (v.length < 8) return 'Use at least 8 characters.';
    if (!RegExp('[A-Z]').hasMatch(v)) {
      return 'Include at least one uppercase letter.';
    }
    if (!RegExp('[a-z]').hasMatch(v)) {
      return 'Include at least one lowercase letter.';
    }
    if (!RegExp('[0-9]').hasMatch(v)) {
      return 'Include at least one number.';
    }
    return null;
  }
}
