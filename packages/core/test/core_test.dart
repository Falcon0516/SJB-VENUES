import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('INR formatters', () {
    test('formats Indian grouping from paise accurately', () {
      expect(formatInrFromPaise(0), '₹0');
      expect(formatInrFromPaise(2500), '₹25');
      expect(formatInrFromPaise(100000), '₹1,000');
      expect(formatInrFromPaise(3712500), '₹37,125');
      expect(formatInrFromPaise(10000000), '₹1,00,000');
      expect(formatInrFromPaise(12450000), '₹1,24,500');
      expect(formatInrFromPaise(123456750), '₹12,34,567.50');
      expect(formatInrFromPaise(123456705), '₹12,34,567.05');
      expect(formatInrFromPaise(-50000), '-₹500');
      expect(
        formatInrFromPaise(10000000, showDecimalsWhenExact: true),
        '₹1,00,000.00',
      );
      expect(formatInrFromPaise(10000000, includeSymbol: false), '1,00,000');
    });

    test('formats compact INR notation', () {
      expect(formatInrCompactFromPaise(500000), '₹5K');
      expect(formatInrCompactFromPaise(12000000), '₹1.2L');
      expect(formatInrCompactFromPaise(1500000000), '₹1.5Cr');
    });
  });

  group('IST & relative formatters', () {
    test('formats IST date and time ranges deterministically', () {
      // 2026-02-14 03:30 UTC == 09:00 IST, 11:30 UTC == 17:00 IST (Saturday)
      final start = DateTime.utc(2026, 2, 14, 3, 30);
      final end = DateTime.utc(2026, 2, 14, 11, 30);
      expect(
        formatDateTimeRangeIst(start, end),
        'Sat, 14 Feb · 9:00 am to 5:00 pm IST',
      );
    });

    test('formats relative time, durations, and plurals', () {
      final now = DateTime.utc(2026, 2, 14, 10);
      expect(
        formatRelativeTime(
          DateTime.utc(2026, 2, 12, 10),
          now: now,
          pastAsWaiting: true,
        ),
        'Waiting 2 days',
      );
      expect(
        formatRelativeTime(DateTime.utc(2026, 2, 18, 10), now: now),
        'In 4 days',
      );
      expect(formatDuration(const Duration(hours: 8)), '8 hours');
      expect(formatDuration(const Duration(minutes: 90)), '1 hr 30 min');
      expect(formatDuration(const Duration(days: 2)), '2 days');
      expect(formatGuests(1), '1 guest');
      expect(formatGuests(600), '600 guests');
    });
  });

  group('Validators', () {
    test('validates Indian phone numbers and normalizes', () {
      expect(Validators.normalizeIndianPhone('9876543210'), '+919876543210');
      expect(
        Validators.normalizeIndianPhone('+91 98765-43210'),
        '+919876543210',
      );
      expect(Validators.indianPhone('1234567890'), isNotNull);
      expect(Validators.indianPhone('+919876543210'), isNull);
    });

    test('validates GSTIN format and MOD-36 checksum', () {
      const prefix = '29AAACB1234F1Z';
      final check = Validators.computeGstinCheckChar(prefix);
      final valid = '$prefix$check';
      expect(Validators.gstin(valid), isNull);
      final wrongChar = check == 'A' ? 'B' : 'A';
      expect(Validators.gstin('$prefix$wrongChar'), isNotNull);
      expect(Validators.gstin(''), isNull);
      expect(Validators.gstin('', isRequired: true), isNotNull);
    });

    test('validates email including .local seed domains', () {
      expect(Validators.email('principal@sjbit.edu.in'), isNull);
      expect(Validators.email('renter@example.com'), isNull);
      expect(Validators.email('bad-email'), isNotNull);
    });
  });

  group('Result, AppFailure, and Extensions', () {
    test('maps canonical API error envelopes cleanly', () {
      final f1 = AppFailure.fromApiEnvelope(
        const {
          'code': 'SLOT_UNAVAILABLE',
          'message': 'Hall already reserved.',
          'details': {'conflict_id': '123'},
        },
        statusCode: 409,
      );
      expect(f1, isA<SlotUnavailableFailure>());
      expect(f1.code, ErrorCode.slotUnavailable);

      final f2 = AppFailure.fromApiEnvelope(
        const {
          'code': 'TWO_FACTOR_REQUIRED',
          'message': '2FA required',
          'details': {'temp_token': 'tmp_abc'},
        },
        statusCode: 401,
      );
      expect(f2, isA<TwoFactorRequiredFailure>());
      expect((f2 as TwoFactorRequiredFailure).tempToken, 'tmp_abc');
    });

    test('Result fold and DateTimeRange helpers', () {
      const ok = Result<int, String>.ok(42);
      expect(ok.map((v) => v * 2).getOrNull, 84);
      final r1 = DateTimeRange(
        start: DateTime.utc(2026, 2, 14, 3, 30),
        end: DateTime.utc(2026, 2, 14, 11, 30),
      );
      expect(r1.isSameIstDay, isTrue);
      expect(r1.inclusiveDaysSpan, 1);
    });

    test('AppEnv strips /api/v1 and normalizes Tailscale / relative URLs', () {
      const tailscaleEnv = AppEnv(
        apiBaseUrl: 'http://100.91.58.36:8000/api/v1/',
        environment: AppEnvMode.local,
        authMode: AuthMode.dev,
        useFakeApi: false,
      );
      expect(tailscaleEnv.originBaseUrl, 'http://100.91.58.36:8000');
      expect(
        tailscaleEnv.normalizeAssetUrl('/api/v1/me/documents/1/download'),
        'http://100.91.58.36:8000/api/v1/me/documents/1/download',
      );
      expect(
        tailscaleEnv.normalizeAssetUrl(
          'http://localhost:8000/api/v1/media/venues/cover.webp',
        ),
        'http://100.91.58.36:8000/api/v1/media/venues/cover.webp',
      );
      expect(
        tailscaleEnv.normalizeAssetUrl(
          'http://localhost:9000/public-media/venues/cover.webp',
        ),
        'http://100.91.58.36:9000/public-media/venues/cover.webp',
      );
      expect(
        tailscaleEnv.normalizeAssetUrl('http://minio:9000/public-media/a.webp'),
        'http://100.91.58.36:9000/public-media/a.webp',
      );
      expect(
        tailscaleEnv.normalizeAssetUrl('asset://assets/venues/boardroom_01@card.webp'),
        'asset://assets/venues/boardroom_01@card.webp',
      );

      const prodEnv = AppEnv(
        apiBaseUrl: 'https://venues.sjbit.edu.in/api/v1',
        environment: AppEnvMode.production,
        authMode: AuthMode.firebase,
        useFakeApi: false,
      );
      expect(prodEnv.originBaseUrl, 'https://venues.sjbit.edu.in');
      expect(
        prodEnv.normalizeAssetUrl('http://localhost:8000/api/v1/bookings/1/invoice/pdf'),
        'https://venues.sjbit.edu.in/api/v1/bookings/1/invoice/pdf',
      );
      expect(
        prodEnv.normalizeAssetUrl('http://localhost:9000/public-media/venues/cover.webp'),
        'https://venues.sjbit.edu.in/public-media/venues/cover.webp',
      );
      expect(
        prodEnv.normalizeAssetUrl('http://minio:9000/public-media/venues/cover.webp'),
        'https://venues.sjbit.edu.in/public-media/venues/cover.webp',
      );
      expect(
        prodEnv.normalizeAssetUrl('http://venues.sjbit.edu.in/public-media/venues/cover.webp'),
        'https://venues.sjbit.edu.in/public-media/venues/cover.webp',
      );
      expect(
        prodEnv.normalizeAssetUrl('http://venues.sjbit.edu.in:9000/public-media/venues/cover.webp'),
        'https://venues.sjbit.edu.in/public-media/venues/cover.webp',
      );
      expect(
        prodEnv.normalizeAssetUrl('http://venues.sjbit.edu.in:80/api/v1/venues'),
        'https://venues.sjbit.edu.in/api/v1/venues',
      );
      expect(
        prodEnv.normalizeAssetUrl('https://cdn.external.example/banner.webp'),
        'https://cdn.external.example/banner.webp',
      );
    });
  });
}
