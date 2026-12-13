import 'dart:io';
import 'dart:ui' as ui;

import 'package:auth/auth.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:staff_console/bootstrap/app_bootstrap.dart';
import 'package:staff_console/features/approvals_mobile/presentation/mobile_companion_screen.dart';
import 'package:staff_console/features/calendar/presentation/master_calendar_screen.dart';
import 'package:staff_console/features/dashboard/presentation/staff_dashboard_screen.dart';
import 'package:staff_console/features/requests/presentation/request_decision_screen.dart';
import 'package:staff_console/features/requests/presentation/request_queue_screen.dart';
import 'package:staff_console/l10n/app_localizations.dart';

Future<ProviderContainer> _signIn(String email) async {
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

Future<void> _captureWidgetPng(
  WidgetTester tester, {
  required ProviderContainer container,
  required Widget child,
  required Size size,
  required String outputPath,
  bool dark = false,
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final boundaryKey = GlobalKey();
  final isDesktop = size.width >= 1024;
  final theme =
      dark ? AppTheme.dark(isDesktop: isDesktop) : AppTheme.light(isDesktop: isDesktop);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MotionPreferencesScope(
        preferences: const MotionPreferences(reduceMotion: true),
        child: RepaintBoundary(
          key: boundaryKey,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: theme,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, widget) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(textScale),
              ),
              child: widget!,
            ),
            home: Scaffold(body: child),
          ),
        ),
      ),
    ),
  );
  await tester.runAsync(() async => Future<void>.delayed(const Duration(milliseconds: 50)));
  await tester.pumpAndSettle();

  expect(tester.takeException(), isNull);

  await tester.runAsync(() async {
    final renderObj = boundaryKey.currentContext?.findRenderObject();
    expect(renderObj, isA<RenderRepaintBoundary>());
    final boundary = renderObj! as RenderRepaintBoundary;
    final uiImage = await boundary.toImage();
    final byteData = await uiImage.toByteData(format: ui.ImageByteFormat.png);
    expect(byteData, isNotNull);
    final bytes = byteData!.buffer.asUint8List();
    expect(bytes.length, greaterThan(1024));

    final file = File(outputPath);
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(bytes);
    uiImage.dispose();
  });
}

void main() {
  testWidgets(
      'Decision screen renders cleanly & captures compact (390x844) and expanded (1280x900) screenshots',
      (tester) async {
    final container = await _signIn('principal@sjbit.edu.in');
    addTearDown(container.dispose);

    await _captureWidgetPng(
      tester,
      container: container,
      size: const Size(390, 844),
      outputPath: 'test/features/screenshots/decision_compact.png',
      child: const RequestDecisionScreen(bookingId: 'bk-001'),
    );

    await _captureWidgetPng(
      tester,
      container: container,
      size: const Size(1280, 900),
      outputPath: 'test/features/screenshots/decision_expanded.png',
      child: const RequestDecisionScreen(bookingId: 'bk-001'),
    );

    // Also verify Dark theme & 200% text scaling on Decision screen without overflow
    await _captureWidgetPng(
      tester,
      container: container,
      size: const Size(1280, 900),
      outputPath: 'test/features/goldens/decision_dark_200pct.png',
      dark: true,
      textScale: 2,
      child: const RequestDecisionScreen(bookingId: 'bk-001'),
    );
  });

  testWidgets(
      'Goldens for Dashboard (Principal & Administration), Queue, Calendar, and Mobile Approvals',
      (tester) async {
    final principalContainer = await _signIn('principal@sjbit.edu.in');
    addTearDown(principalContainer.dispose);

    await _captureWidgetPng(
      tester,
      container: principalContainer,
      size: const Size(1280, 900),
      outputPath: 'test/features/goldens/dashboard_principal.png',
      child: StaffDashboardScreen(
        onOpenRequest: (_) {},
        onOpenQueue: () {},
        onOpenCalendar: () {},
      ),
    );

    await _captureWidgetPng(
      tester,
      container: principalContainer,
      size: const Size(1280, 900),
      outputPath: 'test/features/goldens/requests_queue.png',
      child: RequestQueueScreen(onOpenRequest: (_) {}),
    );

    await _captureWidgetPng(
      tester,
      container: principalContainer,
      size: const Size(1280, 900),
      outputPath: 'test/features/goldens/master_calendar.png',
      child: MasterCalendarScreen(onOpenBooking: (_) {}),
    );

    await _captureWidgetPng(
      tester,
      container: principalContainer,
      size: const Size(390, 844),
      outputPath: 'test/features/goldens/mobile_approvals.png',
      child: MobileCompanionScreen(onOpenRequest: (_) {}),
    );

    final adminContainer = await _signIn('super@sjbit.edu.in');
    addTearDown(adminContainer.dispose);

    await _captureWidgetPng(
      tester,
      container: adminContainer,
      size: const Size(1280, 900),
      outputPath: 'test/features/goldens/dashboard_admin.png',
      child: StaffDashboardScreen(
        onOpenRequest: (_) {},
        onOpenQueue: () {},
        onOpenCalendar: () {},
      ),
    );
  });
}
