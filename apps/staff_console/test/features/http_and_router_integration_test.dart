import 'dart:convert';
import 'dart:typed_data';

import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:staff_console/app.dart';
import 'package:staff_console/bootstrap/app_bootstrap.dart';
import 'package:staff_console/features/admin/presentation/screens/admin_hub_screen.dart';
import 'package:staff_console/features/auth_staff/presentation/staff_login_screen.dart';
import 'package:staff_console/features/calendar/presentation/master_calendar_screen.dart';
import 'package:staff_console/features/dashboard/presentation/staff_dashboard_screen.dart';
import 'package:staff_console/features/payments_read/presentation/payments_overview_screen.dart';
import 'package:staff_console/features/reports_executive/data/reports_repository.dart';
import 'package:staff_console/features/reports_executive/domain/reports_models.dart';
import 'package:staff_console/features/reports_executive/presentation/reports_providers.dart';
import 'package:staff_console/features/reports_executive/presentation/screens/priority_reservation_screen.dart';
import 'package:staff_console/features/reports_executive/presentation/screens/reports_executive_screen.dart';
import 'package:staff_console/features/requests/presentation/request_decision_screen.dart';
import 'package:staff_console/features/requests/presentation/request_queue_screen.dart';
import 'package:staff_console/features/shell/data/http_staff_console_repository.dart';
import 'package:staff_console/features/shell/data/staff_console_repository.dart';
import 'package:staff_console/features/super_admin/presentation/screens/setup_hub_screen.dart';
import 'package:staff_console/router/app_router.dart';

class _StubHttpClientAdapter implements HttpClientAdapter {
  _StubHttpClientAdapter(this.responder);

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
    if (res.body is Uint8List) {
      return ResponseBody.fromBytes(
        res.body as Uint8List,
        res.status,
        headers: <String, List<String>>{
          Headers.contentTypeHeader: <String>['application/pdf'],
        },
      );
    }
    final bytes = utf8.encode(jsonEncode(res.body));
    return ResponseBody.fromBytes(
      bytes,
      res.status,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>[Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

StaffMeDto _staffMeWith(List<String> roles, List<String> permissions) {
  return StaffMeDto(
    user: const AuthUserDto(
      id: 'staff-1',
      name: 'Dr. Mahendra Prashanth',
      email: 'principal@sjbit.local',
      roleType: UserRoleType.staff,
      isVerified: true,
      locale: 'en',
    ),
    roles: roles,
    permissions: permissions,
    navigation: const <String, bool>{},
  );
}

void main() {
  group('staffConsoleRepositoryProvider switching & HttpStaffConsoleRepository', () {
    test('returns FakeStaffConsoleRepository when useFakeApi=true and Http when false',
        () {
      final fakeContainer = ProviderContainer(
        overrides: [
          apiConfigProvider.overrideWithValue(
            const ApiConfig(baseUrl: 'http://localhost:8000/api/v1'),
          ),
        ],
      );
      addTearDown(fakeContainer.dispose);
      expect(
        fakeContainer.read(staffConsoleRepositoryProvider),
        isA<FakeStaffConsoleRepository>(),
      );

      final httpContainer = ProviderContainer(
        overrides: [
          apiConfigProvider.overrideWithValue(
            const ApiConfig(
              baseUrl: 'http://localhost:8000/api/v1',
              useFakeApi: false,
            ),
          ),
        ],
      );
      addTearDown(httpContainer.dispose);
      expect(
        httpContainer.read(staffConsoleRepositoryProvider),
        isA<HttpStaffConsoleRepository>(),
      );
    });

    test('HttpStaffConsoleRepository maps OpenAPI payloads accurately', () async {
      late _StubHttpClientAdapter adapter;
      adapter = _StubHttpClientAdapter((opts) {
        final path = opts.path;
        if (path == '/staff/dashboard') {
          return (
            status: 200,
            body: {
              'generated_at': '2026-12-10T09:00:00Z',
              'kpis': {
                'awaiting_decision': {
                  'key': 'awaiting_decision',
                  'label': 'Awaiting decision',
                  'value': 3,
                  'formatted': '3',
                  'delta_percent': 12.5,
                  'sparkline': [1, 2, 3],
                },
                'utilisation': {
                  'key': 'utilisation',
                  'label': 'Campus utilisation',
                  'value': 74,
                  'formatted': '74%',
                  'delta_percent': 4.0,
                  'sparkline': [68, 70, 74],
                },
              },
              'waiting_longer_than_sla': const <Object>[],
              'todays_schedule': [
                {
                  'booking_id': 'bk-10',
                  'reference': 'VH-2026-0010',
                  'venue_id': 'ven-1',
                  'venue_name': 'Main Auditorium',
                  'renter_name': 'Dr. Anita',
                  'title': 'IEEE Symposium',
                  'status': 'confirmed',
                  'starts_at': '2026-12-10T04:00:00Z',
                  'ends_at': '2026-12-10T08:00:00Z',
                  'attendees': 420,
                  'is_internal': false,
                },
              ],
              'upcoming_7_days': const <Object>[],
              'recent_activity': [
                {
                  'id': 'ev-1',
                  'booking_id': 'bk-10',
                  'booking_reference': 'VH-2026-0010',
                  'venue_name': 'Main Auditorium',
                  'event_type': 'approved',
                  'actor_name': 'Principal',
                  'from_status': 'under_review',
                  'to_status': 'approved',
                  'note': 'Approved with standard AV guidelines',
                  'created_at': '2026-12-10T08:30:00Z',
                },
              ],
            },
          );
        }
        if (path == '/staff/bookings' && opts.method == 'GET') {
          return (
            status: 200,
            body: {
              'items': [
                {
                  'id': 'bk-1',
                  'reference': 'VH-2026-0101',
                  'venue_id': 'ven-1',
                  'venue_name': 'Main Auditorium',
                  'user_id': 'u-1',
                  'renter_name': 'Meera Nair',
                  'renter_type': 'external_organisation',
                  'organisation': 'IEEE Bengaluru',
                  'starts_at': '2026-12-15T04:00:00Z',
                  'ends_at': '2026-12-15T08:00:00Z',
                  'status': 'requested',
                  'version': 2,
                  'total_paise': 4500000,
                  'attendees': 600,
                  'needs_principal': true,
                  'assigned_to_role': 'principal',
                  'event_title': 'South India Robotics Conclave',
                  'submitted_at': '2026-12-09T10:00:00Z',
                  'created_at': '2026-12-09T10:00:00Z',
                  'sla': {
                    'waiting_hours': 26.5,
                    'sla_hours': 24,
                    'is_breached': true,
                    'label': '26h waiting',
                  },
                },
              ],
              'next_cursor': null,
              'total_count': 1,
            },
          );
        }
        if (path == '/staff/bookings/bk-1' && opts.method == 'GET') {
          return (
            status: 200,
            body: {
              'id': 'bk-1',
              'reference': 'VH-2026-0101',
              'venue_id': 'ven-1',
              'venue_name': 'Main Auditorium',
              'venue_capacity': 850,
              'renter': {
                'id': 'u-1',
                'name': 'Meera Nair',
                'email': 'meera@ieee.org',
                'phone': '+91 98450 11223',
                'renter_type': 'external_organisation',
                'is_verified': true,
                'is_blocked': false,
                'organisation': 'IEEE Bengaluru',
                'gstin': '29AABCI1234F1Z5',
              },
              'renter_type': 'external_organisation',
              'starts_at': '2026-12-15T04:00:00Z',
              'ends_at': '2026-12-15T08:00:00Z',
              'buffer_minutes': 30,
              'status': 'approved',
              'version': 3,
              'total_paise': 4500000,
              'price_snapshot': {
                'lines': [
                  {
                    'key': 'base',
                    'label': 'Half-day venue rental',
                    'amount_paise': 3000000,
                  },
                ],
                'taxable_subtotal_paise': 3000000,
                'tax_paise': 540000,
                'deposit_paise': 960000,
                'total_paise': 4500000,
              },
              'event_details': {
                'title': 'South India Robotics Conclave',
                'event_type': 'Conference',
                'purpose': 'Annual technical keynote and exhibition.',
                'layout': 'Theatre',
              },
              'attendees': 600,
              'needs_principal': true,
              'assigned_to_role': 'principal',
              'escalation_reasons': ['Attendance above 500'],
              'escalation_matches': const <Object>[],
              'approval_progress': {
                'policy_name': 'High-capacity Auditorium Flow',
                'mode': 'sequential',
                'total_steps': 2,
                'completed_steps': 2,
                'steps': [
                  {
                    'id': 'st-1',
                    'step_order': 1,
                    'required_role': 'administration',
                    'status': 'approved',
                    'decided_by_name': 'Admin Officer',
                    'decided_at': '2026-12-10T07:00:00Z',
                  },
                ],
                'allowed_roles_now': ['principal'],
                'block_admin_only': true,
                'is_satisfied': true,
                'is_rejected': false,
                'summary_text': 'Approved',
              },
              'automatic_checks': [
                {
                  'key': 'conflict',
                  'status': 'pass',
                  'title': 'No calendar conflicts',
                  'explanation': 'Slot + 30m buffer clear.',
                },
              ],
              'conditions': ['Submit stage safety clearance 48h prior.'],
              'addons': [
                {
                  'addon_id': 'ad-1',
                  'name': 'Cordless microphones',
                  'unit': 'piece',
                  'qty': 4,
                  'unit_price_paise': 50000,
                },
              ],
              'documents': [
                {
                  'id': 'doc-1',
                  'kind': 'org_letter',
                  'filename': 'ieee_letter.pdf',
                  'mime': 'application/pdf',
                  'size': 20480,
                  'status': 'verified',
                  'preview_url': 'https://example.invalid/doc.pdf',
                },
              ],
              'renter_history': {
                'total_bookings': 4,
                'completed_bookings': 4,
                'cancelled_bookings': 0,
                'rejected_bookings': 0,
              },
              'timeline': const <Object>[],
              'notes': const <Object>[],
              'call_logs': const <Object>[],
              'sla': {'sla_hours': 24},
              'created_at': '2026-12-09T10:00:00Z',
            },
          );
        }
        if (path == '/staff/bookings/bk-1/decision') {
          return (
            status: 200,
            body: {
              'booking_id': 'bk-1',
              'reference': 'VH-2026-0101',
              'status': 'approved',
              'version': 3,
              'undo_token': 'undo-tok-123456',
              'undo_expires_at': '2026-12-10T09:00:06Z',
            },
          );
        }
        if (path == '/staff/bookings/bulk-decision') {
          return (
            status: 200,
            body: {
              'succeeded': 1,
              'failed': 0,
              'results': [
                {
                  'booking_id': 'bk-1',
                  'ok': true,
                  'status': 'approved',
                  'version': 3,
                },
              ],
            },
          );
        }
        if (path == '/staff/bookings/bk-1/override') {
          return (status: 200, body: {'id': 'bk-1'});
        }
        if (path == '/staff/reports/executive_summary') {
          return (
            status: 200,
            body: {
              'data': {
                'summary_paragraph': 'Campus utilisation stands at 74%.',
                'numbers': {
                  'total_bookings': 22,
                  'confirmed_bookings': 18,
                  'net_revenue_paise': 8400000,
                  'utilisation_percent': 74.0,
                  'pending_principal_approvals': 2,
                  'median_turnaround_hours': 3.5,
                },
              },
            },
          );
        }
        if (path == '/staff/reports/utilisation') {
          return (
            status: 200,
            body: {
              'data': {
                'overall_utilisation_percent': 74.0,
                'heatmap': [
                  {
                    'weekday': 1,
                    'weekday_label': 'Tue',
                    'hour': 10,
                    'booking_count': 3,
                    'booked_minutes': 180,
                  },
                ],
              },
            },
          );
        }
        if (path == '/staff/reports/revenue') {
          return (
            status: 200,
            body: {
              'data': {
                'series': [
                  {
                    'period': 'Dec 2026',
                    'gross_paise': 9000000,
                    'refunds_paise': 600000,
                    'net_paise': 8400000,
                    'payment_count': 12,
                  },
                ],
              },
            },
          );
        }
        if (path == '/staff/reports/approval_turnaround') {
          return (
            status: 200,
            body: {
              'data': {
                'median_hours': 3.5,
                'p95_hours': 18.0,
                'within_sla_percent': 92.0,
                'by_role': [
                  {
                    'role': 'principal',
                    'count': 14,
                    'median_hours': 3.5,
                    'p95_hours': 18.0,
                    'sla_percent': 92.0,
                  },
                ],
              },
            },
          );
        }
        if (path == '/staff/priority-reservations/preview' &&
            opts.method == 'POST') {
          return (
            status: 200,
            body: {
              'impacted_bookings': [
                {
                  'booking_id': 'bk-99',
                  'reference': 'VH-2026-0999',
                  'venue_name': 'Main Auditorium',
                  'event_title': 'External Hackathon',
                  'renter_name': 'Tech Club',
                  'starts_at': '2026-12-20T04:00:00Z',
                  'ends_at': '2026-12-20T09:00:00Z',
                  'status': 'approved',
                  'amount_paise': 2500000,
                },
              ],
            },
          );
        }
        if (path == '/staff/documents/doc-1' && opts.method == 'PATCH') {
          return (
            status: 200,
            body: {
              'id': 'doc-1',
              'kind': 'org_letter',
              'filename': 'ieee_letter.pdf',
              'mime': 'application/pdf',
              'size': 20480,
              'status': 'verified',
              'summary_note': 'Verified seal',
              'preview_url': 'https://example.invalid/doc.pdf',
            },
          );
        }
        if (path == '/staff/payments/pay-1/refund' && opts.method == 'POST') {
          return (status: 200, body: {'ok': true});
        }
        if (path == '/staff/deposits/dep-1/release' && opts.method == 'POST') {
          return (status: 200, body: {'ok': true});
        }
        if (path == '/staff/invoices/inv-1/reissue' && opts.method == 'POST') {
          return (status: 200, body: {'ok': true});
        }
        if (path == '/staff/invoices/inv-1/pdf' && opts.method == 'GET') {
          return (
            status: 200,
            body: Uint8List.fromList(<int>[37, 80, 68, 70, 45, 49, 46, 52]),
          );
        }
        if (path == '/staff/payments/reconciliation') {
          return (
            status: 200,
            body: {
              'date': '2026-12-10',
              'total_records': 5,
              'matched_count': 5,
              'mismatch_count': 0,
              'total_captured_paise': 3250000,
              'items': const <Object>[],
            },
          );
        }
        if (path == '/pass/verify/PASS-999') {
          return (
            status: 200,
            body: {
              'valid': true,
              'booking_id': 'bk-1',
              'reference': 'VH-2026-0101',
              'status': 'confirmed',
              'venue_name': 'Main Auditorium',
              'renter_name': 'Meera Nair',
              'attendees': 600,
            },
          );
        }
        return (status: 404, body: {'detail': 'Not mocked: $path'});
      });

      final stubDio = Dio(
        BaseOptions(baseUrl: 'http://localhost:8000/api/v1'),
      )..httpClientAdapter = adapter;

      final container = ProviderContainer(
        overrides: [
          apiConfigProvider.overrideWithValue(
            const ApiConfig(
              baseUrl: 'http://localhost:8000/api/v1',
              useFakeApi: false,
            ),
          ),
          dioProvider.overrideWithValue(stubDio),
        ],
      );
      addTearDown(container.dispose);

      final repo = container.read(staffConsoleRepositoryProvider);
      expect(repo, isA<HttpStaffConsoleRepository>());

      final me = _staffMeWith(
        const ['principal'],
        const [
          PermissionCode.bookingsView,
          PermissionCode.bookingsApprove,
          PermissionCode.bookingsOverride,
          PermissionCode.reportsView,
          PermissionCode.reportsExecutive,
          PermissionCode.priorityReserve,
          PermissionCode.paymentsView,
          PermissionCode.paymentsRefund,
          PermissionCode.depositsRelease,
          PermissionCode.invoicesView,
        ],
      );

      final dash = (await repo.getDashboard(staffMe: me)).getOrNull!;
      expect(dash.kpis.first.label, 'Awaiting decision');
      expect(dash.pendingQueue.single.referenceCode, 'VH-2026-0101');
      expect(dash.todaySchedule.single.venueName, 'Main Auditorium');
      expect(dash.executiveSummaryParagraph, 'Campus utilisation stands at 74%.');
      expect(dash.heatmap.single.intensity, 1.0);
      expect(dash.revenueSeries.single.netPaise, 8400000);
      expect(dash.recentActivity.single.bookingId, 'bk-10');

      final detail = (await repo.getBookingDetail('bk-1', staffMe: me)).getOrNull!;
      expect(detail.venueCapacity, 850);
      expect(detail.purpose, 'Annual technical keynote and exhibition.');
      expect(detail.documents.single.previewUrl, 'https://example.invalid/doc.pdf');

      final outcome = (await repo.decideBooking(
        bookingId: 'bk-1',
        decision: ApprovalDecision.approveWithConditions,
        expectedVersion: 2,
        staffMe: me,
        conditions: const ['Submit stage safety clearance 48h prior.'],
      ))
          .getOrNull!;
      expect(outcome.undoToken, 'undo-tok-123456');
      expect(outcome.booking.version, 3);
      expect(outcome.booking.quote.gstPaise, 540000);
      expect(outcome.booking.addons.single.quantity, 4);

      final bulk = (await repo.bulkDecide(
        bookingIds: const ['bk-1'],
        decision: ApprovalDecision.approve,
        staffMe: me,
      ))
          .getOrNull!;
      expect(bulk.succeeded, 1);
      expect(bulk.results.single.referenceCode, 'VH-2026-0101');

      final badOverride = await repo.overrideBooking(
        bookingId: 'bk-1',
        action: 'approve',
        reason: 'too short',
        staffMe: me,
      );
      expect(badOverride.isErr, isTrue);

      await repo.overrideBooking(
        bookingId: 'bk-1',
        action: 'approve',
        reason: 'Principal emergency academic convocation clearance.',
        staffMe: me,
      );
      final overrideReq = adapter.requests.lastWhere(
        (r) => r.path == '/staff/bookings/bk-1/override',
      );
      expect((overrideReq.data as Map)['action'], 'force_approve');

      final recon = (await repo.getReconciliation(
        DateTime.utc(2026, 12, 10),
        staffMe: me,
      ))
          .getOrNull!;
      expect(recon.matchedCount, 5);
      expect(recon.totalCapturedPaise, 3250000);

      final pass =
          (await repo.verifyPass('PASS-999', staffMe: me)).getOrNull!;
      expect(pass.valid, isTrue);
      expect(pass.referenceCode, 'VH-2026-0101');

      // Live document verification, payment refund, deposit release, invoice reissue & PDF bytes
      final verifiedDoc = (await repo.verifyDocument(
        bookingId: 'bk-1',
        documentId: 'doc-1',
        verified: true,
        note: 'Verified seal',
        staffMe: me,
      ))
          .getOrNull!;
      expect(verifiedDoc.status, DocumentStatus.verified);
      expect(verifiedDoc.summaryNote, 'Verified seal');

      final refundRes = await repo.refundPayment(
        paymentId: 'pay-1',
        amountPaise: 500000,
        reason: 'Event postponed by college',
        staffMe: me,
      );
      expect(refundRes.isOk, isTrue);

      final depRes = await repo.releaseDeposit(
        depositId: 'dep-1',
        deductionPaise: 0,
        notes: 'Clear handback',
        staffMe: me,
      );
      expect(depRes.isOk, isTrue);

      final reissueRes = await repo.reissueInvoice(
        invoiceId: 'inv-1',
        reason: 'Updated GSTIN address',
        staffMe: me,
      );
      expect(reissueRes.isOk, isTrue);

      final pdfBytes = (await repo.downloadInvoicePdfBytes(
        invoiceId: 'inv-1',
        staffMe: me,
      ))
          .getOrNull!;
      expect(String.fromCharCodes(pdfBytes.take(4)), '%PDF');

      // Live ReportsExecutiveApiRepository parsing (executive_summary + operational + priority preview)
      final reportsRepo = container.read(reportsExecutiveRepositoryProvider);
      expect(reportsRepo, isA<ReportsExecutiveApiRepository>());

      final exec = (await reportsRepo.getExecutiveOverview()).getOrNull!;
      expect(exec.summaryParagraph, 'Campus utilisation stands at 74%.');
      expect(exec.kpis, isNotEmpty);

      final turnaroundReport = (await reportsRepo.getOperationalReport(
        type: CanonicalReportType.approvalTurnaround,
      ))
          .getOrNull!;
      expect(turnaroundReport.tableRows, isNotEmpty);

      final impact = (await reportsRepo.previewPriorityImpact(
        venueId: 'ven-1',
        startsAtUtc: DateTime.utc(2026, 12, 20, 4),
        endsAtUtc: DateTime.utc(2026, 12, 20, 9),
      ))
          .getOrNull!;
      expect(impact.single.referenceCode, 'VH-2026-0999');
    });
  });

  group('StaffConsoleApp real GoRouter & RBAC integration', () {
    Future<ProviderContainer> mountApp(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1440, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [
          staffSharedPreferencesProvider.overrideWithValue(prefs),
          tokenStorageProvider.overrideWithValue(MemoryTokenStorage()),
          staffMotionPreferencesProvider.overrideWith(
            (_) => const MotionPreferences(reduceMotion: true),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const StaffConsoleApp(),
        ),
      );
      await tester.pumpAndSettle();
      return container;
    }

    testWidgets(
        'routes from StaffLoginScreen -> Principal Home -> Requests/Detail/Calendar/Reports/Priority & blocks /venues',
        (tester) async {
      final container = await mountApp(tester);

      // Unauthenticated renders real StaffLoginScreen
      expect(find.byType(StaffLoginScreen), findsOneWidget);

      // Sign in as Principal -> router auto-redirects to StaffDashboardScreen
      await container.read(authControllerProvider.notifier).signInStaff(
            email: 'principal@sjbit.edu.in',
            password: 'demo-local-password',
          );
      await container
          .read(authControllerProvider.notifier)
          .verifyStaffTwoFactor('000000');
      await tester.pumpAndSettle();

      expect(find.byType(StaffDashboardScreen), findsOneWidget);

      final router = container.read(staffRouterProvider)
        ..go('/requests');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(RequestQueueScreen), findsOneWidget);

      router.go('/requests/bk-1');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(RequestDecisionScreen), findsOneWidget);

      router.go('/calendar');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(MasterCalendarScreen), findsOneWidget);

      router.go('/reports');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(ReportsExecutiveScreen), findsOneWidget);

      router.go('/priority');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(PriorityReservationScreen), findsOneWidget);

      // Principal has merged Venues access but still lacks Setup/config -> RBAC guard shows /forbidden on /setup
      router.go('/venues');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(AdminHubScreen), findsOneWidget);

      router.go('/setup');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(ForbiddenStateView), findsOneWidget);
    });

    testWidgets('Super Admin accesses AdminHubScreen, SetupHubScreen & PaymentsOverviewScreen',
        (tester) async {
      final container = await mountApp(tester);

      await container.read(authControllerProvider.notifier).signInStaff(
            email: 'super@sjbit.edu.in',
            password: 'demo-local-password',
          );
      await container
          .read(authControllerProvider.notifier)
          .verifyStaffTwoFactor('000000');
      await tester.pumpAndSettle();

      final router = container.read(staffRouterProvider)
        ..go('/payments');
      await tester.pumpAndSettle();
      expect(find.byType(PaymentsOverviewScreen), findsOneWidget);

      router.go('/venues');
      await tester.pumpAndSettle();
      expect(find.byType(AdminHubScreen), findsOneWidget);

      router.go('/setup');
      await tester.pumpAndSettle();
      expect(find.byType(SetupHubScreen), findsOneWidget);

      router.go('/setup?tab=notification_centre');
      await tester.pumpAndSettle();
      expect(find.byType(SetupHubScreen), findsOneWidget);
      expect(find.text('Broadcast & Termux SMS Queue'), findsOneWidget);

      router.go('/setup?tab=hod');
      await tester.pumpAndSettle();
      expect(find.text('Broadcast & Termux SMS Queue'), findsOneWidget);
    });
  });
}
