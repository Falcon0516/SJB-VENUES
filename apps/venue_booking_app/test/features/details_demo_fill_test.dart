import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';
import 'package:venue_booking_app/features/booking_flow/booking_flow.dart';
import 'package:venue_booking_app/features/booking_flow/presentation/widgets/demo_fill_helper.dart';

class _TestMemoryTokenStorage implements TokenStorage {
  StoredTokens? _tokens;

  @override
  Future<void> clear() async => _tokens = null;

  @override
  Future<String?> readAccessToken() async => _tokens?.accessToken;

  @override
  Future<String?> readRefreshToken() async => _tokens?.refreshToken;

  @override
  Future<void> saveTokens(StoredTokens tokens) async => _tokens = tokens;
}

class _DirectHttpOverrides extends HttpOverrides {}

@immutable
class _CapturedUpload {
  const _CapturedUpload({
    required this.kind,
    required this.fileName,
    required this.contentType,
    required this.byteCount,
  });

  final String kind;
  final String fileName;
  final String contentType;
  final int byteCount;
}

Future<void> _pumpSettleSafe(WidgetTester tester, {int ticks = 12}) async {
  for (var i = 0; i < ticks; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() condition, {
  int maxTries = 80,
}) async {
  for (var i = 0; i < maxTries; i++) {
    await tester.pump(const Duration(milliseconds: 30));
    if (condition()) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
  }
  await tester.pump();
}

Future<_CapturedUpload> _parseMultipartUpload(HttpRequest req) async {
  final rawBytes = <int>[];
  await for (final chunk in req) {
    rawBytes.addAll(chunk);
  }
  final boundary = req.headers.contentType?.parameters['boundary'];
  if (boundary == null || boundary.isEmpty) {
    throw const FormatException('Missing multipart boundary.');
  }

  final rawText = latin1.decode(rawBytes);
  final segments = rawText.split('--$boundary');

  var kind = '';
  var fileName = '';
  var contentType = '';
  var byteCount = 0;

  for (final segment in segments) {
    if (segment.isEmpty || segment.startsWith('--')) continue;
    var trimmed = segment;
    if (trimmed.startsWith('\r\n')) {
      trimmed = trimmed.substring(2);
    }
    if (trimmed.endsWith('\r\n')) {
      trimmed = trimmed.substring(0, trimmed.length - 2);
    }
    final headerEnd = trimmed.indexOf('\r\n\r\n');
    if (headerEnd < 0) continue;

    final headers = trimmed.substring(0, headerEnd);
    final body = trimmed.substring(headerEnd + 4);
    final nameMatch = RegExp(
      'name="([^"]+)"',
      caseSensitive: false,
    ).firstMatch(headers);
    final fieldName = nameMatch?.group(1);

    if (fieldName == 'kind') {
      kind = body.trim();
    } else if (fieldName == 'file') {
      final fileMatch = RegExp(
        'filename="([^"]+)"',
        caseSensitive: false,
      ).firstMatch(headers);
      final typeMatch = RegExp(
        r'^content-type:\s*([^\r\n;]+)',
        multiLine: true,
        caseSensitive: false,
      ).firstMatch(headers);
      fileName = fileMatch?.group(1) ?? '';
      contentType = typeMatch?.group(1)?.trim().toLowerCase() ?? '';
      byteCount = body.length;
    }
  }

  return _CapturedUpload(
    kind: kind,
    fileName: fileName,
    contentType: contentType,
    byteCount: byteCount,
  );
}

Widget _wrapBookingApp({
  required SharedPreferences prefs,
  required Widget home,
  required AppEnv env,
  ApiConfig? apiConfig,
  Size viewport = const Size(430, 932),
}) {
  return ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      tokenStorageProvider.overrideWithValue(_TestMemoryTokenStorage()),
      appEnvProvider.overrideWithValue(env),
      if (apiConfig != null) apiConfigProvider.overrideWithValue(apiConfig),
    ],
    child: MotionPreferencesScope(
      preferences: const MotionPreferences(),
      child: MediaQuery(
        data: MediaQueryData(size: viewport),
        child: MaterialApp(
          theme: AppTheme.light(isDesktop: viewport.width >= 1024),
          home: home,
        ),
      ),
    ),
  );
}

BookingDraft _sampleDraft({
  int venueCapacity = 1000,
  SeatingLayout layout = SeatingLayout.theatre,
}) {
  return BookingDraft(
    venueId: 'ven-1',
    venueSlug: 'main-auditorium',
    venueName: 'Main Auditorium',
    venueCapacity: venueCapacity,
    bookingMode: BookingMode.request,
    selectedDateIso: '2026-12-20',
    layout: layout,
  );
}

void main() {
  group('buildDemoFillValues unit tests', () {
    test(
      'generates layout-calibrated attendees, valid GSTIN, Karnataka state code, and non-empty strings across seeds and layouts',
      () {
        const capacities = <int>[1000, 120, 2];
        const layouts = <SeatingLayout>[
          SeatingLayout.cabaret,
          SeatingLayout.theatre,
        ];

        for (final capacity in capacities) {
          for (final layout in layouts) {
            final draft = _sampleDraft(
              venueCapacity: capacity,
              layout: layout,
            );
            for (var seed = 0; seed < 20; seed++) {
              final values = buildDemoFillValues(
                draft,
                random: math.Random(seed),
              );

              expect(values.attendees, greaterThanOrEqualTo(1));
              expect(
                values.attendees,
                lessThanOrEqualTo(draft.effectiveLayoutCapacity),
              );
              expect(values.eventName.trim().length, greaterThanOrEqualTo(3));
              expect(values.purpose.trim().length, greaterThanOrEqualTo(10));
              expect(Validators.gstin(values.billingGstin), isNull);
              expect(values.billingStateCode, '29');
            }
          }
        }

        final cabaretValues = buildDemoFillValues(
          _sampleDraft(layout: SeatingLayout.cabaret),
          random: math.Random(0),
        );
        final theatreValues = buildDemoFillValues(
          _sampleDraft(),
          random: math.Random(0),
        );
        expect(cabaretValues.attendees, 240);
        expect(theatreValues.attendees, 600);
        expect(cabaretValues.attendees, lessThan(theatreValues.attendees));
      },
    );
  });

  group('DetailsStep Demo Fill widget & HTTP integration tests', () {
    testWidgets(
      'FakeApi end-to-end Step 3 Demo fill attaches both image documents and Continue advances cleanly to Step 4 Review',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();

        await tester.binding.setSurfaceSize(const Size(430, 932));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          _wrapBookingApp(
            prefs: prefs,
            env: const AppEnv(
              apiBaseUrl: 'http://localhost:8080/api/v1',
              environment: AppEnvMode.local,
              authMode: AuthMode.dev,
              useFakeApi: true,
            ),
            apiConfig: const ApiConfig(
              baseUrl: 'http://localhost:8080/api/v1',
              enableDebugLogs: false,
            ),
            home: BookingFlowPage(
              venueSlug: 'main-auditorium',
              onBack: () {},
              onOpenPayment: (_) {},
              onViewBooking: (_) {},
              onBackToExplore: () {},
            ),
          ),
        );
        await _pumpSettleSafe(tester, ticks: 16);

        final container = ProviderScope.containerOf(
          tester.element(find.byType(BookingFlowPage)),
        );
        await container.read(authControllerProvider.notifier).signInWithGoogle();
        await _pumpSettleSafe(tester);

        // Step 1 -> Step 2 -> Step 3
        expect(find.text('Choose date and slot'), findsOneWidget);
        await tester.tap(find.text('Continue'));
        await _pumpSettleSafe(tester);

        expect(find.text('Seating layout'), findsOneWidget);
        await tester.tap(find.text('Continue'));
        await _pumpSettleSafe(tester);

        expect(find.text('Event details'), findsOneWidget);
        expect(find.text('Demo fill'), findsOneWidget);

        await tester.tap(find.text('Demo fill'));
        await _pumpUntil(tester, () {
          final docs = container.read(bookingDraftControllerProvider).draft?.documents ??
              const <DraftDocumentItem>[];
          return docs.length == 2 && docs.every((d) => d.isComplete);
        });
        await _pumpSettleSafe(tester);

        final draft = container.read(bookingDraftControllerProvider).draft!;
        expect(draft.isDetailsValid, isTrue);

        final orgLetter = draft.documents
            .where((d) => d.kind == DocumentKind.orgLetter)
            .single;
        final idProof = draft.documents
            .where((d) => d.kind == DocumentKind.idProof)
            .single;

        for (final doc in <DraftDocumentItem>[orgLetter, idProof]) {
          expect(doc.isComplete, isTrue);
          expect(doc.errorMessage, isNull);
          expect(doc.previewBytes, isNotNull);
          expect(doc.previewBytes, isNotEmpty);
          expect(
            doc.contentType,
            anyOf('image/webp', 'image/png'),
          );
        }

        expect(find.byTooltip('Preview document'), findsNWidgets(2));
        expect(find.byTooltip('Remove document'), findsNWidgets(2));
        expect(
          find.text('Demo event details and supporting documents filled.'),
          findsOneWidget,
        );

        // Allow the 4 s success toast to dismiss so the bottom StickyActionBar Continue button is unobstructed.
        await tester.pump(const Duration(seconds: 5));
        await _pumpSettleSafe(tester);

        // Tapping Continue advances directly to Step 4 Review without validation warnings.
        await tester.tap(find.text('Continue'));
        await _pumpSettleSafe(tester, ticks: 16);

        expect(
          container.read(bookingDraftControllerProvider).draft?.currentStep,
          3,
        );
        expect(find.byType(ReviewStepView), findsOneWidget);
        expect(find.text('Review'), findsOneWidget);
        expect(find.text('Price breakdown'), findsOneWidget);
        expect(find.text('Submit request'), findsOneWidget);
        expect(
          find.textContaining('Complete event title, purpose'),
          findsNothing,
        );
      },
    );

    testWidgets(
      'Live HTTP /me/documents/upload with USE_FAKE_API=false sequentially uploads org_letter and id_proof images cleanly',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();

        final server = (await tester.runAsync(
          () => HttpServer.bind(InternetAddress.loopbackIPv4, 0),
        ))!;

        final requestedPaths = <String>[];
        final capturedUploads = <_CapturedUpload>[];
        final uploadLifecycle = <String>[];
        var activeUploads = 0;
        var maxConcurrentUploads = 0;

        await tester.runAsync(() async {
          server.listen((HttpRequest req) async {
            requestedPaths.add('${req.method} ${req.uri.path}');
            req.response.persistentConnection = false;

            if (req.method == 'GET' &&
                req.uri.path == '/api/v1/venues/main-auditorium') {
              req.response
                ..statusCode = HttpStatus.ok
                ..headers.contentType = ContentType.json
                ..write(
                  jsonEncode({
                    'id': 'ven-1',
                    'slug': 'main-auditorium',
                    'name': 'Main Auditorium',
                    'category': 'auditorium',
                    'description': 'Flagship campus auditorium',
                    'capacity': 1000,
                    'location_text': 'Block A',
                    'booking_mode': 'request',
                    'status': 'active',
                    'rules_text': 'Follow campus quiet hours.',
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
                      },
                    ],
                    'addons': <Object>[],
                  }),
                );
              await req.response.close();
              return;
            }

            if (req.method == 'GET' &&
                req.uri.path == '/api/v1/settings/public') {
              req.response
                ..statusCode = HttpStatus.ok
                ..headers.contentType = ContentType.json
                ..write(
                  jsonEncode({
                    'booking.advance_window_days': 45,
                    'booking.min_lead_hours': 24,
                    'booking.max_duration_hours': 72,
                    'booking.hold_minutes': 15,
                    'booking.payment_deadline_hours': 24,
                    'contact.admin': {
                      'phones': ['+91 80 2861 2445'],
                      'email': 'venues@sjbit.edu.in',
                    },
                    'branding': {
                      'institution_name': 'SJB Institute of Technology',
                    },
                    'flags.ai_customiser_enabled': true,
                    'flags.instant_booking_enabled': true,
                    'flags.maintenance_mode': false,
                  }),
                );
              await req.response.close();
              return;
            }

            if (req.method == 'GET' &&
                req.uri.path == '/api/v1/venues/ven-1/availability') {
              req.response
                ..statusCode = HttpStatus.ok
                ..headers.contentType = ContentType.json
                ..write(jsonEncode({'days': <Object>[]}));
              await req.response.close();
              return;
            }

            if (req.method == 'POST' &&
                req.uri.path == '/api/v1/pricing/quote') {
              req.response
                ..statusCode = HttpStatus.ok
                ..headers.contentType = ContentType.json
                ..write(
                  jsonEncode({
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
                    'subtotal_paise': 3200000,
                    'tax_paise': 576000,
                    'deposit_paise': 500000,
                    'total_paise': 4276000,
                  }),
                );
              await req.response.close();
              return;
            }

            if (req.method == 'GET' && req.uri.path == '/api/v1/contact') {
              req.response
                ..statusCode = HttpStatus.ok
                ..headers.contentType = ContentType.json
                ..write(
                  jsonEncode({
                    'phones': ['+91 80 2861 2445'],
                    'email': 'venues@sjbit.edu.in',
                    'callback_hours': 'Mon-Sat · 9:30 am to 4:30 pm IST',
                    'meeting_link_template':
                        'https://meet.sjbit.edu.in/atrium-desk/{slot_id}',
                    'auto_reply':
                        'Campus Administration responds within 2 working hours.',
                    'meeting_slots': [
                      {
                        'id': 'slot-morning-10',
                        'label': 'Tomorrow · 10:30 am IST',
                        'window_label': '10:30 am - 10:45 am IST',
                      },
                    ],
                  }),
                );
              await req.response.close();
              return;
            }

            if (req.method == 'POST' &&
                req.uri.path == '/api/v1/me/documents/upload') {
              activeUploads += 1;
              if (activeUploads > maxConcurrentUploads) {
                maxConcurrentUploads = activeUploads;
              }
              final captured = await _parseMultipartUpload(req);
              uploadLifecycle.add('start:${captured.kind}');
              capturedUploads.add(captured);
              final docId = 'doc-live-${capturedUploads.length}';
              uploadLifecycle.add('end:${captured.kind}');
              activeUploads -= 1;

              req.response
                ..statusCode = HttpStatus.created
                ..headers.contentType = ContentType.json
                ..write(
                  jsonEncode({
                    'id': docId,
                    'kind': captured.kind,
                    'filename': captured.fileName,
                    'mime': captured.contentType,
                    'size': captured.byteCount,
                    'status': 'pending',
                    'verified': false,
                    'preview_url': '/api/v1/me/documents/$docId/download',
                    'created_at': '2026-12-13T07:00:00Z',
                  }),
                );
              await req.response.close();
              return;
            }

            req.response.statusCode = HttpStatus.notFound;
            await req.response.close();
          });
        });

        try {
          await HttpOverrides.runZoned(
            () async {
              await tester.binding.setSurfaceSize(const Size(430, 932));
              addTearDown(() => tester.binding.setSurfaceSize(null));

              final baseUrl = 'http://127.0.0.1:${server.port}/api/v1';

              await tester.pumpWidget(
                _wrapBookingApp(
                  prefs: prefs,
                  env: AppEnv(
                    apiBaseUrl: baseUrl,
                    environment: AppEnvMode.local,
                    authMode: AuthMode.dev,
                    useFakeApi: false,
                  ),
                  apiConfig: ApiConfig(
                    baseUrl: baseUrl,
                    useFakeApi: false,
                    enableDebugLogs: false,
                  ),
                  home: BookingFlowPage(
                    venueSlug: 'main-auditorium',
                    onBack: () {},
                    onOpenPayment: (_) {},
                    onViewBooking: (_) {},
                    onBackToExplore: () {},
                  ),
                ),
              );

              await _pumpUntil(
                tester,
                () => find.text('Choose date and slot').evaluate().isNotEmpty,
              );
              final container = ProviderScope.containerOf(
                tester.element(find.byType(BookingFlowPage)),
              );
              await _pumpUntil(
                tester,
                () =>
                    container.read(bookingDraftControllerProvider).quote !=
                    null,
              );
              await _pumpSettleSafe(tester);

              // Step 1 -> Step 2 -> Step 3
              await tester.tap(find.text('Continue'));
              await _pumpSettleSafe(tester);
              expect(find.text('Seating layout'), findsOneWidget);

              await tester.tap(find.text('Continue'));
              await _pumpSettleSafe(tester);
              expect(find.text('Event details'), findsOneWidget);
              expect(find.text('Demo fill'), findsOneWidget);
              expect(find.text('Use sample'), findsNothing);

              await tester.tap(find.text('Demo fill'));
              await _pumpUntil(tester, () {
                final docs = container
                        .read(bookingDraftControllerProvider)
                        .draft
                        ?.documents ??
                    const <DraftDocumentItem>[];
                return capturedUploads.length == 2 &&
                    docs.length == 2 &&
                    docs.every((d) => d.isComplete) &&
                    find.text('Demo fill').evaluate().isNotEmpty;
              });
              await _pumpSettleSafe(tester);

              expect(
                requestedPaths,
                containsAll(<String>[
                  'GET /api/v1/venues/main-auditorium',
                  'GET /api/v1/settings/public',
                  'GET /api/v1/venues/ven-1/availability',
                  'POST /api/v1/pricing/quote',
                  'GET /api/v1/contact',
                  'POST /api/v1/me/documents/upload',
                ]),
              );
              expect(maxConcurrentUploads, 1);
              expect(uploadLifecycle, <String>[
                'start:org_letter',
                'end:org_letter',
                'start:id_proof',
                'end:id_proof',
              ]);
              expect(capturedUploads.length, 2);
              expect(capturedUploads[0].kind, 'org_letter');
              expect(
                capturedUploads[0].contentType,
                anyOf('image/webp', 'image/png'),
              );
              expect(capturedUploads[0].byteCount, greaterThan(0));
              expect(capturedUploads[1].kind, 'id_proof');
              expect(
                capturedUploads[1].contentType,
                anyOf('image/webp', 'image/png'),
              );
              expect(capturedUploads[1].byteCount, greaterThan(0));

              final draft =
                  container.read(bookingDraftControllerProvider).draft!;
              expect(draft.isDetailsValid, isTrue);
              expect(draft.documents.length, 2);
              for (final doc in draft.documents) {
                expect(doc.errorMessage, isNull);
                expect(doc.isComplete, isTrue);
                expect(doc.previewBytes, isNotNull);
                expect(doc.previewBytes, isNotEmpty);
                expect(
                  doc.publicUrl,
                  startsWith('http://127.0.0.1:${server.port}/api/v1/me/documents/'),
                );
              }

              expect(find.byTooltip('Preview document'), findsNWidgets(2));
              expect(find.byTooltip('Remove document'), findsNWidgets(2));
            },
            createHttpClient: (SecurityContext? ctx) =>
                _DirectHttpOverrides().createHttpClient(ctx),
          );
        } finally {
          await tester.runAsync(() => server.close(force: true));
          await tester.pump(const Duration(seconds: 5));
        }
      },
    );

    testWidgets(
      'Production guard hides Demo fill button when appEnvProvider is AppEnvMode.production',
      (tester) async {
        final draft = _sampleDraft();
        SharedPreferences.setMockInitialValues(<String, Object>{
          bookingDraftStorageKeyForUser(null): draft.encode(),
        });
        final prefs = await SharedPreferences.getInstance();

        await tester.binding.setSurfaceSize(const Size(430, 932));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          _wrapBookingApp(
            prefs: prefs,
            env: const AppEnv(
              apiBaseUrl: 'https://venues.sjbit.edu.in/api/v1',
              environment: AppEnvMode.production,
              authMode: AuthMode.firebase,
              useFakeApi: false,
            ),
            home: const Scaffold(
              body: SingleChildScrollView(
                child: DetailsStepView(),
              ),
            ),
          ),
        );
        await _pumpSettleSafe(tester);

        expect(find.text('Event details'), findsOneWidget);
        expect(find.text('Demo fill'), findsNothing);
      },
    );
  });
}
