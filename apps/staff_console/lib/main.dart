import 'package:staff_console/app.dart';
import 'package:staff_console/bootstrap/app_bootstrap.dart';

Future<void> main() async {
  await runStaffConsoleBootstrap(
    appBuilder: () => const StaffConsoleApp(),
  );
}
