// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'SJB Venue Hub — Staff Console';

  @override
  String get consoleSubtitle => 'Quiet approval desk and campus schedule';

  @override
  String get navHome => 'Home';

  @override
  String get navRequests => 'Requests';

  @override
  String get navCalendar => 'Calendar';

  @override
  String get navReports => 'Reports';

  @override
  String get navVenues => 'Venues';

  @override
  String get navContent => 'Content';

  @override
  String get navPayments => 'Payments';

  @override
  String get navUsers => 'Users';

  @override
  String get navSetup => 'Setup';

  @override
  String get decisionApprove => 'Approve';

  @override
  String get decisionRequestChanges => 'Request changes';

  @override
  String get decisionReject => 'Reject';

  @override
  String get emptyQueueTitle => 'You are all caught up';

  @override
  String get emptyQueueBody =>
      'Every pending hall request has been reviewed and answered.';

  @override
  String get forbiddenTitle => 'Permission required';

  @override
  String get forbiddenBody =>
      'Your role does not include access to this section.';
}
