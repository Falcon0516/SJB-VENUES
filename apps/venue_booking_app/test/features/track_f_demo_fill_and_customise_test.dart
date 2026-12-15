import 'dart:convert';
import 'dart:typed_data';

import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
// ignore: depend_on_referenced_packages
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';
import 'package:venue_booking_app/features/auth/auth.dart';
import 'package:venue_booking_app/features/booking_flow/booking_flow.dart';
import 'package:venue_booking_app/features/booking_flow/presentation/widgets/demo_fill_helper.dart';
import 'package:venue_booking_app/features/bookings/data/booking_local_overlay.dart';
import 'package:venue_booking_app/features/customise/customise.dart';
import 'package:venue_booking_app/features/profile/controllers/profile_controller.dart';

import '../test_helpers.dart';

class _ThrowIfGoogleSignInClient implements GoogleOAuthSignInClient {
  @override
  Future<GoogleOAuthTokens> signIn({required String clientId}) {
    throw StateError('Google OAuth SDK must not be invoked by Demo sign-in');
  }

  @override
  Future<void> signOut() async {}
}

class _SpyCustomiserRepository implements CustomiserRepository {
  _SpyCustomiserRepository(this._delegate);

  final FakeApi _delegate;
  final List<({String query, List<Map<String, String>> history, String? intent})>
      calls = [];

  @override
  Future<Result<CustomiserAskResponseDto, AppFailure>> askConcierge(
    String query, {
    List<Map<String, String>> history = const [],
    String? confirmedIntent,
  }) {
    calls.add((
      query: query,
      history: history.map(Map<String, String>.from).toList(),
      intent: confirmedIntent,
    ),);
    return _delegate.askConcierge(
      query,
      history: history,
      confirmedIntent: confirmedIntent,
    );
  }

  @override
  Future<Result<Map<String, dynamic>, AppFailure>> parseDescription(
    String description,
  ) =>
      _delegate.parseDescription(description);

  @override
  Future<Result<List<CustomiserRecommendationDto>, AppFailure>> recommend(
    Map<String, dynamic> answers,
  ) =>
      _delegate.recommend(answers);
}

class _PatchSpyAdapter implements HttpClientAdapter {
  Map<String, dynamic>? capturedPatchBody;
  String? capturedPatchPath;
  bool submitted = false;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final path = options.path;
    if (options.method == 'PATCH' && path.endsWith('/bookings/bk-edit-1')) {
      capturedPatchPath = options.uri.path;
      capturedPatchBody = options.data is Map
          ? (options.data as Map).map((k, v) => MapEntry(k.toString(), v))
          : null;
      return ResponseBody.fromString(
        jsonEncode({'id': 'bk-edit-1', 'status': 'draft'}),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    if (options.method == 'POST' &&
        path.endsWith('/bookings/bk-edit-1/submit')) {
      submitted = true;
      return ResponseBody.fromString(
        jsonEncode({'id': 'bk-edit-1', 'status': 'submitted'}),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    if (options.method == 'GET' && path.endsWith('/bookings/bk-edit-1')) {
      final patchDetails =
          capturedPatchBody?['event_details'] as Map<String, dynamic>?;
      return ResponseBody.fromString(
        jsonEncode({
          'id': 'bk-edit-1',
          'reference_code': 'SJB-2026-EDIT1',
          'venue_id': 'ven-1',
          'venue_name': 'Main Auditorium',
          'title': patchDetails?['title'] ?? 'Edited',
          'renter_name': 'Arjun Mehta',
          'organisation_name': 'SJBIT IEEE Student Branch',
          'starts_at': '2026-12-20T03:30:00Z',
          'ends_at': '2026-12-20T07:30:00Z',
          'attendees': 100,
          'total_payable_paise': 3000000,
          'status': 'submitted',
          'needs_principal': false,
          'created_at': '2026-12-15T00:00:00Z',
          'purpose': 'Updated purpose for edited booking',
          'quote': {
            'lines': <Object>[],
            'taxable_subtotal_paise': 2500000,
            'gst_paise': 450000,
            'deposit_paise': 500000,
            'total_payable_paise': 3450000,
          },
          'checks': <Object>[],
          'events': <Object>[],
        }),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    return ResponseBody.fromString('{}', 404);
  }
}

Widget _wrapWithMaterial({
  required SharedPreferences prefs,
  required Widget child,
  AppEnv? env,
  List<Override> extraOverrides = const [],
}) {
  return ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      tokenStorageProvider.overrideWithValue(MemoryTokenStorage()),
      if (env != null) appEnvProvider.overrideWithValue(env),
      ...extraOverrides,
    ],
    child: MotionPreferencesScope(
      preferences: const MotionPreferences(reduceMotion: true),
      child: MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: child),
      ),
    ),
  );
}

void main() {
  group('Track F: Ordered 5-User Demo Fill Cycling & Isolation', () {
    test('DemoFillCycler peekActivePersona & advanceAndGetPersona cycle 0->1->2->3->4->0',
        () async {
      final prefs = await initMockPrefs();
      expect(DemoFillCycler.peekActivePersona(prefs).name, 'Arjun Mehta');
      expect(prefs.getInt(kDemoUserCycleIndexKey), isNull);

      final expectedNames = <String>[
        'Arjun Mehta',
        'Ananya Rao',
        'Dr. Kavitha Shetty',
        'Vikram Hegde',
        'Meera Kulkarni',
        'Arjun Mehta',
      ];
      final actualNames = <String>[];
      for (var i = 0; i < 6; i++) {
        final persona = await DemoFillCycler.advanceAndGetPersona(prefs);
        actualNames.add(persona.name);
      }
      expect(actualNames, expectedNames);
      expect(prefs.getInt(kDemoUserCycleIndexKey), 1);
    });

    test('buildDemoFillValues cycles deterministically across 5 persona-aligned presets',
        () async {
      final prefs = await initMockPrefs();
      const draft = BookingDraft(
        venueId: 'ven-1',
        venueSlug: 'main-auditorium',
        venueName: 'Main Auditorium',
        venueCapacity: 1000,
        bookingMode: BookingMode.request,
        selectedDateIso: '2026-12-20',
      );

      final seenBillingNames = <String>[];
      for (var i = 0; i < 6; i++) {
        final values = buildDemoFillValues(draft, prefs: prefs);
        seenBillingNames.add(values.billingName);
        expect(Validators.gstin(values.billingGstin), isNull);
      }
      expect(seenBillingNames, <String>[
        'SJBIT IEEE Student Branch',
        'Kengeri Fine Arts Collective',
        'CSE Research & Dev Forum',
        'Bengaluru District Sports Academy',
        'Rotary Club of Kengeri',
        'SJBIT IEEE Student Branch',
      ]);
    });

    testWidgets(
        'LoginPage shows Use demo account in live local dev mode, bypasses Google OAuth SDK, and cycles all 5 personas',
        (tester) async {
      final prefs = await initMockPrefs();
      final fakeApi = FakeApi();
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          tokenStorageProvider.overrideWithValue(MemoryTokenStorage()),
          appEnvProvider.overrideWithValue(
            const AppEnv(
              apiBaseUrl: 'http://127.0.0.1:8000/api/v1',
              environment: AppEnvMode.local,
              authMode: AuthMode.dev,
              useFakeApi: false,
              googleOauthClientId: 'configured-client-id',
            ),
          ),
          apiConfigProvider.overrideWithValue(
            const ApiConfig(
              baseUrl: 'http://127.0.0.1:8000/api/v1',
              enableDebugLogs: false,
            ),
          ),
          authRepositoryProvider.overrideWithValue(fakeApi),
          profileRepositoryProvider.overrideWithValue(fakeApi),
          bookingsRepositoryProvider.overrideWithValue(fakeApi),
          googleSignInClientProvider.overrideWithValue(
            _ThrowIfGoogleSignInClient(),
          ),
        ],
      );
      addTearDown(container.dispose);

      final router = GoRouter(
        initialLocation: '/login',
        routes: [
          GoRoute(
            path: '/login',
            builder: (_, __) => const LoginPage(),
          ),
          GoRoute(
            path: '/explore',
            builder: (_, __) => const Scaffold(body: Text('EXPLORE')),
          ),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MotionPreferencesScope(
            preferences: const MotionPreferences(reduceMotion: true),
            child: MaterialApp.router(
              theme: AppTheme.light(),
              routerConfig: router,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Use demo account'), findsOneWidget);

      final signedInNames = <String>[];
      for (var i = 0; i < 5; i++) {
        router.go('/login');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Use demo account'));
        await tester.pumpAndSettle();

        final user = container.read(effectiveRenterUserProvider);
        expect(user, isNotNull);
        signedInNames.add(user!.name);
        expect(
          container.read(profileControllerProvider).profile.name,
          user.name,
        );
      }

      expect(signedInNames, <String>[
        'Arjun Mehta',
        'Ananya Rao',
        'Dr. Kavitha Shetty',
        'Vikram Hegde',
        'Meera Kulkarni',
      ]);
    });

    testWidgets(
        'PhoneLoginPage, EmailLoginPage, and OtpVerificationPage Demo fill buttons cycle personas & dev OTP cleanly',
        (tester) async {
      final prefs = await initMockPrefs();
      const liveDevEnv = AppEnv(
        apiBaseUrl: 'http://127.0.0.1:8000/api/v1',
        environment: AppEnvMode.local,
        authMode: AuthMode.dev,
        useFakeApi: false,
      );

      // 1. PhoneLoginPage cycles 10-digit phones across personas
      await tester.pumpWidget(
        _wrapWithMaterial(
          prefs: prefs,
          env: liveDevEnv,
          child: const PhoneLoginPage(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Demo fill'));
      await tester.pumpAndSettle();
      expect(find.text('9900000001'), findsOneWidget);

      await tester.tap(find.text('Demo fill'));
      await tester.pumpAndSettle();
      expect(find.text('9900000002'), findsOneWidget);

      // 2. EmailLoginPage continues cycling to index 2 (Dr. Kavitha Shetty)
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await tester.pumpWidget(
        _wrapWithMaterial(
          prefs: prefs,
          env: liveDevEnv,
          child: const EmailLoginPage(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Demo fill'));
      await tester.pumpAndSettle();
      expect(find.text('renter.cse@example.com'), findsOneWidget);
      expect(find.text('SjbRenter@2026!'), findsOneWidget);

      // 3. OtpVerificationPage shows Demo fill in live dev mode and fills 123456
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await tester.pumpWidget(
        _wrapWithMaterial(
          prefs: prefs,
          env: liveDevEnv,
          child: const OtpVerificationPage(
            channel: OtpChannel.phone,
            identifier: '+919900000001',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Demo fill'), findsOneWidget);
      await tester.tap(find.text('Demo fill'));
      await tester.pumpAndSettle();
      expect(
        find.text('Dev OTP 123456 filled — tap Verify and continue.'),
        findsOneWidget,
      );

      // 4. Production hides Demo fill on PhoneLoginPage, EmailLoginPage, and OtpVerificationPage
      const prodEnv = AppEnv(
        apiBaseUrl: 'https://venues.sjbit.edu.in/api/v1',
        environment: AppEnvMode.production,
        authMode: AuthMode.firebase,
        useFakeApi: false,
      );
      for (final page in const <Widget>[
        PhoneLoginPage(),
        EmailLoginPage(),
        OtpVerificationPage(
          channel: OtpChannel.phone,
          identifier: '+919900000001',
        ),
      ]) {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        await tester.pumpWidget(
          _wrapWithMaterial(prefs: prefs, env: prodEnv, child: page),
        );
        await tester.pumpAndSettle();
        expect(find.text('Demo fill'), findsNothing);
      }
    });

    test('BookingFlowService PATCH /bookings/{id} sends title alongside event_name',
        () async {
      final prefs = await initMockPrefs();
      final adapter = _PatchSpyAdapter();
      final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8000/api/v1'))
        ..httpClientAdapter = adapter;

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          tokenStorageProvider.overrideWithValue(MemoryTokenStorage()),
          apiConfigProvider.overrideWithValue(
            const ApiConfig(
              baseUrl: 'http://127.0.0.1:8000/api/v1',
              useFakeApi: false,
            ),
          ),
          dioProvider.overrideWithValue(dio),
        ],
      );
      addTearDown(container.dispose);

      const draft = BookingDraft(
        venueId: 'ven-1',
        venueSlug: 'main-auditorium',
        venueName: 'Main Auditorium',
        venueCapacity: 1000,
        bookingMode: BookingMode.request,
        selectedDateIso: '2026-12-20',
        editingBookingId: 'bk-edit-1',
        expectedVersion: 2,
        eventName: 'Edited Conclave Title',
        purpose: 'Updated purpose description for approval.',
        billingName: 'SJBIT IEEE Student Branch',
        billingGstin: '29AABCS1429B1ZS',
        acceptedTerms: true,
        acceptedCancellationPolicy: true,
      );

      final res = await container
          .read(bookingFlowServiceProvider)
          .submitBooking(draft: draft, idempotencyKey: 'idem-edit-1');
      expect(res.isOk, isTrue);
      expect(adapter.submitted, isTrue);
      expect(adapter.capturedPatchPath, '/api/v1/bookings/bk-edit-1');
      final details =
          adapter.capturedPatchBody!['event_details'] as Map<String, dynamic>;
      expect(details['title'], 'Edited Conclave Title');
      expect(details['event_name'], 'Edited Conclave Title');
    });

    test('BookingLocalOverlayNotifier isolates cached bookings & reviews by userId and clears on sign-out',
        () async {
      final prefs = await initMockPrefs();
      final fakeApi = FakeApi();
      final detailA = (await fakeApi.getBookingDetail('bk-002')).getOrNull!;
      final detailB = (await fakeApi.getBookingDetail('bk-009')).getOrNull!;

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          tokenStorageProvider.overrideWithValue(MemoryTokenStorage()),
        ],
      );
      addTearDown(container.dispose);

      // User A signs in and caches booking + review
      container.read(authControllerProvider.notifier).state = const AuthState(
        status: AuthStatus.authenticated,
        user: AuthUserDto(
          id: 'usr-renter-001',
          name: 'Arjun Mehta',
          email: 'renter.org@example.com',
          roleType: UserRoleType.renter,
          isVerified: true,
          locale: 'en',
        ),
      );
      container.read(bookingLocalOverlayProvider.notifier)
        ..cacheDetail(detailA)
        ..recordReview(detailA.summary.id, 5, 'Great hall');

      expect(
        prefs.getString(cachedBookingsStorageKeyForUser('usr-renter-001')),
        contains(detailA.summary.id),
      );
      expect(
        prefs.getString(cachedReviewsStorageKeyForUser('usr-renter-001')),
        contains('Great hall'),
      );
      expect(
        container.read(bookingLocalOverlayProvider).cachedById.keys,
        contains(detailA.summary.id),
      );

      // Switch to User B -> must NOT leak User A's cached booking or review
      container.read(authControllerProvider.notifier).state = const AuthState(
        status: AuthStatus.authenticated,
        user: AuthUserDto(
          id: 'usr-renter-002',
          name: 'Ananya Rao',
          email: 'renter.person@example.com',
          roleType: UserRoleType.renter,
          isVerified: true,
          locale: 'en',
        ),
      );
      expect(
        container.read(bookingLocalOverlayProvider).cachedById,
        isEmpty,
      );
      expect(
        container.read(bookingLocalOverlayProvider).reviewsByBookingId,
        isEmpty,
      );

      // User B caches their own booking
      container.read(bookingLocalOverlayProvider.notifier).cacheDetail(detailB);
      expect(
        container.read(bookingLocalOverlayProvider).cachedById.keys,
        equals(<String>[detailB.summary.id]),
      );

      // Switch back to User A -> User A's own cached booking & review restore
      container.read(authControllerProvider.notifier).state = const AuthState(
        status: AuthStatus.authenticated,
        user: AuthUserDto(
          id: 'usr-renter-001',
          name: 'Arjun Mehta',
          email: 'renter.org@example.com',
          roleType: UserRoleType.renter,
          isVerified: true,
          locale: 'en',
        ),
      );
      expect(
        container.read(bookingLocalOverlayProvider).cachedById.keys,
        equals(<String>[detailA.summary.id]),
      );
      expect(
        container
            .read(bookingLocalOverlayProvider)
            .reviewsByBookingId[detailA.summary.id]
            ?.comment,
        'Great hall',
      );

      // Sign out -> clears signed-out user's cache cleanly
      container.read(authControllerProvider.notifier).state =
          const AuthState.signedOut();
      expect(
        container.read(bookingLocalOverlayProvider).cachedById,
        isEmpty,
      );
      expect(
        prefs.getString(cachedBookingsStorageKeyForUser('usr-renter-001')),
        isNull,
      );
      expect(
        prefs.getString(cachedReviewsStorageKeyForUser('usr-renter-001')),
        isNull,
      );
    });
  });

  group('Track F: Renter AI Structured Blocks & Interactive Clarifications', () {
    testWidgets(
        'CustomisePage renders AiStructuredResponseView for "indoor stadium" clarification and resolves after inline "60 people will be playing" reply',
        (tester) async {
      final prefs = await initMockPrefs();
      final spyRepo = _SpyCustomiserRepository(FakeApi());

      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      String? openedSlug;
      String? bookedSlug;
      BookingPrefillData? bookedPrefill;

      await tester.pumpWidget(
        _wrapWithMaterial(
          prefs: prefs,
          extraOverrides: [
            customiserRepositoryProvider.overrideWithValue(spyRepo),
          ],
          child: CustomisePage(
            onOpenVenueDetail: (slug) => openedSlug = slug,
            onOpenVenueBooking: (slug, prefill) {
              bookedSlug = slug;
              bookedPrefill = prefill;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Ask ambiguous query: "indoor stadium"
      await tester.enterText(find.byType(TextField).first, 'indoor stadium');
      await tester.tap(find.text('Ask & Find Venues'));
      await tester.pumpAndSettle();

      expect(spyRepo.calls.length, 1);
      expect(spyRepo.calls.first.query, 'indoor stadium');
      expect(spyRepo.calls.first.history, isEmpty);

      // Prominent Clarification block via AiStructuredResponseView + inline reply field
      expect(find.byType(AiStructuredResponseView), findsOneWidget);
      expect(find.text('Confirmation needed'), findsWidgets);
      expect(
        find.textContaining('Indoor Sports / Badminton -> Indoor Stadium'),
        findsOneWidget,
      );
      expect(
        find.text('Or reply directly with your confirmation'),
        findsOneWidget,
      );

      // 2. Submit inline follow-up reply: "60 people will be playing"
      final replyField = find.descendant(
        of: find.byType(CustomiseAskResultsView),
        matching: find.byType(TextField),
      );
      await tester.scrollUntilVisible(
        replyField,
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.enterText(replyField, '60 people will be playing');
      final confirmBtn = find.text('Confirm');
      await tester.scrollUntilVisible(
        confirmBtn,
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(confirmBtn);
      await tester.pumpAndSettle();

      expect(spyRepo.calls.length, 2);
      expect(spyRepo.calls[1].query, '60 people will be playing');
      expect(spyRepo.calls[1].history.length, 2);
      expect(spyRepo.calls[1].history[0]['role'], 'user');
      expect(spyRepo.calls[1].history[0]['content'], 'indoor stadium');
      expect(spyRepo.calls[1].history[1]['role'], 'assistant');

      // Clarification is resolved; Indoor Stadium is recommended for 60 players
      expect(find.text('Or reply directly with your confirmation'), findsNothing);
      expect(find.text('Indoor Stadium'), findsWidgets);

      final openBtn = find.text('Open Indoor Stadium →');
      await tester.scrollUntilVisible(
        openBtn,
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(openBtn);
      await tester.pumpAndSettle();
      expect(openedSlug, 'indoor-stadium');

      final bookBtn = find.text('Book Now →').first;
      await tester.scrollUntilVisible(
        bookBtn,
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(bookBtn);
      await tester.pumpAndSettle();
      expect(bookedSlug, 'indoor-stadium');
      expect(bookedPrefill?.attendees, 60);
    });

    testWidgets(
        'Clicking clarification option chip calls answerClarification with confirmedIntent & multi-turn history',
        (tester) async {
      final prefs = await initMockPrefs();
      final spyRepo = _SpyCustomiserRepository(FakeApi());

      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _wrapWithMaterial(
          prefs: prefs,
          extraOverrides: [
            customiserRepositoryProvider.overrideWithValue(spyRepo),
          ],
          child: CustomisePage(
            onOpenVenueBooking: (_, __) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.text('Indoor stadium for 60 people who will be playing'),
      );
      await tester.pumpAndSettle();

      expect(spyRepo.calls.length, 1);
      final optionFinder =
          find.text('~60 players for Indoor Sports / Badminton -> Indoor Stadium');
      await tester.scrollUntilVisible(
        optionFinder,
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(optionFinder, findsOneWidget);

      await tester.tap(optionFinder);
      await tester.pumpAndSettle();

      expect(spyRepo.calls.length, 2);
      expect(spyRepo.calls[1].intent, 'sports_indoor_stadium');
      expect(spyRepo.calls[1].history.length, 2);
      expect(find.text('Or reply directly with your confirmation'), findsNothing);
      expect(find.text('Best match'), findsOneWidget);
    });

    testWidgets(
        'CustomiseAskResultsView falls back cleanly to AiBlockParser.fromMarkdown when blocks is empty',
        (tester) async {
      final prefs = await initMockPrefs();
      const response = CustomiserAskResponseDto(
        answer:
            '### Indoor Stadium Guidance\n'
            '• **Capacity:** Up to 800 spectators and players.\n'
            '• **Footwear:** Non-marking athletic shoes only.',
        source: 'llm',
      );

      await tester.pumpWidget(
        _wrapWithMaterial(
          prefs: prefs,
          child: SingleChildScrollView(
            child: CustomiseAskResultsView(
              response: response,
              onOpenVenueDetail: (_) {},
              onBookVenue: (_, __) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AiStructuredResponseView), findsOneWidget);
      expect(find.text('Indoor Stadium Guidance'), findsOneWidget);
      expect(
        find.textContaining('Capacity:', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining('Up to 800 spectators', findRichText: true),
        findsOneWidget,
      );
      expect(find.textContaining('**', findRichText: true), findsNothing);
      expect(find.textContaining('###', findRichText: true), findsNothing);
    });
  });
}
