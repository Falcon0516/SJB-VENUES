import 'dart:convert';
import 'dart:typed_data';

import 'package:api_client/api_client.dart';
import 'package:api_client/src/http/http_common.dart';
import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

typedef AdapterHandler = ({int statusCode, Object? body}) Function(
  RequestOptions options,
  Map<String, dynamic>? jsonBody,
);

class _RecordingAdapter implements HttpClientAdapter {
  _RecordingAdapter(this._handler);

  final AdapterHandler _handler;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    Map<String, dynamic>? parsedBody;
    final raw = options.data;
    if (raw is Map<String, dynamic>) {
      parsedBody = raw;
    } else if (raw is Map) {
      parsedBody = raw.map((k, v) => MapEntry(k.toString(), v));
    }

    final res = _handler(options, parsedBody);
    final body = res.body;
    if (body is Uint8List) {
      return ResponseBody.fromBytes(
        body,
        res.statusCode,
        headers: const {
          Headers.contentTypeHeader: ['application/pdf'],
        },
      );
    }
    return ResponseBody.fromString(
      jsonEncode(body),
      res.statusCode,
      headers: const {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  group('DioFactory path deduplication & Riverpod wiring', () {
    test('strips duplicate /api/v1 when baseUrl already ends with /api/v1',
        () async {
      final adapter = _RecordingAdapter((opts, _) {
        return (statusCode: 200, body: <String, dynamic>{'ok': true});
      });
      final dio = DioFactory.create(
        const ApiConfig(
          baseUrl: 'http://localhost:8000/api/v1',
          useFakeApi: false,
          enableDebugLogs: false,
        ),
      )..httpClientAdapter = adapter;

      await dio.get<dynamic>('/api/v1/settings/public');
      await dio.get<dynamic>('/healthz');

      expect(
        adapter.requests[0].uri.toString(),
        'http://localhost:8000/api/v1/settings/public',
      );
      expect(
        adapter.requests[1].uri.toString(),
        'http://localhost:8000/healthz',
      );
    });

    test('provides FakeApi when useFakeApi=true and Http repos when false without circular dep',
        () {
      final fakeContainer = ProviderContainer(
        overrides: [
          appEnvProvider.overrideWithValue(
            const AppEnv(
              apiBaseUrl: 'http://localhost:8000/api/v1',
              environment: AppEnvMode.local,
              authMode: AuthMode.dev,
              useFakeApi: true,
            ),
          ),
        ],
      );
      addTearDown(fakeContainer.dispose);
      expect(
        fakeContainer.read(authRepositoryProvider),
        isA<FakeApi>(),
      );
      expect(
        fakeContainer.read(venuesRepositoryProvider),
        isA<FakeApi>(),
      );
      expect(
        fakeContainer.read(staffAiRepositoryProvider),
        isA<FakeApi>(),
      );

      final liveContainer = ProviderContainer(
        overrides: [
          appEnvProvider.overrideWithValue(
            const AppEnv(
              apiBaseUrl: 'http://localhost:8000/api/v1',
              environment: AppEnvMode.local,
              authMode: AuthMode.dev,
              useFakeApi: false,
            ),
          ),
          dioProvider.overrideWith((ref) {
            final dio = DioFactory.create(ref.watch(apiConfigProvider));
            dio.interceptors.insert(
              0,
              InterceptorsWrapper(
                onError: (err, handler) async {
                  // Mimics app_bootstrap calling ref.read(authRepositoryProvider)
                  ref.read(authRepositoryProvider);
                  handler.next(err);
                },
              ),
            );
            return dio;
          }),
        ],
      );
      addTearDown(liveContainer.dispose);

      expect(
        liveContainer.read(authRepositoryProvider),
        isA<HttpAuthRepository>(),
      );
      expect(
        liveContainer.read(settingsRepositoryProvider),
        isA<HttpSettingsRepository>(),
      );
      expect(
        liveContainer.read(venuesRepositoryProvider),
        isA<HttpVenuesRepository>(),
      );
      expect(
        liveContainer.read(availabilityRepositoryProvider),
        isA<HttpAvailabilityRepository>(),
      );
      expect(
        liveContainer.read(pricingRepositoryProvider),
        isA<HttpPricingRepository>(),
      );
      expect(
        liveContainer.read(bookingsRepositoryProvider),
        isA<HttpBookingsRepository>(),
      );
      expect(
        liveContainer.read(customiserRepositoryProvider),
        isA<HttpCustomiserRepository>(),
      );
      expect(
        liveContainer.read(formsRepositoryProvider),
        isA<HttpFormsRepository>(),
      );
      expect(
        liveContainer.read(staffRepositoryProvider),
        isA<HttpStaffRepository>(),
      );
      expect(
        liveContainer.read(staffAiRepositoryProvider),
        isA<HttpStaffAiRepository>(),
      );
      expect(
        liveContainer.read(mediaRepositoryProvider),
        isA<HttpMediaRepository>(),
      );
      expect(
        liveContainer.read(profileRepositoryProvider),
        isA<HttpProfileRepository>(),
      );
    });

    test('ApiConfig normalizes Tailscale URLs and strips /api/v1 cleanly', () {
      const cfg = ApiConfig(
        baseUrl: 'http://100.91.58.36:8000/api/v1',
        useFakeApi: false,
      );
      expect(cfg.originBaseUrl, 'http://100.91.58.36:8000');
      expect(
        cfg.normalizeAssetUrl('http://localhost:9000/public-media/a.webp'),
        'http://100.91.58.36:9000/public-media/a.webp',
      );
      expect(
        cfg.normalizeAssetUrl('http://localhost:8000/api/v1/bookings/1/invoice/pdf'),
        'http://100.91.58.36:8000/api/v1/bookings/1/invoice/pdf',
      );
      expect(
        cfg.normalizeAssetUrl('/api/v1/me/documents/abc/download'),
        'http://100.91.58.36:8000/api/v1/me/documents/abc/download',
      );
    });
  });

  group('FakeApi dev sign-in compatibility', () {
    test('supports renter.org@example.com across dev provider aliases', () async {
      final api = FakeApi();
      final res = await api.signInWithDevProvider(
        provider: 'firebase_google',
        identifier: 'renter.org@example.com',
      );
      expect(res.isOk, isTrue);
      final user = res.getOrNull!.user;
      expect(user.email, 'renter.org@example.com');
      expect(user.renterType, RenterType.externalOrganisation);
      expect(user.organisationName, isNotNull);
    });
  });

  group('Http*Repository contract adapters', () {
    late _RecordingAdapter adapter;
    late Dio dio;

    setUp(() {
      adapter = _RecordingAdapter((opts, body) {
        final path = opts.path;
        if (path.endsWith('/auth/dev/firebase-token')) {
          return (
            statusCode: 200,
            body: {'id_token': 'dev:google:${body?['identifier']}'},
          );
        }
        if (path.endsWith('/auth/firebase')) {
          return (
            statusCode: 200,
            body: {
              'access_token': 'acc-renter-1',
              'refresh_token': 'ref-renter-1',
              'expires_at': '2026-12-10T12:00:00Z',
              'user': {
                'id': 'u-1',
                'name': 'Dr. Kavita Rao',
                'email': 'renter.org@example.com',
                'phone': null,
                'role_type': 'renter',
                'renter_type': 'external_organisation',
                'is_verified': true,
                'locale': 'en',
              },
            },
          );
        }
        if (path.endsWith('/staff/auth/login')) {
          return (
            statusCode: 200,
            body: {
              'two_factor_required': true,
              'temp_token': 'tmp-staff-1',
              'totp_enrolled': true,
              'methods': ['totp', 'email'],
            },
          );
        }
        if (path.endsWith('/staff/auth/2fa/verify')) {
          return (
            statusCode: 200,
            body: {
              'access_token': 'acc-staff-jwt',
              'refresh_token': 'ref-staff-jwt',
              'expires_at': '2026-12-10T12:00:00Z',
              'user': {
                'id': 'u-staff-1',
                'name': 'Dr. Mahendra Prashanth',
                'email': 'principal@sjbit.edu.in',
                'phone': null,
                'role_type': 'staff',
                'renter_type': null,
                'is_verified': true,
                'locale': 'en',
              },
            },
          );
        }
        if (path.endsWith('/staff/me')) {
          return (
            statusCode: 200,
            body: {
              'user': {
                'id': 'u-staff-1',
                'name': 'Dr. Mahendra Prashanth',
                'email': 'principal@sjbit.edu.in',
                'phone': null,
                'role_type': 'staff',
                'is_verified': true,
                'locale': 'en',
              },
              'roles': ['principal'],
              'permissions': ['bookings.view', 'bookings.approve'],
              'assigned_venue_ids': null,
              'navigation': {'home': true, 'requests': true},
            },
          );
        }
        if (path.endsWith('/settings/public')) {
          return (
            statusCode: 200,
            body: {
              'booking.advance_window_days': 45,
              'booking.min_lead_hours': 24,
              'booking.max_duration_hours': 72,
              'booking.hold_minutes': 15,
              'booking.payment_deadline_hours': 24,
              'contact.admin': {
                'phones': ['+91-80-28612445'],
                'email': 'venues@sjbit.edu.in',
              },
              'branding': {
                'institution_name': 'SJB Institute of Technology',
                'short_name': 'SJBIT',
                'address': 'BGS Health & Education City, Kengeri',
                'logo_url': '/api/v1/media/logo.webp',
                'accent_colour': '#B88B3A',
                'gst_header': 'GSTIN 29AAAAA0000A1Z5',
                'invoice_footer': 'Thank you for booking with SJBIT.',
              },
              'cancellation.tiers': [
                {'hours_before': 168, 'refund_percent': 100},
                {'hours_before': 48, 'refund_percent': 50},
              ],
              'flags.ai_customiser_enabled': true,
              'flags.instant_booking_enabled': true,
              'flags.maintenance_mode': false,
            },
          );
        }
        if (path.endsWith('/venues')) {
          return (
            statusCode: 200,
            body: {
              'items': [
                {
                  'id': 'ven-1',
                  'slug': 'main-auditorium',
                  'name': 'Main Auditorium',
                  'category': 'auditorium',
                  'capacity': 1000,
                  'location_text': 'Block A',
                  'booking_mode': 'request',
                  'status': 'active',
                  'tags': ['stage'],
                  'starting_price_paise': 650000,
                  'rating_avg': 4.9,
                  'review_count': 42,
                },
              ],
              'next_cursor': null,
            },
          );
        }
        if (path.endsWith('/venues/main-auditorium')) {
          return (
            statusCode: 200,
            body: {
              'id': 'ven-1',
              'slug': 'main-auditorium',
              'name': 'Main Auditorium',
              'category': 'auditorium',
              'description': 'Flagship hall',
              'capacity': 1000,
              'location_text': 'Block A',
              'booking_mode': 'request',
              'status': 'active',
              'rules_text': 'Rule 1\nRule 2',
              'cleaning_fee_paise': 200000,
              'tags': ['stage'],
              'rate_cards': [
                {
                  'renter_category': 'external_organisation',
                  'hourly_paise': 650000,
                  'half_day_paise': 3000000,
                  'full_day_paise': 5200000,
                  'weekend_rule': {'percent': 15},
                  'is_active': true,
                },
              ],
              'media': <Object>[],
              'facilities': [
                {
                  'id': 'f-1',
                  'name': 'Central AC',
                  'icon': 'air_conditioning',
                  'description': 'Chilled 120-ton plant',
                },
                {
                  'id': 'f-2',
                  'name': 'Green Room',
                  'icon': 'green_room',
                  'notes': 'Twin backstage suites',
                },
              ],
              'hours': {
                'mon': {'open': '08:00', 'close': '20:00'},
                'tue': {'open': '08:00', 'close': '20:00'},
                'wed': {'open': '08:00', 'close': '20:00'},
                'thu': {'open': '08:00', 'close': '20:00'},
                'fri': {'open': '08:00', 'close': '20:00'},
                'sat': {
                  'closed': false,
                  'ranges': [
                    {'start': '09:00', 'end': '14:00'},
                  ],
                },
                'sun': {'closed': true},
              },
              'addons': [
                {
                  'id': 'a-1',
                  'slug': 'chairs',
                  'name': 'Extra chairs',
                  'description': 'Banquet',
                  'unit': 'piece',
                  'price_paise': 2000,
                  'base_price_paise': 2500,
                  'price_override_paise': 2000,
                  'min_qty': 10,
                  'max_qty': 400,
                  'stock': 500,
                  'available_stock': 420,
                  'is_included': false,
                  'default_tags': ['seating', 'conference'],
                  'icon': 'chair',
                },
              ],
            },
          );
        }
        if (path.contains('/availability')) {
          return (
            statusCode: 200,
            body: {
              'days': [
                {
                  'date': '2026-02-14',
                  'status': 'partial',
                  'booked_ranges': [
                    {
                      // 03:30 UTC == 09:00 IST, 05:30 UTC == 11:00 IST
                      'starts_at': '2026-02-14T03:30:00Z',
                      'ends_at': '2026-02-14T05:30:00Z',
                      'kind': 'hold',
                      'label': 'Held',
                    },
                  ],
                },
              ],
            },
          );
        }
        if (path.endsWith('/pricing/quote')) {
          return (
            statusCode: 200,
            body: {
              'lines': [
                {
                  'key': 'rental',
                  'label': 'Half-day slot',
                  'quantity': '1',
                  'unit': 'slot',
                  'amount_paise': 3000000,
                },
              ],
              'explanations': ['18% GST applied'],
              'subtotal_paise': 3712500,
              'tax_paise': 668300,
              'deposit_paise': 500000,
              'total_paise': 4880800,
            },
          );
        }
        if (path.endsWith('/bookings') && opts.method == 'POST') {
          return (
            statusCode: 201,
            body: {
              'id': 'bk-live-1',
              'reference': 'VH-2026-0999',
              'venue_id': 'ven-1',
              'venue_name': 'Main Auditorium',
              'venue_slug': 'main-auditorium',
              'venue_location': 'Block A',
              'booking_mode': 'request',
              'renter_type': 'external_organisation',
              'starts_at': '2026-02-14T03:30:00Z',
              'ends_at': '2026-02-14T09:30:00Z',
              'status': 'requested',
              'version': 1,
              'total_paise': 4880800,
              'price_snapshot': {
                'lines': <Object>[],
                'subtotal_paise': 3712500,
                'tax_paise': 668300,
                'deposit_paise': 500000,
                'total_paise': 4880800,
              },
              'event_details': {'title': 'Tech Fest', 'purpose': 'Keynote'},
              'attendees': 400,
              'conditions': <String>[],
              'timeline': <Object>[],
              'created_at': '2026-02-10T06:00:00Z',
            },
          );
        }
        if (path.endsWith('/cancel-preview')) {
          return (
            statusCode: 200,
            body: {
              'refund_percent': 50,
              'hours_before_start': 72,
              'fee_refund_paise': 1500000,
              'deposit_refund_paise': 500000,
              'total_refund_paise': 2000000,
            },
          );
        }
        if (path.endsWith('/customiser/ask')) {
          return (
            statusCode: 200,
            body: {
              'query': body?['query'] ?? '',
              'formatted_answer': '### Confirmation needed\nConfirm activity setup.',
              'source': 'rules',
              'needs_clarification': true,
              'clarifying_questions': [
                {
                  'id': 'activity_venue_setup',
                  'question': 'Which activity setup?',
                  'options': [
                    {
                      'label': 'Indoor Sports -> Indoor Stadium',
                      'query_append': 'Indoor sports at Indoor Stadium',
                      'intent': 'sports_indoor_stadium',
                    },
                  ],
                },
              ],
              'blocks': [
                {
                  'kind': 'clarification',
                  'title': 'Confirmation needed',
                  'items': <Map<String, dynamic>>[],
                  'badges': ['Needs confirmation'],
                },
              ],
              'matches': [
                {
                  'venue': {
                    'id': 'ven-stadium',
                    'slug': 'indoor-stadium',
                    'name': 'Indoor Stadium',
                    'category': 'sports',
                    'location_text': 'East Campus',
                    'capacity': 800,
                    'booking_mode': 'request',
                  },
                  'match_percent': 95,
                  'label': 'Top Match',
                  'reasons': ['Hardwood indoor court'],
                  'estimated_cost_paise': 2000000,
                  'redirect': {
                    'venue_detail_path': '/venues/indoor-stadium',
                    'venue_detail_label': 'View Indoor Stadium',
                    'book_path': '/venues/indoor-stadium/book',
                    'book_label': 'Book Indoor Stadium',
                    'prefill': {
                      'venue_id': 'ven-stadium',
                      'attendees': 40,
                      'layout': 'theatre',
                      'event_type': 'sports',
                    },
                  },
                },
              ],
            },
          );
        }
        if (path.endsWith('/staff/ai/ask')) {
          return (
            statusCode: 200,
            body: {
              'query': body?['query'] ?? '',
              'formatted_answer': '### Summary\nBooking VH-2026-0412 is verified.',
              'source': 'rules',
              'blocks': [
                {
                  'kind': 'summary',
                  'title': 'Summary',
                  'body': 'Booking VH-2026-0412 is verified.',
                  'items': <Map<String, dynamic>>[],
                  'badges': <String>[],
                },
              ],
              'actions': [
                {
                  'label': 'Review VH-2026-0412',
                  'route': '/requests/bk-001',
                },
              ],
              'verified_facts': {
                'scheduled_bookings_count': 2,
                'window_start': '2026-02-14',
              },
            },
          );
        }
        if (path.endsWith('/staff/ai/summarize')) {
          return (
            statusCode: 200,
            body: {
              'scope': body?['scope'] ?? 'day',
              'period_label': '2026-02-14',
              'formatted_answer': '### Summary\n1 event scheduled.',
              'source': 'rules',
              'blocks': [
                {
                  'kind': 'metrics',
                  'title': '2026-02-14 Snapshot',
                  'items': [
                    {'label': 'Total Events', 'value': '1', 'tone': 'navy'},
                  ],
                  'badges': <String>[],
                },
              ],
              'day_highlights': {
                'total_events': 1,
                'confirmed': 1,
                'pending': 0,
              },
              'actions': [
                {
                  'label': 'Open day calendar',
                  'route': '/calendar?date=2026-02-14',
                },
              ],
            },
          );
        }
        if (path.endsWith('/customiser/parse')) {
          return (
            statusCode: 200,
            body: {
              'fields': {'event_type': 'conference', 'occupancy': 300},
              'chips': <Object>[],
              'missing': <Object>[],
              'source': 'rules',
            },
          );
        }
        if (path.endsWith('/customiser/recommend')) {
          return (
            statusCode: 200,
            body: {
              'results': [
                {
                  'venue': {
                    'id': 'ven-1',
                    'slug': 'main-auditorium',
                    'name': 'Main Auditorium',
                    'category': 'auditorium',
                    'location_text': 'Block A',
                    'capacity': 1000,
                    'booking_mode': 'request',
                  },
                  'match_percent': 92,
                  'label': 'Best Match',
                  'reasons': ['Fits 300 guests'],
                  'estimated_cost_paise': 4880800,
                  'suggested_addons': [
                    {'addon_id': 'a-1'},
                  ],
                  'missing_preferences': [
                    {'key': 'ac', 'prompt': 'Need AC?'},
                  ],
                },
              ],
            },
          );
        }
        if (path.endsWith('/forms/customiser')) {
          return (
            statusCode: 200,
            body: {
              'key': 'customiser',
              'version': 2,
              'status': 'published',
              'schema': {
                'title': 'Plan your event',
                'sections': [
                  {'key': 'sec-event', 'title': 'Event', 'order': 0},
                ],
                'fields': [
                  {
                    'key': 'event_type',
                    'type': 'single_choice',
                    'label': 'Format',
                    'section': 'sec-event',
                    'order': 0,
                    'required': true,
                    'options': [
                      {'value': 'conference', 'label': 'Conference'},
                    ],
                  },
                ],
              },
            },
          );
        }
        if (path.endsWith('/staff/dashboard')) {
          return (
            statusCode: 200,
            body: {
              'kpis': {
                'pending': {
                  'key': 'pending',
                  'label': 'Awaiting decision',
                  'value': 3,
                  'formatted': '3',
                  'delta_percent': 10.0,
                  'sparkline': [1, 2, 3],
                },
              },
              'waiting_longer_than_sla': <Object>[],
              'todays_schedule': <Object>[],
            },
          );
        }
        if (path.endsWith('/staff/bookings/bk-live-1') && opts.method == 'GET') {
          return (
            statusCode: 200,
            body: {
              'id': 'bk-live-1',
              'reference': 'VH-2026-0999',
              'venue_id': 'ven-1',
              'venue_name': 'Main Auditorium',
              'renter': {'name': 'Meera', 'organisation': 'Rotary'},
              'starts_at': '2026-02-14T03:30:00Z',
              'ends_at': '2026-02-14T09:30:00Z',
              'status': 'approved',
              'version': 2,
              'total_paise': 4880800,
              'price_snapshot': {
                'lines': <Object>[],
                'subtotal_paise': 3712500,
                'tax_paise': 668300,
                'deposit_paise': 500000,
                'total_paise': 4880800,
              },
              'event_details': {'title': 'Tech Fest', 'purpose': 'Keynote'},
              'attendees': 400,
              'automatic_checks': [
                {
                  'key': 'cap',
                  'status': 'pass',
                  'title': 'Capacity ok',
                  'explanation': 'Within limit',
                },
              ],
              'conditions': ['Submit NOC'],
              'timeline': <Object>[],
              'created_at': '2026-02-10T06:00:00Z',
            },
          );
        }
        if (path.endsWith('/staff/bookings/bk-live-1/decision')) {
          expect(body?['expected_version'], 2);
          expect(body?['action'], 'approve_with_conditions');
          expect(body?['conditions'], ['Submit NOC']);
          return (
            statusCode: 200,
            body: {'booking_id': 'bk-live-1', 'status': 'approved', 'version': 3},
          );
        }
        if (path.endsWith('/auth/refresh')) {
          return (
            statusCode: 200,
            body: {
              'access_token': 'acc-refreshed',
              'refresh_token': 'ref-refreshed',
              'expires_at': '2026-12-10T12:00:00Z',
              'user': {
                'id': 'u-1',
                'name': 'Dr. Kavita Rao',
                'email': 'renter.org@example.com',
                'role_type': 'renter',
                'is_verified': true,
                'locale': 'en',
              },
            },
          );
        }
        if (path.endsWith('/admin/media/upload')) {
          return (
            statusCode: 201,
            body: {
              'storage_key': 'venues/hero.webp',
              'purpose': 'venue_photo',
              'mime': 'image/webp',
              'size_bytes': 4,
              'url_variants': {
                'card': 'http://localhost:9000/public-media/venues/hero.webp',
              },
            },
          );
        }
        if (path.endsWith('/admin/media/presign')) {
          return (
            statusCode: 200,
            body: {
              'upload_url': 'http://localhost:9000/put?sig=1',
              'storage_key': 'docs/id.pdf',
              'bucket': 'private-docs',
              'headers': {'x-amz': '1'},
            },
          );
        }
        if (path.endsWith('/me/profile')) {
          return (
            statusCode: 200,
            body: {
              'id': 'u-1',
              'full_name': body?['full_name'] ?? 'Dr. Kavita Rao',
              'email': 'renter.org@example.com',
              'phone': '+919845012345',
              'role_type': 'renter',
              'renter_type': 'external_organisation',
              'organisation': body?['organisation'] ?? 'Rotary Kengeri',
              'profession': 'Convenor',
              'gstin': body?['gstin'] ?? '29AAACB1234F1Z5',
              'billing_state_code': '29',
              'photo_url': '/api/v1/media/avatar.webp',
              'is_verified': true,
              'locale': 'en',
            },
          );
        }
        if (path.endsWith('/me/media/upload')) {
          return (
            statusCode: 201,
            body: {
              'url': 'http://localhost:9000/public-media/me/u-1/avatar.webp',
              'purpose': 'profile_photo',
              'url_variants': {
                'card': 'http://localhost:9000/public-media/me/u-1/avatar.webp',
              },
            },
          );
        }
        if (path.endsWith('/me/documents/upload')) {
          return (
            statusCode: 201,
            body: {
              'id': 'doc-uuid-123',
              'kind': 'org_letter',
              'filename': 'letter.pdf',
              'file_name': 'letter.pdf',
              'mime': 'application/pdf',
              'size': 2048,
              'size_bytes': 2048,
              'status': 'pending',
              'verified': false,
              'preview_url': '/api/v1/me/documents/doc-uuid-123/download',
              'created_at': '2026-02-10T06:00:00Z',
              'updated_at': '2026-02-10T06:00:00Z',
            },
          );
        }
        if (path.endsWith('/me/documents') && opts.method == 'GET') {
          return (
            statusCode: 200,
            body: [
              {
                'id': 'doc-uuid-123',
                'kind': 'org_letter',
                'filename': 'letter.pdf',
                'mime': 'application/pdf',
                'size': 2048,
                'status': 'verified',
                'created_at': '2026-02-10T06:00:00Z',
              },
            ],
          );
        }
        if (path.endsWith('/me/documents/doc-uuid-123') &&
            opts.method == 'DELETE') {
          return (statusCode: 204, body: null);
        }
        if (path.endsWith('/me/documents/doc-uuid-123/download')) {
          return (
            statusCode: 200,
            body: Uint8List.fromList(utf8.encode('%PDF-1.4 Doc')),
          );
        }
        if (path.endsWith('/bookings/bk-live-1/invoice/pdf')) {
          return (
            statusCode: 200,
            body: Uint8List.fromList(utf8.encode('%PDF-1.4 Inv')),
          );
        }
        return (statusCode: 404, body: {'message': 'Unhandled $path'});
      });

      dio = Dio(BaseOptions(baseUrl: 'http://localhost:8000/api/v1'))
        ..httpClientAdapter = adapter;
    });

    test('HttpAuthRepository exchanges dev firebase token and attaches bearer on fetchStaffMe',
        () async {
      final authRepo = HttpAuthRepository(authDio: dio);

      final devSession = await authRepo.signInWithDevProvider(
        provider: 'firebase_google',
        identifier: 'renter.org@example.com',
        renterType: RenterType.externalOrganisation,
      );
      expect(devSession.isOk, isTrue);
      expect(devSession.getOrNull!.user.email, 'renter.org@example.com');
      expect(
        adapter.requests.first.data,
        {'provider': 'google', 'identifier': 'renter.org@example.com'},
      );

      final challenge = await authRepo.loginStaff(
        email: 'principal@sjbit.edu.in',
        password: 'pw',
      );
      expect(challenge.getOrNull!.tempToken, 'tmp-staff-1');

      final session = await authRepo.verifyStaffTwoFactor(
        tempToken: 'tmp-staff-1',
        code: '000000',
      );
      expect(session.getOrNull!.accessToken, 'acc-staff-jwt');

      final me = await authRepo.fetchStaffMe();
      expect(me.isOk, isTrue);
      expect(me.getOrNull!.roles, ['principal']);
      expect(
        adapter.requests.last.headers['Authorization'],
        'Bearer acc-staff-jwt',
      );

      final refreshed = await authRepo.refreshSession(
        'ref-renter-1',
        appScope: 'renter',
      );
      expect(refreshed.isOk, isTrue);
      expect(
        adapter.requests.last.data,
        {'refresh_token': 'ref-renter-1', 'app_scope': 'renter'},
      );
    });

    test('remaining 9 HTTP repositories decode live FastAPI schemas accurately',
        () async {
      final settings =
          (await HttpSettingsRepository(dio).getPublicSettings()).getOrNull!;
      expect(settings.advanceWindowDays, 45);
      expect(settings.contactPhone, '+91-80-28612445');
      expect(settings.branding?.shortName, 'SJBIT');
      expect(settings.branding?.accentColor, '#B88B3A');
      expect(
        settings.branding?.logoUrl,
        'http://localhost:8000/api/v1/media/logo.webp',
      );
      expect(settings.branding?.gstHeader, 'GSTIN 29AAAAA0000A1Z5');
      expect(settings.cancellationTiers.length, 2);

      final venuesRepo = HttpVenuesRepository(dio);
      final list = (await venuesRepo.listVenues()).getOrNull!;
      expect(list.items.single.hourlyRatePaise, 650000);
      final detail = (await venuesRepo.getVenueBySlug('main-auditorium'))
          .getOrNull!;
      expect(detail.summary.halfDayRatePaise, 3000000);
      expect(detail.weekendSurchargePercent, 15);
      expect(detail.rules, ['Rule 1', 'Rule 2']);
      expect(detail.facilities.first.description, 'Chilled 120-ton plant');
      expect(detail.facilities.last.description, 'Twin backstage suites');
      expect(
        detail.operatingHoursLabel,
        'Mon–Fri · 08:00 to 20:00 · Sat · 09:00 to 14:00 IST · Sun closed',
      );

      final avail = (await HttpAvailabilityRepository(dio).getAvailability(
        venueId: 'ven-1',
        fromUtc: DateTime.utc(2026, 2, 14),
        toUtc: DateTime.utc(2026, 2, 15),
      ))
          .getOrNull!;
      expect(avail.single.isAvailable, isTrue);
      expect(avail.single.bookedWindows.single.startHour, 9.0);
      expect(avail.single.bookedWindows.single.endHour, 11.0);
      expect(avail.single.bookedWindows.single.isPendingHold, isTrue);

      final quote = (await HttpPricingRepository(dio).quote(
        PriceQuoteRequestDto(
          venueId: 'ven-1',
          renterCategory: RenterCategory.externalOrganisation,
          startsAtUtc: DateTime.utc(2026, 2, 14, 3, 30),
          endsAtUtc: DateTime.utc(2026, 2, 14, 9, 30),
        ),
      ))
          .getOrNull!;
      expect(quote.totalPayablePaise, 4880800);

      final bookingsRepo = HttpBookingsRepository(dio);
      final created = (await bookingsRepo.createBooking(
        venueId: 'ven-1',
        startsAtUtc: DateTime.utc(2026, 2, 14, 3, 30),
        endsAtUtc: DateTime.utc(2026, 2, 14, 9, 30),
        eventName: 'Tech Fest',
        attendees: 400,
        purpose: 'Keynote',
        addonQuantities: const {'a-1': 2},
        idempotencyKey: 'idem-http-1',
      ))
          .getOrNull!;
      expect(created.summary.referenceCode, 'VH-2026-0999');
      expect(
        adapter.requests
            .firstWhere((r) => r.method == 'POST' && r.path == '/bookings')
            .headers['Idempotency-Key'],
        'idem-http-1',
      );

      final cancelPreview =
          (await bookingsRepo.estimateCancellation('bk-live-1')).getOrNull!;
      expect(cancelPreview.refundPercent, 50);

      final customiserRepo = HttpCustomiserRepository(dio);
      final parsed = (await customiserRepo.parseDescription('300 pax conference'))
          .getOrNull!;
      expect((parsed['fields'] as Map)['occupancy'], 300);
      final recs = (await customiserRepo.recommend({'occupancy': 300}))
          .getOrNull!;
      expect(recs.single.matchPercentage, 92);
      expect(recs.single.suggestedAddonIds, ['a-1']);
      expect(recs.single.missingPreferencePrompt, 'Need AC?');

      final form = (await HttpFormsRepository(dio)
              .getPublishedForm(FormKey.customiser))
          .getOrNull!;
      expect(form.sections.single.fields.single.key, 'event_type');

      final staffRepo = HttpStaffRepository(dio);
      final dash = (await staffRepo.getDashboard()).getOrNull!;
      expect(dash.kpis.single.valueLabel, '3');
      final decided = (await staffRepo.decideBooking(
        bookingId: 'bk-live-1',
        decision: ApprovalDecision.approveWithConditions,
        conditions: 'Submit NOC',
      ))
          .getOrNull!;
      expect(decided.conditionsText, 'Submit NOC');
      expect(decided.checks.single.passed, isTrue);

      final ticket = (await HttpMediaRepository(dio).createUploadTicket(
        fileName: 'id.pdf',
        contentType: 'application/pdf',
        byteSize: 1024,
        isPrivateDocument: true,
      ))
          .getOrNull!;
      expect(ticket.uploadId, 'docs/id.pdf');
      expect(ticket.publicUrl, 'http://localhost:9000/put');
      final presignReq = adapter.requests
          .firstWhere((r) => r.path.endsWith('/admin/media/presign'));
      expect((presignReq.data as Map)['purpose'], 'profile_photo');

      final detailWithFallback = detail;
      expect(
        detailWithFallback.summary.coverMedia.cardUrl,
        'asset://assets/venues/main_auditorium_01@card.webp',
      );
      expect(
        detailWithFallback.addons.single.imageUrl,
        'asset://assets/addons/chairs@card.webp',
      );
      expect(detailWithFallback.addons.single.slug, 'chairs');
      expect(detailWithFallback.addons.single.minQty, 10);
      expect(detailWithFallback.addons.single.stock, 500);
      expect(detailWithFallback.addons.single.availableStock, 420);
      expect(detailWithFallback.addons.single.isIncluded, isFalse);
      expect(detailWithFallback.addons.single.basePricePaise, 2500);
      expect(detailWithFallback.addons.single.priceOverridePaise, 2000);
      expect(detailWithFallback.addons.single.defaultTags, ['seating', 'conference']);

      final tailscaleDio = Dio(
        BaseOptions(baseUrl: 'http://100.91.58.36:8000/api/v1'),
      )..httpClientAdapter = adapter;
      final profileRepo = HttpProfileRepository(tailscaleDio);
      final fetchedProfile = (await profileRepo.getProfile()).getOrNull!;
      expect(
        fetchedProfile.photoUrl,
        'http://100.91.58.36:8000/api/v1/media/avatar.webp',
      );
      final patchedProfile = (await profileRepo.updateProfile(
        name: 'Updated Name',
        organisationName: 'Updated Org',
      ))
          .getOrNull!;
      expect(patchedProfile.name, 'Updated Name');
      expect(patchedProfile.organisationName, 'Updated Org');

      final mediaUpload = (await profileRepo.uploadProfileMedia(
        bytes: Uint8List.fromList([1, 2, 3, 4]),
        fileName: 'avatar.webp',
        contentType: 'image/webp',
      ))
          .getOrNull!;
      expect(
        mediaUpload.publicUrl,
        'http://100.91.58.36:9000/public-media/me/u-1/avatar.webp',
      );

      final docUpload = (await profileRepo.uploadDocument(
        bytes: Uint8List.fromList(utf8.encode('%PDF-1.4')),
        fileName: 'letter.pdf',
        contentType: 'application/pdf',
        kind: DocumentKind.orgLetter,
      ))
          .getOrNull!;
      expect(docUpload.id, 'doc-uuid-123');
      expect(
        docUpload.downloadUrl,
        'http://100.91.58.36:8000/api/v1/me/documents/doc-uuid-123/download',
      );

      final docsList = (await profileRepo.listDocuments()).getOrNull!;
      expect(docsList.single.status, DocumentStatus.verified);
      expect((await profileRepo.deleteDocument('doc-uuid-123')).isOk, isTrue);
      expect(
        profileRepo.documentDownloadUrl('doc-uuid-123'),
        'http://100.91.58.36:8000/api/v1/me/documents/doc-uuid-123/download',
      );
      expect(
        profileRepo.bookingInvoicePdfUrl('bk-live-1'),
        'http://100.91.58.36:8000/api/v1/bookings/bk-live-1/invoice/pdf',
      );
      final docBytes =
          (await profileRepo.downloadDocumentBytes('doc-uuid-123')).getOrNull!;
      expect(utf8.decode(docBytes), '%PDF-1.4 Doc');
      final invBytes =
          (await profileRepo.downloadBookingInvoicePdf('bk-live-1')).getOrNull!;
      expect(utf8.decode(invBytes), '%PDF-1.4 Inv');

      final extendedBooking = await HttpBookingsRepository(tailscaleDio).createBooking(
        venueId: 'ven-1',
        startsAtUtc: DateTime.utc(2026, 2, 14, 3, 30),
        endsAtUtc: DateTime.utc(2026, 2, 14, 9, 30),
        eventName: 'Tech Fest',
        attendees: 400,
        purpose: 'Keynote',
        addonQuantities: const {'a-1': 2},
        idempotencyKey: 'idem-http-2',
        documentIds: const ['doc-uuid-123'],
        layout: 'theatre',
        eventType: 'conference',
        billingName: 'Rotary Kengeri',
        billingGstin: '29AAACB1234F1Z5',
        billingStateCode: '29',
        organiserNotes: 'Stage check at 8am',
      );
      expect(extendedBooking.isOk, isTrue);
      final extReq = adapter.requests.last;
      final extPayload = extReq.data as Map<String, dynamic>;
      expect(extPayload['document_ids'], ['doc-uuid-123']);
      final extDetails = extPayload['event_details'] as Map<String, dynamic>;
      expect(extDetails['layout'], 'theatre');
      expect(extDetails['event_type'], 'conference');
      expect(extDetails['billing_name'], 'Rotary Kengeri');
      expect(extDetails['billing_gstin'], '29AAACB1234F1Z5');
      expect(extDetails['billing_state_code'], '29');
      expect(extDetails['organiser_notes'], 'Stage check at 8am');

      final adminMultipart = (await HttpMediaRepository(tailscaleDio)
              .uploadAdminMediaMultipart(
        bytes: Uint8List.fromList([1, 2, 3, 4]),
        fileName: 'hero.webp',
        contentType: 'image/webp',
      ))
          .getOrNull!;
      expect(adminMultipart.storageKey, 'venues/hero.webp');
      expect(
        adminMultipart.publicUrl,
        'http://100.91.58.36:9000/public-media/venues/hero.webp',
      );

      final derivedDetail = mapVenueDetail(
        {
          'id': 'ven-2',
          'slug': 'csc-seminar-hall',
          'name': 'CSC Seminar Hall',
          'category': 'seminar_hall',
          'capacity': 120,
          'media': [
            {
              'id': 'm-non-cover',
              'kind': 'photo',
              'url_variants': {
                'card': 'https://sjb.example.com/public-media/workshop.webp',
              },
              'is_cover': false,
              'sort_order': 0,
            },
            {
              'id': 'm-cover',
              'kind': 'photo',
              'url_variants': {
                'card': 'https://sjb.example.com/public-media/ohr.webp',
              },
              'is_cover': true,
              'sort_order': 1,
            },
          ],
        },
      );
      expect(derivedDetail.summary.coverMedia.id, 'm-cover');
      expect(
        derivedDetail.summary.coverMedia.cardUrl,
        'https://sjb.example.com/public-media/ohr.webp',
      );
    });

    test('HttpAdminApi.createVenue sends full payload and maps created venue',
        () async {
      final adapter = _RecordingAdapter((opts, body) {
        return (
          statusCode: 201,
          body: <String, dynamic>{
            'id': 'ven-ece-1',
            'slug': 'ece-department-venue',
            'name': body?['name'] ?? 'ECE Department Venue',
            'category': body?['category'] ?? 'seminar_hall',
            'description': body?['description'] ?? '',
            'capacity': body?['capacity'] ?? 180,
            'location_text': body?['location_text'] ?? 'ECE Block',
            'booking_mode': body?['booking_mode'] ?? 'request',
            'status': body?['status'] ?? 'active',
            'department_code': body?['department_code'],
            'hod_name': body?['hod_name'],
            'rate_cards': const [
              {
                'id': 'rc-1',
                'renter_category': 'external_organisation',
                'hourly_paise': 220000,
                'half_day_paise': 880000,
                'full_day_paise': 1540000,
                'is_active': true,
              },
            ],
            'facilities': const <Map<String, dynamic>>[],
            'addons': const <Map<String, dynamic>>[],
            'media': const <Map<String, dynamic>>[],
            'seating_layouts':
                body?['seating_layouts'] ?? const <String, int>{},
          },
        );
      });
      final dio = DioFactory.create(
        const ApiConfig(
          baseUrl: 'http://localhost:8000',
          useFakeApi: false,
          enableDebugLogs: false,
        ),
      )..httpClientAdapter = adapter;

      final adminApi = HttpAdminApi(dio);
      final res = await adminApi.createVenue(
        const AdminVenueCreateDto(
          name: 'ECE Department Venue',
          category: 'Seminar hall',
          description: 'Dedicated seminar hall for ECE department events.',
          capacity: 180,
          locationText: 'ECE Block · 1st Floor',
          hourlyPaise: 220000,
          seatingLayouts: {'theatre': 180},
          departmentCode: 'ECE',
          hodName: 'Dr. Kavitha Rao',
          facilityIds: ['fac-1'],
          addonIds: ['add-1'],
        ),
      );
      expect(res.isOk, isTrue);
      final req = adapter.requests.single;
      expect(req.method, 'POST');
      expect(req.path, '/api/v1/admin/venues');
      final sent = req.data as Map<String, dynamic>;
      expect(sent['category'], 'seminar_hall');
      expect(sent['hourly_paise'], 220000);
      expect(sent['facility_ids'], ['fac-1']);
      expect(sent['addon_ids'], ['add-1']);
      expect(sent['department_code'], 'ECE');
      expect(res.getOrNull!.detail.summary.slug, 'ece-department-venue');
      expect(res.getOrNull!.rawJson['hod_name'], 'Dr. Kavitha Rao');
    });

    test('HttpCustomiserRepository.askConcierge and HttpStaffAiRepository send and decode clarification, blocks, and actions',
        () async {
      final customiserRepo = HttpCustomiserRepository(dio);
      final askRes = await customiserRepo.askConcierge(
        '40 people playing indoor games',
        history: const [
          {'role': 'user', 'content': 'Need a venue'},
        ],
        confirmedIntent: 'sports_indoor_stadium',
      );
      expect(askRes.isOk, isTrue);
      final askReq = adapter.requests.last;
      expect(askReq.path, '/customiser/ask');
      expect(askReq.uri.toString(), 'http://localhost:8000/api/v1/customiser/ask');
      final askBody = askReq.data as Map<String, dynamic>;
      expect(askBody['query'], '40 people playing indoor games');
      expect(askBody['confirmed_intent'], 'sports_indoor_stadium');
      expect((askBody['history'] as List).length, 1);

      final askDto = askRes.getOrNull!;
      expect(askDto.needsClarification, isTrue);
      expect(askDto.clarifyingQuestions.single.id, 'activity_venue_setup');
      expect(
        askDto.clarifyingQuestions.single.options.single.intent,
        'sports_indoor_stadium',
      );
      expect(askDto.blocks.single['kind'], 'clarification');
      expect(askDto.matches.single.venue.slug, 'indoor-stadium');

      final staffAiRepo = HttpStaffAiRepository(dio);
      final staffAskRes = await staffAiRepo.ask(
        query: 'Verify VH-2026-0412',
        date: DateTime(2026, 2, 14),
        bookingId: 'bk-001',
        history: const [
          {'role': 'user', 'content': 'Hello'},
        ],
      );
      expect(staffAskRes.isOk, isTrue);
      final staffAskReq = adapter.requests.last;
      expect(staffAskReq.path, '/staff/ai/ask');
      expect(
        staffAskReq.uri.toString(),
        'http://localhost:8000/api/v1/staff/ai/ask',
      );
      final staffAskBody = staffAskReq.data as Map<String, dynamic>;
      expect(staffAskBody['date'], '2026-02-14');
      expect(staffAskBody['booking_id'], 'bk-001');
      final staffAskDto = staffAskRes.getOrNull!;
      expect(staffAskDto.source, 'rules');
      expect(staffAskDto.actions.single.route, '/requests/bk-001');
      expect(staffAskDto.verifiedFacts['scheduled_bookings_count'], 2);
      expect(staffAskDto.blocks.single['kind'], 'summary');

      final sumRes = await staffAiRepo.summarize(
        scope: 'day',
        date: DateTime(2026, 2, 14),
      );
      expect(sumRes.isOk, isTrue);
      final sumReq = adapter.requests.last;
      expect(sumReq.path, '/staff/ai/summarize');
      expect(
        sumReq.uri.toString(),
        'http://localhost:8000/api/v1/staff/ai/summarize',
      );
      expect((sumReq.data as Map<String, dynamic>)['scope'], 'day');
      expect((sumReq.data as Map<String, dynamic>)['date'], '2026-02-14');
      final sumDto = sumRes.getOrNull!;
      expect(sumDto.periodLabel, '2026-02-14');
      expect(sumDto.dayHighlights['total_events'], 1);
      expect(sumDto.actions.single.label, 'Open day calendar');
    });
  });
}
