import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:api_client/api_client.dart' hide TextFormField;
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
import 'package:staff_console/features/admin/admin.dart';
import 'package:staff_console/features/admin/presentation/widgets/broadcast_sms_panel.dart';
import 'package:staff_console/features/approvals_mobile/presentation/mobile_companion_screen.dart';
import 'package:staff_console/features/dashboard/presentation/staff_dashboard_screen.dart';
import 'package:staff_console/features/shell/data/staff_console_repository.dart';
import 'package:staff_console/features/shell/domain/staff_console_models.dart';
import 'package:staff_console/l10n/app_localizations.dart';

import '../qa/staff_test_harness.dart';

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this.responder);

  final ({int status, Object body}) Function(RequestOptions options) responder;
  final List<RequestOptions> requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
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

class _FakeRealtimeNotificationsRepo extends FakeStaffConsoleRepository {
  _FakeRealtimeNotificationsRepo(FakeApi fakeApi)
      : super(
          staffRepo: fakeApi,
          venuesRepo: fakeApi,
          bookingsRepo: fakeApi,
        );

  final StreamController<StaffRealtimeEvent> _controller =
      StreamController<StaffRealtimeEvent>.broadcast();

  int listCalls = 0;

  @override
  Stream<StaffRealtimeEvent> get realtimeEvents => _controller.stream;

  @override
  Future<Result<List<StaffNotificationItem>, AppFailure>>
      listNotifications() async {
    listCalls++;
    final res = await super.listNotifications();
    if (listCalls == 1) return res;
    return res.map(
      (items) => [
        StaffNotificationItem(
          id: 'notif-live-$listCalls',
          event: NotificationEvent.bookingRequested,
          title: 'Live Principal Broadcast #$listCalls',
          body: 'Auto-refreshed via SSE',
          createdAtUtc: DateTime.now().toUtc(),
          isRead: false,
        ),
        ...items,
      ],
    );
  }

  void emitEvent(StaffRealtimeEventType type) {
    _controller.add(
      StaffRealtimeEvent(
        id: 'evt-${DateTime.now().microsecondsSinceEpoch}',
        type: type,
        summary: 'Realtime event',
        occurredAtUtc: DateTime.now().toUtc(),
      ),
    );
  }

  @override
  void dispose() {
    _controller.close();
    super.dispose();
  }
}

void main() {
  group('Track 2D — AdminRepository HTTP Contracts & Models', () {
    test(
      'AdminVenueItem parses HOD fields and updateVenueDraft sends them in draft payload',
      () async {
        final adapter = _StubAdapter((options) {
          if (options.path.endsWith('/draft')) {
            return (status: 200, body: <String, dynamic>{'ok': true});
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

        final venue = AdminVenueItem.fromJson(const <String, dynamic>{
          'id': 'ven-csc',
          'slug': 'csc-seminar-hall',
          'name': 'CSC Seminar Hall',
          'category': 'seminar_hall',
          'capacity': 120,
          'location_text': 'CS Block',
          'description': 'Seminar hall',
          'rules_text': 'No food',
          'booking_mode': 'request',
          'status': 'active',
          'department_code': 'CSE',
          'hod_name': 'Dr. Kavitha S.',
          'hod_phone': '+919845011102',
          'hod_email': 'hod.cse@sjbit.edu.in',
        });

        expect(venue.departmentCode, 'CSE');
        expect(venue.hodName, 'Dr. Kavitha S.');
        expect(venue.hodPhone, '+919845011102');
        expect(venue.hodEmail, 'hod.cse@sjbit.edu.in');

        final repo = container.read(adminRepositoryProvider);
        final res = await repo.updateVenueDraft(
          venue.copyWith(hodPhone: '+919845099999'),
        );
        expect(res.isOk, isTrue);

        final draftReq = adapter.requests
            .firstWhere((r) => r.path == '/admin/venues/ven-csc/draft');
        final data = draftReq.data as Map<String, dynamic>;
        expect(data['department_code'], 'CSE');
        expect(data['hod_name'], 'Dr. Kavitha S.');
        expect(data['hod_phone'], '+919845099999');
        expect(data['hod_email'], 'hod.cse@sjbit.edu.in');
      },
    );

    test(
      'listNotificationTemplates reads templates key and sendTestNotification sends recipient_email or recipient_phone + variables',
      () async {
        final adapter = _StubAdapter((options) {
          if (options.path == '/admin/notification-templates') {
            return (
              status: 200,
              body: <String, dynamic>{
                'templates': [
                  <String, dynamic>{
                    'id': 'tpl-1',
                    'event': 'booking_requested',
                    'channel': 'email',
                    'subject': 'Request received',
                    'body_template': 'Hello {{renter_name}}',
                    'variables': ['renter_name', 'venue_name'],
                    'is_active': true,
                  },
                ],
              },
            );
          }
          if (options.path.endsWith('/test-send')) {
            return (
              status: 200,
              body: <String, dynamic>{'status': 'sent'},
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

        final repo = container.read(adminRepositoryProvider);
        final listRes = await repo.listNotificationTemplates();
        expect(listRes.isOk, isTrue);
        final templates = listRes.getOrNull!;
        expect(templates, hasLength(1));
        expect(templates.first.id, 'tpl-1');
        expect(templates.first.variables, ['renter_name', 'venue_name']);

        await repo.sendTestNotification(
          templateId: 'tpl-1',
          recipientEmail: 'dean@sjbit.edu.in',
        );
        await repo.sendTestNotification(
          templateId: 'tpl-1',
          recipientEmail: '+919845011102',
        );

        final testSends = adapter.requests
            .where((r) => r.path == '/admin/notification-templates/tpl-1/test-send')
            .toList();
        expect(testSends, hasLength(2));
        expect(testSends[0].data, <String, dynamic>{
          'recipient_email': 'dean@sjbit.edu.in',
          'variables': const <String, dynamic>{},
        });
        expect(testSends[1].data, <String, dynamic>{
          'recipient_phone': '+919845011102',
          'variables': const <String, dynamic>{},
        });
      },
    );

    test(
      'previewBroadcastSms, sendBroadcast, listBroadcasts, and getSmsQueueStatus hit expected endpoints',
      () async {
        final adapter = _StubAdapter((options) {
          if (options.path == '/staff/notifications/sms-preview') {
            return (
              status: 200,
              body: <String, dynamic>{
                'sms_text': 'SJBIT: Hall closed Sat 8AM-2PM for NAAC.',
                'char_count': 41,
                'ai_optimized': true,
                'within_limit': true,
              },
            );
          }
          if (options.path == '/staff/notifications/broadcast') {
            return (
              status: 200,
              body: <String, dynamic>{
                'id': 'bc-42',
                'title': 'NAAC Readiness',
                'message': 'Keep halls clear.',
                'audience': 'all_hods',
                'in_app_sent_count': 6,
                'sms_queued_count': 6,
                'created_at': '2026-12-13T10:00:00Z',
              },
            );
          }
          if (options.path == '/staff/notifications/broadcasts') {
            return (
              status: 200,
              body: <String, dynamic>{
                'items': [
                  <String, dynamic>{
                    'id': 'bc-42',
                    'title': 'NAAC Readiness',
                    'message': 'Keep halls clear.',
                    'audience': 'all_hods',
                    'in_app_sent_count': 6,
                    'sms_queued_count': 6,
                    'created_at': '2026-12-13T10:00:00Z',
                  },
                ],
              },
            );
          }
          if (options.path == '/staff/notifications/sms-queue') {
            return (
              status: 200,
              body: <String, dynamic>{
                'gateway_status': 'connected',
                'gateway_connected': true,
                'sent_today': 4,
                'daily_cap': 90,
                'rate_limit_seconds': 3.0,
                'pending_count': 1,
                'items': [
                  <String, dynamic>{
                    'id': 'sms-1',
                    'recipient_label': 'CSE HOD',
                    'phone': '+919845011102',
                    'message': 'SJBIT: Keep halls clear.',
                    'char_count': 24,
                    'status': 'queued',
                    'created_at': '2026-12-13T10:00:00Z',
                  },
                ],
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

        final repo = container.read(adminRepositoryProvider);
        final prev = await repo.previewBroadcastSms(
          title: 'NAAC',
          message: 'Keep halls clear on Saturday 8AM-2PM for NAAC.',
        );
        expect(prev.isOk, isTrue);
        expect(prev.getOrNull!.charCount, 41);
        expect(prev.getOrNull!.aiOptimized, isTrue);

        final sent = await repo.sendBroadcast(
          title: 'NAAC Readiness',
          message: 'Keep halls clear.',
          audience: BroadcastAudience.allHods,
        );
        expect(sent.isOk, isTrue);
        expect(sent.getOrNull!.inAppSentCount, 6);
        expect(sent.getOrNull!.smsQueuedCount, 6);
        expect(BroadcastAudience.allHods.wireValue, 'hods');
        expect(BroadcastAudience.fromWire('hods'), BroadcastAudience.allHods);
        expect(
          BroadcastAudience.fromWire('all_hods'),
          BroadcastAudience.allHods,
        );
        final broadcastReq = adapter.requests
            .firstWhere((r) => r.path == '/staff/notifications/broadcast');
        expect(
          (broadcastReq.data as Map<String, dynamic>)['audience'],
          'hods',
        );

        final history = await repo.listBroadcasts();
        expect(history.isOk, isTrue);
        expect(history.getOrNull, hasLength(1));

        final queue = await repo.getSmsQueueStatus();
        expect(queue.isOk, isTrue);
        expect(queue.getOrNull!.gatewayConnected, isTrue);
        expect(queue.getOrNull!.dailyCap, 90);
        expect(queue.getOrNull!.items.single.recipientLabel, 'CSE HOD');
      },
    );

    test(
      'getHodDirectory and updateHodDirectory hit /staff/notifications/hod-directory and round-trip DTOs',
      () async {
        final adapter = _StubAdapter((options) {
          if (options.path == '/staff/notifications/hod-directory' &&
              options.method == 'GET') {
            return (
              status: 200,
              body: <String, dynamic>{
                'principal_phone': '+919845011100',
                'admin_office_phone': '+918028612445',
                'principal_phones': ['+919845011100', '+919845011101'],
                'management_phones': ['+918028612445'],
                'department_hods': [
                  <String, dynamic>{
                    'department_code': 'CSE',
                    'label': 'CSE / CSC',
                    'hod_name': 'Dr. Kavitha S.',
                    'hod_phone': '+919845011102',
                    'hod_email': 'hod.cse@sjbit.edu.in',
                  },
                ],
                'routing_summary': [
                  <String, dynamic>{
                    'rule_key': 'payment_refund',
                    'scope_label': 'Detailed Payment & Refund SMS',
                    'recipients_label': 'Principal + College Management ONLY',
                    'includes_hod': false,
                    'excludes_hod_reason': 'Strictly excludes HODs!',
                  },
                ],
                'venues': [
                  <String, dynamic>{
                    'venue_id': 'ven-csc',
                    'slug': 'csc-seminar-hall',
                    'name': 'CSC Seminar Hall',
                    'department_code': 'CSE',
                    'hod_name': 'Dr. Kavitha S.',
                    'hod_phone': '+919845011102',
                    'hod_email': 'hod.cse@sjbit.edu.in',
                  },
                ],
              },
            );
          }
          if (options.path == '/staff/notifications/hod-directory' &&
              options.method == 'PUT') {
            final req = (options.data as Map).cast<String, dynamic>();
            return (status: 200, body: req);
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

        final repo = container.read(adminRepositoryProvider);
        final getRes = await repo.getHodDirectory();
        expect(getRes.isOk, isTrue);
        final dir = getRes.getOrNull!;
        expect(dir.principalPhone, '+919845011100');
        expect(dir.adminOfficePhone, '+918028612445');
        expect(dir.principalPhones, ['+919845011100', '+919845011101']);
        expect(dir.managementPhones, ['+918028612445']);
        expect(dir.departmentHods, hasLength(1));
        expect(dir.departmentHods.first.departmentCode, 'CSE');
        expect(dir.routingSummary.first.includesHod, isFalse);
        expect(dir.venues, hasLength(1));
        expect(dir.venues.first.venueId, 'ven-csc');
        expect(dir.venues.first.hodPhone, '+919845011102');

        final updatedEntry = dir.venues.first.copyWith(hodPhone: '+919845099999');
        final putRes = await repo.updateHodDirectory(
          venues: [updatedEntry],
          principalPhone: '+919845077777',
          adminOfficePhone: '+918028612499',
          principalPhones: const ['+919845077777', '+919845077778'],
          managementPhones: const ['+918028612499'],
          departmentHods: dir.departmentHods,
        );
        expect(putRes.isOk, isTrue);
        expect(putRes.getOrNull!.principalPhone, '+919845077777');
        expect(
          putRes.getOrNull!.principalPhones,
          ['+919845077777', '+919845077778'],
        );
        expect(putRes.getOrNull!.venues.first.hodPhone, '+919845099999');
      },
    );
  });

  group('Track 2D — Realtime SSE & UI Integration', () {
    test(
      'StaffNotificationsNotifier refreshes on notificationCreated, requestCreated, and requestDecided SSE events',
      () async {
        final fakeRepo = _FakeRealtimeNotificationsRepo(FakeApi());
        final container = ProviderContainer(
          overrides: [
            staffConsoleRepositoryProvider.overrideWithValue(fakeRepo),
          ],
        );
        addTearDown(() {
          fakeRepo.dispose();
          container.dispose();
        });

        final initial = await container.read(staffNotificationsProvider.future);
        final initialCount = initial.length;
        expect(fakeRepo.listCalls, 1);

        fakeRepo.emitEvent(StaffRealtimeEventType.notificationCreated);
        await Future<void>.delayed(const Duration(milliseconds: 30));
        expect(fakeRepo.listCalls, 2);
        expect(
          container.read(staffNotificationsProvider).valueOrNull!.length,
          initialCount + 1,
        );

        fakeRepo.emitEvent(StaffRealtimeEventType.requestCreated);
        await Future<void>.delayed(const Duration(milliseconds: 30));
        expect(fakeRepo.listCalls, 3);

        fakeRepo.emitEvent(StaffRealtimeEventType.requestDecided);
        await Future<void>.delayed(const Duration(milliseconds: 30));
        expect(fakeRepo.listCalls, 4);
      },
    );

    testWidgets(
      'BroadcastSmsPanel previews <=160-char SMS, sends broadcast, and shows live Termux SMS queue monitor',
      (tester) async {
        await pumpStaffScreen(
          tester,
          authState: superAdminAuthState(),
          child: const BroadcastSmsPanel(),
        );

        expect(find.text('Broadcast & Termux SMS Queue'), findsOneWidget);
        expect(find.text('Termux Gateway: Connected'), findsOneWidget);
        expect(find.textContaining('/ 90 today'), findsOneWidget);
        expect(find.text('3.0s gap'), findsOneWidget);

        // Fill title and message
        await tester.enterText(
          find.byType(TextField).at(0),
          'Urgent Seminar Shift',
        );
        await tester.enterText(
          find.byType(TextField).at(1),
          'All afternoon sessions in CSC Seminar Hall shift to Board Room.',
        );
        await tester.pump();

        final mainScrollable = find.byType(Scrollable).first;
        final previewBtn = find.text('Preview <=160-char SMS');
        await tester.scrollUntilVisible(
          previewBtn,
          200,
          scrollable: mainScrollable,
        );
        await tester.pumpAndSettle();
        await tester.tap(previewBtn);
        await tester.pumpAndSettle();

        expect(find.textContaining('/ 160 chars'), findsOneWidget);
        expect(find.text('Grok AI condensed'), findsOneWidget);

        final sendBtn = find.text('Trigger Notification & Queue SMS');
        await tester.scrollUntilVisible(
          sendBtn,
          200,
          scrollable: mainScrollable,
        );
        await tester.pumpAndSettle();
        await tester.tap(sendBtn);
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Sent in-app to'),
          findsWidgets,
        );
        expect(
          find.textContaining('queued'),
          findsWidgets,
        );
      },
    );

    testWidgets(
      'BroadcastSmsPanel always shows additional phones field, validates 10-digit & E.164, and sends customPhones alongside audience',
      (tester) async {
        await pumpStaffScreen(
          tester,
          authState: superAdminAuthState(),
          child: const BroadcastSmsPanel(),
        );

        expect(
          find.textContaining('Additional phone numbers (optional'),
          findsOneWidget,
        );

        // Fill title, message, and malformed phone first
        await tester.enterText(find.byType(TextField).at(0), 'Campus Alert');
        await tester.enterText(
          find.byType(TextField).at(1),
          'Power check in CS Block at 3 PM.',
        );
        await tester.enterText(find.byType(TextField).at(2), 'bad-phone');
        await tester.pumpAndSettle();

        expect(find.textContaining('Invalid number: bad-phone'), findsOneWidget);

        // Enter valid 10-digit and +91 numbers
        await tester.enterText(
          find.byType(TextField).at(2),
          '98450 12345, +919845099999',
        );
        await tester.pumpAndSettle();

        expect(find.text('+919845012345'), findsOneWidget);
        expect(find.text('+919845099999'), findsOneWidget);

        final mainScrollable = find.byType(Scrollable).first;
        final sendBtn = find.text('Trigger Notification & Queue SMS');
        await tester.scrollUntilVisible(
          sendBtn,
          200,
          scrollable: mainScrollable,
        );
        await tester.pumpAndSettle();
        await tester.tap(sendBtn);
        await tester.pumpAndSettle();

        expect(find.textContaining('Sent in-app to'), findsWidgets);
        expect(find.textContaining('+919845012345'), findsWidgets);
      },
    );

    testWidgets(
      'BroadcastSmsPanel with showHodDirectory renders HOD & Escalation directory and saves updates',
      (tester) async {
        await pumpStaffScreen(
          tester,
          authState: superAdminAuthState(),
          child: const BroadcastSmsPanel(showHodDirectory: true),
        );

        final mainScrollable = find.byType(Scrollable).first;
        final heading = find.text(
          'HOD & Escalation SMS Routing Directory (Super Admin only)',
        );
        await tester.scrollUntilVisible(
          heading,
          250,
          scrollable: mainScrollable,
        );
        await tester.pumpAndSettle();

        expect(heading, findsOneWidget);
        expect(find.text('Active SMS Routing Matrix'), findsOneWidget);
        expect(find.text('All Venues (Bookings/Approvals)'), findsOneWidget);
        expect(
          find.text('CSC / ISE / Department Seminar Halls'),
          findsOneWidget,
        );
        expect(
          find.text(
            'Main Auditorium / SJBIT Gallery / Open Ground / Indoor Stadium',
          ),
          findsOneWidget,
        );
        expect(find.text('Detailed Payment & Refund SMS'), findsOneWidget);
        expect(
          find.textContaining('Strictly excludes HODs!'),
          findsOneWidget,
        );
        expect(find.text('Principal Phone Number(s)'), findsOneWidget);
        expect(
          find.text('College Management Phone Number(s)'),
          findsOneWidget,
        );
        expect(
          find.text('Department HOD Contacts (CSE / CSC, ISE, Dept Seminar)'),
          findsOneWidget,
        );
        expect(find.text('Per-Venue Override Table'), findsOneWidget);
        expect(find.text('Main Auditorium'), findsWidgets);
        expect(find.text('CSC Seminar Hall'), findsWidgets);

        final saveBtn = find.text('Save HOD Directory');
        await tester.scrollUntilVisible(
          saveBtn,
          250,
          scrollable: mainScrollable,
        );
        await tester.pumpAndSettle();
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Saved HOD & escalation SMS routing directory'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'VenuesAdminScreen Basics tab gates HOD editing strictly to Super Admin',
      (tester) async {
        await pumpStaffScreen(
          tester,
          authState: administrationAuthState(),
          child: const VenuesAdminScreen(),
        );

        await tester.tap(find.text('Basics'));
        await tester.pumpAndSettle();

        expect(find.text('Department & HOD Contact'), findsOneWidget);
        expect(find.text('Department code'), findsOneWidget);
        expect(find.text('HOD name'), findsOneWidget);
        expect(find.text('HOD mobile (E.164)'), findsOneWidget);
        expect(find.text('HOD email'), findsOneWidget);
        expect(
          find.text(
            'Read-only: Managed in Super Admin -> Setup -> Notification centre',
          ),
          findsOneWidget,
        );

        final hodPhoneField = tester.widget<AppTextField>(
          find.widgetWithText(AppTextField, 'HOD mobile (E.164)'),
        );
        expect(hodPhoneField.enabled, isFalse);

        // Super Admin can edit HOD fields
        await pumpStaffScreen(
          tester,
          authState: superAdminAuthState(),
          child: const VenuesAdminScreen(),
        );
        await tester.tap(find.text('Basics'));
        await tester.pumpAndSettle();

        expect(
          find.text(
            'Read-only: Managed in Super Admin -> Setup -> Notification centre',
          ),
          findsNothing,
        );
        final superHodPhoneField = tester.widget<AppTextField>(
          find.widgetWithText(AppTextField, 'HOD mobile (E.164)'),
        );
        expect(superHodPhoneField.enabled, isTrue);
      },
    );

    testWidgets(
      'StaffDashboardScreen shows Broadcast & HOD SMS quick action for Principal and opens composer',
      (tester) async {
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
            authControllerProvider.overrideWith(
              () => StubAuthController(principalAuthState()),
            ),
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
                home: Scaffold(
                  body: StaffDashboardScreen(
                    onOpenRequest: (_) {},
                    onOpenQueue: () {},
                    onOpenCalendar: () {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.runAsync(
          () async => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();

        expect(find.text('Broadcast & HOD SMS'), findsOneWidget);
        await tester.tap(find.text('Broadcast & HOD SMS'));
        await tester.pumpAndSettle();

        expect(
          find.text('Principal Custom Notification & SMS Composer'),
          findsOneWidget,
        );
      },
    );
  });
}
