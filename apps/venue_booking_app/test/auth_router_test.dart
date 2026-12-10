import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venue_booking_app/features/auth/auth.dart';
import 'package:venue_booking_app/features/explore/explore.dart';

import 'test_helpers.dart';

void main() {
  testWidgets('Unauthenticated visit to /bookings redirects to /login?from=%2Fbookings and resumes after demo login',
      (tester) async {
    final prefs = await initMockPrefs({
      'sjb_splash_has_launched': true,
      'sjb_intro_seen': true,
    });

    await tester.pumpWidget(
      buildTestRouterApp(
        prefs: prefs,
        initialLocation: '/bookings',
        env: const AppEnv(
          apiBaseUrl: 'http://localhost:8000/api/v1',
          environment: AppEnvMode.local,
          authMode: AuthMode.dev,
          useFakeApi: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Welcome'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('Continue with phone'), findsOneWidget);
    expect(find.text('Continue with email'), findsOneWidget);
    expect(find.text('Use demo account'), findsOneWidget);

    await tester.tap(find.text('Use demo account'));
    await tester.pumpAndSettle();

    expect(find.text('Your bookings'), findsOneWidget);
  });

  testWidgets('Login hides demo account link in production env and renders split layout on expanded',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final prefs = await initMockPrefs();
    await tester.pumpWidget(
      buildTestRouterApp(
        prefs: prefs,
        initialLocation: '/login',
        env: const AppEnv(
          apiBaseUrl: 'https://venues.sjbit.edu.in/api/v1',
          environment: AppEnvMode.production,
          authMode: AuthMode.firebase,
          useFakeApi: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Use demo account'), findsNothing);
    expect(
      find.text('A quiet atrium for lectures, convocations, and civic gatherings.'),
      findsOneWidget,
    );
  });

  testWidgets('Phone login validates +91 number and handles OTP error + success + onboarding',
      (tester) async {
    final prefs = await initMockPrefs();
    await tester.pumpWidget(
      buildTestRouterApp(
        prefs: prefs,
        initialLocation: '/login/phone',
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Send verification code'));
    await tester.pump();
    expect(find.text('Mobile number is required.'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '9845012345');
    await tester.tap(find.text('Send verification code'));
    await tester.pumpAndSettle();

    expect(find.text('Verify your code'), findsOneWidget);

    // Wrong OTP triggers error text
    await tester.enterText(find.byType(TextField).first, '999999');
    await tester.pumpAndSettle();
    expect(
      find.text('Verification code does not match. Use 123456 in dev mode.'),
      findsOneWidget,
    );

    // Valid dev OTP completes verification
    await tester.enterText(find.byType(TextField).first, '123456');
    await tester.pumpAndSettle();
    expect(find.byType(ExplorePage), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Featured venues'),
      250,
      scrollable: find.descendant(
        of: find.byType(ExplorePage),
        matching: find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        ),
      ),
    );
    expect(find.text('Featured venues'), findsOneWidget);
  });

  testWidgets('Email OTP -> Set password strength meter -> Profile onboarding -> Policies',
      (tester) async {
    final prefs = await initMockPrefs();
    await tester.pumpWidget(
      buildTestRouterApp(
        prefs: prefs,
        initialLocation: '/login/email',
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Email me a code'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'asha.rao@example.org');
    await tester.tap(find.text('Send verification code'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '123456');
    await tester.pumpAndSettle();

    expect(find.text('Set your password'), findsOneWidget);
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'StrongPass1');
    await tester.pump();
    expect(find.text('Strength: Strong'), findsOneWidget);
    await tester.enterText(fields.at(1), 'StrongPass1');
    await tester.tap(find.text('Save password'));
    await tester.pumpAndSettle();

    // Seeded demo profile is already complete, so explore renders
    expect(find.byType(ExplorePage), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Featured venues'),
      250,
      scrollable: find.descendant(
        of: find.byType(ExplorePage),
        matching: find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        ),
      ),
    );
    expect(find.text('Featured venues'), findsOneWidget);

    // Also verify ProfileOnboardingPage directly renders dynamic profile form & policy links
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pumpWidget(
      buildTestRouterApp(
        prefs: prefs,
        initialLocation: '/onboarding/profile',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Complete your profile'), findsOneWidget);
    expect(find.text('Booking terms'), findsOneWidget);
    await tester.ensureVisible(find.text('Booking terms'));
    await tester.tap(find.text('Booking terms'));
    await tester.pumpAndSettle();
    expect(find.text('Venue booking terms'), findsOneWidget);
  });

  test('sanitizeAuthReturnRoute rejects external URLs and loops', () {
    expect(sanitizeAuthReturnRoute(null), '/explore');
    expect(sanitizeAuthReturnRoute('https://evil.example'), '/explore');
    expect(sanitizeAuthReturnRoute('//evil.example/path'), '/explore');
    expect(sanitizeAuthReturnRoute('/login?from=/x'), '/explore');
    expect(sanitizeAuthReturnRoute('%2Fbookings%2Fbk-002'), '/bookings/bk-002');
  });
}
