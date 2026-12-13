import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:staff_console/bootstrap/app_bootstrap.dart';
import 'package:staff_console/features/admin/presentation/admin_providers.dart';
import 'package:staff_console/features/auth_staff/presentation/staff_login_screen.dart';
import 'package:staff_console/features/shell/presentation/staff_navigation.dart';
import 'package:staff_console/features/shell/presentation/staff_realtime_controller.dart';
import 'package:staff_console/features/shell/presentation/staff_shell.dart';

Future<ProviderContainer> _createLoginContainer({
  required AppEnv env,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  return ProviderContainer(
    overrides: [
      ...buildStaffSessionIsolationOverrides(),
      appEnvProvider.overrideWithValue(env),
      staffSharedPreferencesProvider.overrideWithValue(prefs),
      tokenStorageProvider.overrideWithValue(MemoryTokenStorage()),
    ],
  );
}

Widget _wrapScreen({
  required ProviderContainer container,
  required Widget child,
}) {
  return UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      theme: AppTheme.light(isDesktop: true),
      home: child,
    ),
  );
}

void main() {
  testWidgets(
      'StaffLoginScreen shows Demo fill with Principal & Super Admin options and hides Administration login',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final localLiveContainer = await _createLoginContainer(
      env: const AppEnv(
        apiBaseUrl: 'https://sjb.187.127.150.33.sslip.io/api/v1',
        environment: AppEnvMode.local,
        authMode: AuthMode.dev,
        useFakeApi: true,
      ),
    );
    addTearDown(localLiveContainer.dispose);

    var signedInCount = 0;

    await tester.pumpWidget(
      _wrapScreen(
        container: localLiveContainer,
        child: StaffLoginScreen(onSignedIn: () => signedInCount++),
      ),
    );
    await tester.pumpAndSettle();

    // Administration quick chip is gone; official @sjbit.edu.in domain shown
    expect(find.text('Administration'), findsNothing);
    expect(find.text('Principal'), findsOneWidget);
    expect(find.text('Super Admin'), findsOneWidget);
    expect(find.text('Demo fill'), findsOneWidget);

    // Tap Demo fill -> asks Principal login or Super Admin login
    await tester.tap(find.text('Demo fill'));
    await tester.pumpAndSettle();

    expect(find.text('Demo fill · Choose login'), findsOneWidget);
    expect(find.text('Principal login'), findsOneWidget);
    expect(find.text('Super Admin login'), findsOneWidget);

    // Choose Principal login -> auto signs in & completes 2FA -> triggers redirect
    await tester.tap(find.text('Principal login'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(signedInCount, 1);
    final authAfterPrincipal = localLiveContainer.read(authControllerProvider);
    expect(authAfterPrincipal.isStaff, isTrue);
    expect(authAfterPrincipal.staffMe?.user.email, 'principal@sjbit.edu.in');
    expect(authAfterPrincipal.staffMe?.roles, contains('principal'));
    expect(
      authAfterPrincipal.staffMe?.hasPermission(PermissionCode.venuesEdit),
      isTrue,
    );
    expect(
      authAfterPrincipal.staffMe
          ?.hasPermission(PermissionCode.configEscalation),
      isFalse,
    );
  });

  testWidgets(
      'Demo fill picker supports Super Admin login and is hidden in production env',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final container = await _createLoginContainer(
      env: const AppEnv(
        apiBaseUrl: 'https://sjb.187.127.150.33.sslip.io/api/v1',
        environment: AppEnvMode.local,
        authMode: AuthMode.dev,
        useFakeApi: true,
      ),
    );
    addTearDown(container.dispose);

    var signedInCount = 0;

    await tester.pumpWidget(
      _wrapScreen(
        container: container,
        child: StaffLoginScreen(onSignedIn: () => signedInCount++),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Demo fill'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Super Admin login'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(signedInCount, 1);
    final authSuper = container.read(authControllerProvider);
    expect(authSuper.staffMe?.user.email, 'super@sjbit.edu.in');
    expect(authSuper.staffMe?.roles, contains('super_admin'));

    // Production env hides Demo fill button cleanly
    final prodContainer = await _createLoginContainer(
      env: const AppEnv(
        apiBaseUrl: 'https://sjb.187.127.150.33.sslip.io/api/v1',
        environment: AppEnvMode.production,
        authMode: AuthMode.firebase,
        useFakeApi: false,
      ),
    );
    addTearDown(prodContainer.dispose);

    await tester.pumpWidget(
      _wrapScreen(
        container: prodContainer,
        child: const StaffLoginScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Demo fill'), findsNothing);
  });

  testWidgets(
      'StaffConsoleShell auto-refresh timer periodically invalidates active route providers without flicker',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    var venuesFetchCount = 0;

    final container = ProviderContainer(
      overrides: [
        ...buildStaffSessionIsolationOverrides(),
        staffSharedPreferencesProvider.overrideWithValue(prefs),
        tokenStorageProvider.overrideWithValue(MemoryTokenStorage()),
        staffAutoRefreshIntervalProvider
            .overrideWithValue(const Duration(milliseconds: 80)),
        adminVenuesProvider.overrideWith((ref) async {
          venuesFetchCount++;
          return const [];
        }),
      ],
    );
    addTearDown(container.dispose);

    await container.read(authControllerProvider.notifier).signInStaff(
          email: 'principal@sjbit.edu.in',
          password: 'demo-local-password',
        );
    await container
        .read(authControllerProvider.notifier)
        .verifyStaffTwoFactor('000000');

    await tester.pumpWidget(
      _wrapScreen(
        container: container,
        child: StaffConsoleShell(
          currentLocation: StaffConsoleRoutes.venues,
          onNavigate: (_) {},
          child: Consumer(
            builder: (context, ref, _) {
              final venues = ref.watch(adminVenuesProvider);
              return Center(
                child: Text('Venues loaded: ${venues.valueOrNull?.length ?? -1}'),
              );
            },
          ),
        ),
      ),
    );
    await tester.pump();
    final initialCount = venuesFetchCount;
    expect(initialCount, greaterThanOrEqualTo(1));

    await tester.pump(const Duration(milliseconds: 220));
    expect(venuesFetchCount, greaterThan(initialCount));
    expect(find.text('Venues loaded: 0'), findsOneWidget);
  });
}
