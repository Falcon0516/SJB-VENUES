import 'package:auth/auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:staff_console/app.dart';
import 'package:staff_console/bootstrap/app_bootstrap.dart';

void main() {
  testWidgets(
      'Staff Console launches to role-adaptive placeholder home wired to FakeApi',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    final container = ProviderContainer(
      overrides: [
        staffSharedPreferencesProvider.overrideWithValue(prefs),
        tokenStorageProvider.overrideWithValue(MemoryTokenStorage()),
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
      UncontrolledProviderScope(
        container: container,
        child: const StaffConsoleApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Home'), findsWidgets);
    expect(find.text('Needs your decision'), findsOneWidget);
    expect(find.text('Awaiting decision'), findsOneWidget);
    // Principal does not have venues.edit or config.escalation
    expect(find.text('Venues'), findsNothing);
    expect(find.text('Setup'), findsNothing);
  });
}
