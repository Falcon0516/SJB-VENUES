import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';
import 'package:venue_booking_app/features/auth/auth.dart';
import 'package:venue_booking_app/features/explore/explore.dart';
import 'package:venue_booking_app/router/app_router.dart';

import 'test_helpers.dart';

void main() {
  testWidgets(
      'ProfileOnboardingPage Demo fill populates profile details and checks terms in non-production',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final prefs = await initMockPrefs();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appEnvProvider.overrideWithValue(
            const AppEnv(
              apiBaseUrl: 'https://sjb.187.127.150.33.sslip.io/api/v1',
              environment: AppEnvMode.local,
              authMode: AuthMode.dev,
              useFakeApi: true,
            ),
          ),
          profileFormDefinitionProvider.overrideWith(
            (ref) async => const FormDefinitionDto(
              key: FormKey.profile,
              version: 1,
              title: 'Profile details',
              sections: [
                FormSectionDto(
                  id: 'billing',
                  title: 'Billing',
                  fields: [
                    FormFieldDto(
                      key: 'gstin',
                      type: 'text',
                      label: 'GSTIN',
                    ),
                    FormFieldDto(
                      key: 'billing_address',
                      type: 'long_text',
                      label: 'Billing address',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(isDesktop: true),
          home: const ProfileOnboardingPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Complete your profile'), findsOneWidget);
    expect(find.text('Demo fill'), findsOneWidget);

    await tester.tap(find.text('Demo fill'));
    await tester.pumpAndSettle();

    final firstPersona = kDemoRenterPersonas.first;
    final expectedGstin = DemoFillCycler.validGstinOrEmpty(firstPersona);
    expect(find.text(firstPersona.name), findsWidgets);
    expect(find.text(firstPersona.organisationName), findsWidgets);
    expect(find.text(firstPersona.profession), findsWidgets);
    expect(find.text(expectedGstin), findsWidgets);
    expect(Validators.gstin(expectedGstin), isNull);

    final checkbox = tester.widget<Checkbox>(find.byType(Checkbox));
    expect(checkbox.value, isTrue);

    // Second tap cycles deterministically to the 2nd persona (Ananya Rao)
    await tester.tap(find.text('Demo fill'));
    await tester.pumpAndSettle();

    final secondPersona = kDemoRenterPersonas[1];
    expect(find.text(secondPersona.name), findsWidgets);
    expect(find.text(secondPersona.organisationName), findsWidgets);
    expect(find.text(secondPersona.profession), findsWidgets);

    // Production env hides Demo fill button cleanly
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('profile-prod-scope'),
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appEnvProvider.overrideWithValue(
            const AppEnv(
              apiBaseUrl: 'https://venues.sjbit.edu.in/api/v1',
              environment: AppEnvMode.production,
              authMode: AuthMode.firebase,
              useFakeApi: false,
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(isDesktop: true),
          home: const ProfileOnboardingPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Demo fill'), findsNothing);
  });

  testWidgets(
      'Venue Hub Explore auto-refresh periodically invalidates venue feed without flashing skeletons',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final prefs = await initMockPrefs({
      'sjb_splash_has_launched': true,
      'sjb_intro_seen': true,
    });
    var activeVenuesCalls = 0;

    await tester.pumpWidget(
      buildTestRouterApp(
        prefs: prefs,
        extraOverrides: [
          renterAutoRefreshIntervalProvider
              .overrideWithValue(const Duration(milliseconds: 80)),
          exploreAllActiveVenuesProvider.overrideWith((ref) async {
            activeVenuesCalls++;
            return const [];
          }),
        ],
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final initialCalls = activeVenuesCalls;
    expect(initialCalls, greaterThanOrEqualTo(1));

    await tester.pump(const Duration(milliseconds: 220));
    expect(activeVenuesCalls, greaterThan(initialCalls));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 400));
  });
}
