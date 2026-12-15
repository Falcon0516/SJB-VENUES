import 'dart:convert';
import 'dart:typed_data';

import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:staff_console/bootstrap/app_bootstrap.dart';
import 'package:staff_console/features/ai_assistant/principal_ai_panel.dart';
import 'package:staff_console/features/ai_assistant/principal_ai_screen.dart';
import 'package:staff_console/features/approvals_mobile/presentation/mobile_companion_screen.dart';
import 'package:staff_console/features/dashboard/presentation/staff_dashboard_screen.dart';
import 'package:staff_console/features/shell/data/http_staff_console_repository.dart';
import 'package:staff_console/features/shell/data/staff_console_repository.dart';
import 'package:staff_console/features/shell/domain/staff_console_models.dart';
import 'package:staff_console/features/shell/presentation/staff_shell.dart';
import 'package:staff_console/l10n/app_localizations.dart';
import 'package:staff_console/router/app_router.dart';

import 'qa/staff_test_harness.dart';

Future<void> _pumpWithOverrides(
  WidgetTester tester, {
  required Widget child,
  required AuthState authState,
  List<Override> extraOverrides = const [],
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  tester.view.physicalSize = const Size(1280, 960);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view
      ..resetPhysicalSize()
      ..resetDevicePixelRatio();
  });

  final container = ProviderContainer(
    overrides: [
      appEnvProvider.overrideWithValue(
        const AppEnv(
          environment: AppEnvMode.local,
          authMode: AuthMode.dev,
          apiBaseUrl: 'http://localhost:8000/api/v1',
          useFakeApi: true,
        ),
      ),
      staffSharedPreferencesProvider.overrideWithValue(prefs),
      tokenStorageProvider.overrideWithValue(MemoryTokenStorage()),
      authControllerProvider.overrideWith(() => StubAuthController(authState)),
      ...extraOverrides,
    ],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MotionPreferencesScope(
        preferences: const MotionPreferences(reduceMotion: true),
        child: MaterialApp(
          theme: AppTheme.light(isDesktop: true),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: child),
        ),
      ),
    ),
  );
  await tester.runAsync(
    () async => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pumpAndSettle();
}

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this.responder);

  final ({int status, Object body}) Function(RequestOptions options) responder;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final res = responder(options);
    final bytes = utf8.encode(jsonEncode(res.body));
    return ResponseBody.fromBytes(
      bytes,
      res.status,
      headers: const <String, List<String>>{
        Headers.contentTypeHeader: <String>[Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _FakeStaffAiRepo implements StaffAiRepository {
  final List<String> askQueries = <String>[];
  final List<String> summarizeScopes = <String>[];

  @override
  Future<Result<StaffAiAskResponseDto, AppFailure>> ask({
    required String query,
    DateTime? date,
    String? month,
    String? venueId,
    String? bookingId,
    String? userId,
    List<Map<String, String>> history = const [],
  }) async {
    askQueries.add(query);
    return Result.ok(
      StaffAiAskResponseDto(
        query: query,
        formattedAnswer: '### Summary\nVerified live slots for $query.',
        source: 'rules',
        blocks: const [
          <String, dynamic>{
            'kind': 'summary',
            'title': 'Summary',
            'body': 'Verified live campus schedule.',
          },
          <String, dynamic>{
            'kind': 'actions',
            'title': 'Actions',
            'items': [
              <String, dynamic>{
                'label': 'Open Requests Queue',
                'route': '/requests',
                'tone': 'navy',
              },
            ],
          },
        ],
        actions: const [
          StaffAiActionDto(label: 'Open Requests Queue', route: '/requests'),
        ],
      ),
    );
  }

  @override
  Future<Result<StaffAiSummarizeResponseDto, AppFailure>> summarize({
    required String scope,
    DateTime? date,
    String? month,
    String? venueId,
  }) async {
    summarizeScopes.add(scope);
    return Result.ok(
      StaffAiSummarizeResponseDto(
        scope: scope,
        periodLabel: scope == 'day' ? 'Today' : '2026-12',
        formattedAnswer: '### Summary\nOperational $scope briefing ready.',
        source: 'rules',
        blocks: <Map<String, dynamic>>[
          <String, dynamic>{
            'kind': 'summary',
            'title': 'Briefing',
            'body': 'Operational $scope briefing ready.',
          },
          const <String, dynamic>{
            'kind': 'actions',
            'title': 'Actions',
            'items': [
              <String, dynamic>{
                'label': 'Open Calendar',
                'route': '/calendar',
                'tone': 'navy',
              },
            ],
          },
        ],
        actions: const [
          StaffAiActionDto(label: 'Open Calendar', route: '/calendar'),
        ],
      ),
    );
  }
}

StaffConsoleBooking _bookingSample({
  required String id,
  required String venueName,
  String venueCategory = '',
  String organisationName = 'SJBIT IEEE Student Branch',
  String aiSummary = 'IEEE student symposium summary',
  String aiKeyword = 'IEEE Expo',
}) {
  return StaffConsoleBooking(
    id: id,
    referenceCode: 'VH-2026-9001',
    venueId: 'ven-$id',
    venueName: venueName,
    venueCapacity: 200,
    venueCategory: venueCategory,
    eventName: 'Campus Tech Summit',
    eventType: 'Conference',
    purpose: 'Annual technical showcase',
    aiSummary: aiSummary,
    aiKeyword: aiKeyword,
    layoutLabel: 'Theatre seating',
    renterId: 'usr-1',
    renterName: 'Arjun Mehta',
    organisationName: organisationName,
    renterCategory: RenterCategory.externalOrganisation,
    renterVerified: true,
    startsAtUtc: DateTime.utc(2026, 12, 20, 4, 30),
    endsAtUtc: DateTime.utc(2026, 12, 20, 9, 30),
    attendees: 120,
    totalPayablePaise: 1250000,
    status: BookingStatus.requested,
    version: 1,
    needsPrincipal: false,
    escalationReasons: const [],
    approvalProgress: const StaffApprovalProgress(
      policyName: 'Standard',
      mode: ApprovalPolicyMode.anyOne,
      steps: [],
      allowedRolesNow: ['principal'],
      blockAdminOnly: false,
      isSatisfied: false,
      isRejected: false,
      summaryText: 'Pending review',
    ),
    checks: const [],
    quote: const PriceQuoteDto(
      lines: [],
      taxableSubtotalPaise: 1000000,
      gstPaise: 180000,
      depositPaise: 500000,
      totalPayablePaise: 1250000,
      taxSummaryNote: '',
    ),
    addons: const [],
    documents: const [],
    renterHistory: const StaffRenterHistory(
      totalBookings: 2,
      completedBookings: 2,
      cancelledBookings: 0,
      rejectedBookings: 0,
    ),
    timeline: const [],
    notes: const [],
    callLogs: const [],
    createdAtUtc: DateTime.utc(2026, 12, 15, 6),
    slaTargetHours: 24,
  );
}

void main() {
  group('Track E — Requests Preview Models, Mapping & Seed Hygiene', () {
    test('StaffConsoleBooking maps venueIcon across all 6 venue categories and leads plainEnglishSummary cleanly', () {
      expect(
        _bookingSample(
          id: '1',
          venueName: 'Main Auditorium',
          venueCategory: 'auditorium',
        ).venueIcon,
        AppIcons.auditorium,
      );
      expect(
        _bookingSample(
          id: '2',
          venueName: 'CSC Seminar Hall',
          venueCategory: 'seminar_hall',
        ).venueIcon,
        AppIcons.seminarHall,
      );
      expect(
        _bookingSample(
          id: '3',
          venueName: 'SJBIT Gallery',
          venueCategory: 'gallery',
        ).venueIcon,
        AppIcons.gallery,
      );
      expect(
        _bookingSample(
          id: '4',
          venueName: 'Indoor Stadium',
          venueCategory: 'sports',
        ).venueIcon,
        AppIcons.sports,
      );
      expect(
        _bookingSample(
          id: '5',
          venueName: 'Executive Board Room',
          venueCategory: 'conference',
        ).venueIcon,
        AppIcons.conference,
      );
      expect(
        _bookingSample(
          id: '6',
          venueName: 'Open Amphitheatre',
          venueCategory: 'outdoor',
        ).venueIcon,
        AppIcons.outdoor,
      );

      final sample = _bookingSample(id: '7', venueName: 'CSC Seminar Hall');
      expect(
        sample.plainEnglishSummary.startsWith(
          'Campus Tech Summit · SJBIT IEEE Student Branch requests CSC Seminar Hall',
        ),
        isTrue,
      );
      expect(sample.effectiveAiKeyword, 'IEEE Expo');
      expect(sample.effectiveAiSummary, 'IEEE student symposium summary');
    });

    test('HttpStaffConsoleRepository maps event_title, billing_name/organisation without hardcoded fallback, purpose, event_type, ai_summary, and ai_keyword', () async {
      final adapter = _StubAdapter((opts) {
        if (opts.path == '/staff/bookings') {
          return (
            status: 200,
            body: {
              'items': [
                {
                  'id': 'bk-live-1',
                  'reference': 'VH-2026-0701',
                  'venue_id': 'ven-csc',
                  'venue_name': 'CSC Seminar Hall',
                  'venue_category': 'seminar_hall',
                  'user_id': 'u-22',
                  'renter_name': 'Dr. Kavitha Shetty',
                  'renter_type': 'internal',
                  'starts_at': '2026-12-20T04:00:00Z',
                  'ends_at': '2026-12-20T08:00:00Z',
                  'status': 'requested',
                  'version': 1,
                  'total_paise': 0,
                  'attendees': 90,
                  'event_title': 'Quantum Computing Colloquium',
                  'purpose': 'Departmental symposium on fault-tolerant qubits.',
                  'event_type': 'Seminar',
                  'ai_summary': '90-seat internal quantum seminar at CSC Hall.',
                  'ai_keyword': 'Quantum Seminar',
                  'event_details': {
                    'billing_name': 'CSE Research & Dev Forum',
                  },
                },
                {
                  'id': 'bk-live-2',
                  'reference': 'VH-2026-0702',
                  'venue_id': 'ven-gal',
                  'venue_name': 'SJBIT Gallery',
                  'user_id': 'u-23',
                  'renter_name': 'Rohan Kulkarni',
                  'renter_type': 'external_individual',
                  'starts_at': '2026-12-21T04:00:00Z',
                  'ends_at': '2026-12-21T08:00:00Z',
                  'status': 'requested',
                  'version': 1,
                  'total_paise': 1000000,
                  'attendees': 60,
                  'event_title': 'Solo Photography Showcase',
                },
              ],
            },
          );
        }
        if (opts.path == '/staff/bookings/bk-live-1') {
          return (
            status: 200,
            body: {
              'id': 'bk-live-1',
              'reference': 'VH-2026-0701',
              'venue_id': 'ven-csc',
              'venue_name': 'CSC Seminar Hall',
              'venue_category': 'seminar_hall',
              'venue_capacity': 120,
              'renter': {
                'id': 'u-22',
                'name': 'Dr. Kavitha Shetty',
              },
              'starts_at': '2026-12-20T04:00:00Z',
              'ends_at': '2026-12-20T08:00:00Z',
              'status': 'requested',
              'version': 1,
              'total_paise': 0,
              'attendees': 90,
              'event_title': 'Quantum Computing Colloquium',
              'purpose': 'Departmental symposium on fault-tolerant qubits.',
              'event_type': 'Seminar',
              'ai_summary': '90-seat internal quantum seminar at CSC Hall.',
              'ai_keyword': 'Quantum Seminar',
              'event_details': {
                'billing_name': 'CSE Research & Dev Forum',
              },
            },
          );
        }
        return (status: 200, body: const <String, dynamic>{});
      });

      final dio = Dio(BaseOptions(baseUrl: 'http://localhost:8000/api/v1'))
        ..httpClientAdapter = adapter;

      final container = ProviderContainer(
        overrides: [
          appEnvProvider.overrideWithValue(
            const AppEnv(
              environment: AppEnvMode.local,
              authMode: AuthMode.dev,
              apiBaseUrl: 'http://localhost:8000/api/v1',
              useFakeApi: false,
            ),
          ),
          dioProvider.overrideWithValue(dio),
        ],
      );
      addTearDown(container.dispose);

      final repo = container.read(staffConsoleRepositoryProvider)
          as HttpStaffConsoleRepository;
      final listRes = await repo.listBookings(
        staffMe: principalAuthState().staffMe,
        filters: const QueueFilterState(triageTab: QueueTriageTab.all),
      );
      expect(listRes.isOk, isTrue);
      final items = listRes.getOrNull!;
      expect(items, hasLength(2));

      final first = items.first;
      expect(first.eventName, 'Quantum Computing Colloquium');
      expect(first.organisationName, 'CSE Research & Dev Forum');
      expect(first.purpose, 'Departmental symposium on fault-tolerant qubits.');
      expect(first.eventType, 'Seminar');
      expect(first.aiSummary, '90-seat internal quantum seminar at CSC Hall.');
      expect(first.aiKeyword, 'Quantum Seminar');
      expect(first.venueIcon, AppIcons.seminarHall);

      // Missing organisation must never fall back to a hardcoded string
      final second = items[1];
      expect(second.organisationName, isEmpty);
      expect(second.displayOrganiser, 'Rohan Kulkarni');

      final detailRes = await repo.getBookingDetail(
        'bk-live-1',
        staffMe: principalAuthState().staffMe,
      );
      expect(detailRes.isOk, isTrue);
      final detail = detailRes.getOrNull!;
      expect(detail.organisationName, 'CSE Research & Dev Forum');
      expect(detail.aiSummary, '90-seat internal quantum seminar at CSC Hall.');
      expect(detail.aiKeyword, 'Quantum Seminar');
    });

    test('FakeStaffConsoleRepository seeds bk-001..bk-016 with diverse hosts and Rotary Club only on bk-001', () async {
      final fakeApi = FakeApi();
      final repo = FakeStaffConsoleRepository(
        staffRepo: fakeApi,
        venuesRepo: fakeApi,
        bookingsRepo: fakeApi,
      );
      addTearDown(repo.dispose);

      final allRes = await repo.listBookings(
        staffMe: principalAuthState().staffMe,
        filters: const QueueFilterState(triageTab: QueueTriageTab.all),
      );
      expect(allRes.isOk, isTrue);
      final bookings = allRes.getOrNull!;
      expect(bookings.length, greaterThanOrEqualTo(16));

      final rotaryBookings = bookings
          .where((b) => b.organisationName.contains('Rotary Club'))
          .toList();
      expect(rotaryBookings, hasLength(1));
      expect(rotaryBookings.single.id, 'bk-001');

      final orgs = bookings.map((b) => b.organisationName).toSet();
      expect(orgs, contains('SJBIT IEEE Student Branch'));
      expect(orgs, contains('Kengeri Fine Arts Collective'));
      expect(orgs, contains('CSE Research & Dev Forum'));
      expect(orgs, contains('Bengaluru District Sports Academy'));

      for (final b in bookings) {
        expect(b.aiSummary.trim(), isNotEmpty);
        expect(b.aiKeyword.trim(), isNotEmpty);
      }

      final notifs = (await repo.listNotifications()).getOrNull!;
      final notif1 = notifs.firstWhere((n) => n.id == 'notif-1');
      expect(notif1.body, contains('Kengeri Civic Leadership Conclave'));
    });
  });

  group('Track E — Principal AI Advisor, Shell, Dashboard & Mobile Cards', () {
    testWidgets(
      'PrincipalAiPanel executes suggestion chips (ask & summarize), renders AiStructuredResponseView, and navigates on action click',
      (tester) async {
        final fakeAi = _FakeStaffAiRepo();
        String? navigatedRoute;

        await _pumpWithOverrides(
          tester,
          authState: principalAuthState(),
          extraOverrides: [
            staffAiRepositoryProvider.overrideWithValue(fakeAi),
          ],
          child: SizedBox(
            height: 700,
            child: PrincipalAiPanel(
              onNavigate: (r) => navigatedRoute = r,
            ),
          ),
        );

        expect(
          find.text('Free slots for internal event this week'),
          findsOneWidget,
        );
        expect(find.text("Summarize today's events"), findsOneWidget);
        expect(find.text('Summarize this month'), findsOneWidget);
        expect(find.text('Audit pending Principal requests'), findsOneWidget);

        await tester.tap(find.text("Summarize today's events"));
        await tester.pumpAndSettle();

        expect(fakeAi.summarizeScopes, ['day']);
        expect(find.byType(AiStructuredResponseView), findsOneWidget);
        expect(find.text('Open Calendar'), findsOneWidget);

        await tester.tap(find.text('Open Calendar'));
        await tester.pumpAndSettle();
        expect(navigatedRoute, '/calendar');

        await tester.tap(find.text('Audit pending Principal requests'));
        await tester.pumpAndSettle();
        expect(fakeAi.askQueries, ['Audit pending Principal requests']);
        expect(find.text('Open Requests Queue'), findsOneWidget);

        await tester.tap(find.text('Open Requests Queue'));
        await tester.pumpAndSettle();
        expect(navigatedRoute, '/requests');
      },
    );

    testWidgets(
      'StaffConsoleShell shows AI Advisor button for Principal (bookingsView) and hides it for Finance',
      (tester) async {
        String? navigated;
        await pumpStaffScreen(
          tester,
          authState: principalAuthState(),
          child: StaffConsoleShell(
            currentLocation: '/home',
            onNavigate: (r) => navigated = r,
            child: const SizedBox.shrink(),
          ),
        );

        expect(find.text('AI Advisor'), findsOneWidget);
        await tester.tap(find.text('AI Advisor'));
        await tester.pumpAndSettle();
        expect(navigated, '/assistant');

        final noBookingsAuth = buildStaffAuthState(
          id: 'usr-staff-finance-strict',
          name: 'Kavitha Deshmukh',
          email: 'finance@sjbit.edu.in',
          roles: const ['finance'],
          permissions: const [
            PermissionCode.reportsView,
            PermissionCode.paymentsView,
            PermissionCode.invoicesView,
          ],
        );

        await pumpStaffScreen(
          tester,
          authState: noBookingsAuth,
          child: StaffConsoleShell(
            currentLocation: '/home',
            onNavigate: (_) {},
            child: const SizedBox.shrink(),
          ),
        );
        expect(find.text('AI Advisor'), findsNothing);
      },
    );

    testWidgets(
      'GoRouter /assistant route allows Principal and blocks Finance with Forbidden',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        // Principal navigates to /assistant
        final principalContainer = ProviderContainer(
          overrides: [
            staffSharedPreferencesProvider.overrideWithValue(prefs),
            authControllerProvider.overrideWith(
              () => StubAuthController(principalAuthState()),
            ),
          ],
        );
        addTearDown(principalContainer.dispose);

        final router = principalContainer.read(staffRouterProvider)
          ..go('/assistant');

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: principalContainer,
            child: MotionPreferencesScope(
              preferences: const MotionPreferences(reduceMotion: true),
              child: MaterialApp.router(
                theme: AppTheme.light(isDesktop: true),
                localizationsDelegates: const [
                  AppLocalizations.delegate,
                  GlobalMaterialLocalizations.delegate,
                  GlobalWidgetsLocalizations.delegate,
                  GlobalCupertinoLocalizations.delegate,
                ],
                supportedLocales: AppLocalizations.supportedLocales,
                routerConfig: router,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(PrincipalAiScreen), findsOneWidget);

        // Role without bookingsView is redirected to /forbidden
        final noBookingsAuth = buildStaffAuthState(
          id: 'usr-staff-finance-strict',
          name: 'Kavitha Deshmukh',
          email: 'finance@sjbit.edu.in',
          roles: const ['finance'],
          permissions: const [
            PermissionCode.reportsView,
            PermissionCode.paymentsView,
            PermissionCode.invoicesView,
          ],
        );
        final financeContainer = ProviderContainer(
          overrides: [
            staffSharedPreferencesProvider.overrideWithValue(prefs),
            authControllerProvider.overrideWith(
              () => StubAuthController(noBookingsAuth),
            ),
          ],
        );
        addTearDown(financeContainer.dispose);
        final financeRouter = financeContainer.read(staffRouterProvider)
          ..go('/assistant');

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: financeContainer,
            child: MotionPreferencesScope(
              preferences: const MotionPreferences(reduceMotion: true),
              child: MaterialApp.router(
                theme: AppTheme.light(isDesktop: true),
                localizationsDelegates: const [
                  AppLocalizations.delegate,
                  GlobalMaterialLocalizations.delegate,
                  GlobalWidgetsLocalizations.delegate,
                  GlobalCupertinoLocalizations.delegate,
                ],
                supportedLocales: AppLocalizations.supportedLocales,
                routerConfig: financeRouter,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(PrincipalAiScreen), findsNothing);
        expect(find.byType(ForbiddenStateView), findsOneWidget);
      },
    );

    testWidgets(
      'StaffDashboardScreen renders Ask AI Advisor, Summarize Today (AI), and upgraded decision cards with AI keyword & 1-liner',
      (tester) async {
        final fakeAi = _FakeStaffAiRepo();
        await _pumpWithOverrides(
          tester,
          authState: principalAuthState(),
          extraOverrides: [
            staffAiRepositoryProvider.overrideWithValue(fakeAi),
          ],
          child: StaffDashboardScreen(
            onOpenRequest: (_) {},
            onOpenQueue: () {},
            onOpenCalendar: () {},
          ),
        );

        expect(find.text('Ask AI Advisor'), findsOneWidget);
        expect(find.text('Summarize Today (AI)'), findsOneWidget);
        expect(find.text('Civic Conclave'), findsWidgets);

        await tester.tap(find.text('Summarize Today (AI)'));
        await tester.pumpAndSettle();

        expect(fakeAi.summarizeScopes, ['day']);
        expect(find.byType(AiStructuredResponseView), findsOneWidget);
        await tester.tap(find.byTooltip('Close AI Advisor'));
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'MobileCompanionScreen Approvals tab renders upgraded ApprovalCard with venue icon, event title, organiser, and AI keyword',
      (tester) async {
        await pumpStaffScreen(
          tester,
          authState: principalAuthState(),
          viewport: const Size(390, 844),
          child: MobileCompanionScreen(
            onOpenRequest: (_) {},
          ),
        );

        expect(find.byType(ApprovalCard), findsWidgets);
        expect(find.text('Kengeri Civic Leadership Conclave'), findsWidgets);
        expect(find.text('Civic Conclave'), findsWidgets);
      },
    );
  });
}
