import 'package:venue_booking_app/app.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';

Future<void> main() async {
  await runRenterAppBootstrap(
    appBuilder: () => const VenueBookingApp(),
  );
}
