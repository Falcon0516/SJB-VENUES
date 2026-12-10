// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'SJB Venue Hub';

  @override
  String get brandTagline => 'Spaces for every occasion';

  @override
  String get skipLabel => 'Skip';

  @override
  String get getStarted => 'Get started';

  @override
  String get navExplore => 'Explore';

  @override
  String get navCustomise => 'Customise';

  @override
  String get navBookings => 'Bookings';

  @override
  String get navProfile => 'Profile';

  @override
  String get searchHint => 'Search halls, capacity, or campus wings';

  @override
  String get featuredVenues => 'Featured venues';

  @override
  String get allVenues => 'All venues';

  @override
  String get checkAvailability => 'Check availability';

  @override
  String get bookNow => 'Book now';

  @override
  String get requestVenue => 'Request venue';

  @override
  String get offlineNotice =>
      'You are offline. Saved passes and schedules remain available.';

  @override
  String get emptyVenuesTitle => 'No venues match your filters';

  @override
  String get emptyVenuesBody =>
      'Try clearing one or more filters to view all campus spaces.';
}
