import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:venue_booking_app/app.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';

void main() {
  testWidgets('Renter app launches to themed Explore placeholder wired to FakeApi',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
        child: const VenueBookingApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('SJB Venue Hub'), findsOneWidget);
    expect(find.text('Main Auditorium'), findsOneWidget);
  });
}
