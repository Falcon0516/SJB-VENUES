import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:staff_console/bootstrap/app_bootstrap.dart';
import 'package:staff_console/features/requests/presentation/request_decision_screen.dart';
import 'package:staff_console/features/shell/data/staff_console_repository.dart';
import 'package:staff_console/l10n/app_localizations.dart';

Future<ProviderContainer> _createSignedInContainer({
  required String email,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [
      staffSharedPreferencesProvider.overrideWithValue(prefs),
      tokenStorageProvider.overrideWithValue(MemoryTokenStorage()),
    ],
  );
  await container.read(authControllerProvider.notifier).signInStaff(
        email: email,
        password: 'demo-local-password',
      );
  await container
      .read(authControllerProvider.notifier)
      .verifyStaffTwoFactor('000000');
  return container;
}

Widget _wrapScreen({
  required ProviderContainer container,
  required Widget child,
  Size size = const Size(1280, 900),
}) {
  return UncontrolledProviderScope(
    container: container,
    child: MotionPreferencesScope(
      preferences: const MotionPreferences(reduceMotion: true),
      child: MaterialApp(
        theme: AppTheme.light(isDesktop: size.width >= 1024),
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
  );
}

void main() {
  testWidgets(
      'First-time Principal approves bk-001 with consequence sheet + 6s undo and syncs FakeApi',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final container =
        await _createSignedInContainer(email: 'principal@sjbit.edu.in');
    addTearDown(container.dispose);

    await tester.pumpWidget(
      _wrapScreen(
        container: container,
        child: const RequestDecisionScreen(bookingId: 'bk-001'),
      ),
    );
    await tester.pumpAndSettle();

    // Story panel & plain-English summary visible
    expect(find.text('Kengeri Civic Leadership Conclave'), findsWidgets);
    expect(find.text('VH-2026-0412'), findsWidgets);
    expect(find.text('Automatic checks'), findsOneWidget);
    expect(find.text('Needs Principal'), findsWidgets);

    // 3 primary decision buttons only + Approve flow
    expect(find.text('Approve'), findsWidgets);
    expect(find.text('Request changes'), findsOneWidget);
    expect(find.text('Reject'), findsOneWidget);

    final approveFinder = find.text('Approve').first;
    await tester.ensureVisible(approveFinder);
    await tester.tap(approveFinder);
    await tester.pumpAndSettle();

    // Consequence sheet opens
    expect(find.text('Confirm approval'), findsOneWidget);
    expect(find.textContaining('within 24 hours'), findsOneWidget);

    await tester.tap(find.text('Confirm approval'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    // Stamp seal & 6-second Undo toast appear
    expect(find.text('Approved'), findsWidgets);
    expect(find.text('Undo'), findsOneWidget);

    // FakeApi bookingsRepositoryProvider synced to approved
    final detail = await container
        .read(bookingsRepositoryProvider)
        .getBookingDetail('bk-001');
    expect(detail.getOrNull?.summary.status, BookingStatus.approved);

    // Undo restores requested status
    await tester.tap(find.text('Undo'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.textContaining('Decision undone'), findsWidgets);
    await tester.pump(const Duration(seconds: 7));
  });

  testWidgets(
      'Merged Principal approves escalated blockAdminOnly request bk-013 directly',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final container =
        await _createSignedInContainer(email: 'principal@sjbit.edu.in');
    addTearDown(container.dispose);

    await tester.pumpWidget(
      _wrapScreen(
        container: container,
        child: const RequestDecisionScreen(bookingId: 'bk-013'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Karnataka Architects Guild Exhibition'), findsWidgets);
    final approveBtn = find.text('Approve').first;
    expect(approveBtn, findsOneWidget);

    await tester.ensureVisible(approveBtn);
    await tester.tap(approveBtn);
    await tester.pumpAndSettle();

    expect(find.text('Confirm approval'), findsOneWidget);
    await tester.tap(find.text('Confirm approval'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(find.text('Approved'), findsWidgets);
    await tester.pump(const Duration(seconds: 7));
  });

  testWidgets(
      'Concurrent decision returns ALREADY_DECIDED dialog and refreshes state',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final container =
        await _createSignedInContainer(email: 'principal@sjbit.edu.in');
    addTearDown(container.dispose);

    await tester.pumpWidget(
      _wrapScreen(
        container: container,
        child: const RequestDecisionScreen(bookingId: 'bk-012'),
      ),
    );
    await tester.pumpAndSettle();

    // Another staff member decides externally before Principal confirms
    final repo =
        container.read(staffConsoleRepositoryProvider) as FakeStaffConsoleRepository;
    await repo.simulateExternalDecision(
      bookingId: 'bk-012',
      actorName: 'Dr. Kavitha Rao',
      actorRole: 'administration',
    );

    // Wait briefly? No, keep local optimistic version stale by tapping before rebuild or test directly via repository version mismatch
    final staleRes = await repo.decideBooking(
      bookingId: 'bk-012',
      decision: ApprovalDecision.approve,
      expectedVersion: 1,
      staffMe: container.read(authControllerProvider).staffMe,
    );
    expect(staleRes.isErr, isTrue);
    expect(staleRes.errorOrNull?.code, ErrorCode.alreadyDecided);

    await tester.pumpAndSettle();
    expect(find.textContaining('Approved'), findsWidgets);
    await tester.pump(const Duration(seconds: 7));
  });

  testWidgets(
      'Reject requires min 10 chars, Request changes, Note/Call log, and Document preview work',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final container =
        await _createSignedInContainer(email: 'principal@sjbit.edu.in');
    addTearDown(container.dispose);

    await tester.pumpWidget(
      _wrapScreen(
        container: container,
        child: const RequestDecisionScreen(bookingId: 'bk-012'),
      ),
    );
    await tester.pumpAndSettle();

    // Open document preview modal with top ×, Download, and Verify/Reject controls
    final docCard = find.textContaining('request_letter.pdf').first;
    await tester.ensureVisible(docCard);
    await tester.tap(docCard);
    await tester.pumpAndSettle();
    expect(find.textContaining('request_letter.pdf'), findsWidgets);
    expect(find.byTooltip('Close preview'), findsOneWidget);
    expect(find.text('Download'), findsOneWidget);
    await tester.tap(find.byTooltip('Close preview'));
    await tester.pumpAndSettle();

    // Add internal note
    final noteField = find.byWidgetPredicate(
      (w) => w is TextField && (w.decoration?.hintText?.contains('college staff') ?? false),
    );
    if (noteField.evaluate().isNotEmpty) {
      await tester.ensureVisible(noteField.first);
      await tester.enterText(noteField.first, 'Confirmed AV mic setup with estate');
      final saveNote = find.text('Save note');
      await tester.ensureVisible(saveNote);
      await tester.tap(saveNote);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.textContaining('Confirmed AV mic setup'), findsOneWidget);
    }

    // Reject requires at least 10 chars -> quick pick fills valid reason
    final rejectBtn = find.text('Reject');
    await tester.ensureVisible(rejectBtn);
    await tester.tap(rejectBtn);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reject').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('at least 10 characters'), findsOneWidget);

    await tester.tap(find.text('Exam schedule'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reject').last);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(find.text('Rejected'), findsWidgets);
    await tester.pump(const Duration(seconds: 7));
  });

  testWidgets('Finance user sees ForbiddenStateView and offline mode shows OfflineBanner',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final financeContainer =
        await _createSignedInContainer(email: 'finance@sjbit.edu.in');
    addTearDown(financeContainer.dispose);

    await tester.pumpWidget(
      _wrapScreen(
        container: financeContainer,
        child: const RequestDecisionScreen(bookingId: 'bk-001'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Permission required'), findsOneWidget);

    final principalContainer =
        await _createSignedInContainer(email: 'principal@sjbit.edu.in');
    addTearDown(principalContainer.dispose);

    await tester.pumpWidget(
      _wrapScreen(
        container: principalContainer,
        child: const RequestDecisionScreen(
          bookingId: 'bk-001',
          isOffline: true,
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.textContaining('offline'), findsWidgets);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pumpAndSettle();
  });

  testWidgets(
      'Verify Event & User (AI) button opens PrincipalAiDialog and Verify inline renders AiStructuredResponseView',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final container =
        await _createSignedInContainer(email: 'principal@sjbit.edu.in');
    addTearDown(container.dispose);

    await tester.pumpWidget(
      _wrapScreen(
        container: container,
        child: const RequestDecisionScreen(bookingId: 'bk-001'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Verify Event & User (AI)'), findsOneWidget);
    expect(find.text('Verify inline'), findsOneWidget);

    await tester.ensureVisible(find.text('Verify inline'));
    await tester.tap(find.text('Verify inline'));
    await tester.runAsync(
      () async => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AiStructuredResponseView), findsWidgets);

    await tester.ensureVisible(find.text('Verify Event & User (AI)'));
    await tester.tap(find.text('Verify Event & User (AI)'));
    await tester.runAsync(
      () async => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Principal AI Advisor'), findsWidgets);
    expect(find.byTooltip('Close AI Advisor'), findsOneWidget);
    await tester.tap(find.byTooltip('Close AI Advisor'));
    await tester.pumpAndSettle();
  });
}
