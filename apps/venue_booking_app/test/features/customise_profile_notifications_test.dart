import 'dart:io';

import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:design_system/design_system.dart';
import 'package:dynamic_forms/dynamic_forms.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';
import 'package:venue_booking_app/features/booking_flow/models/booking_draft.dart';
import 'package:venue_booking_app/features/customise/customise.dart';
import 'package:venue_booking_app/features/notifications/notifications.dart';
import 'package:venue_booking_app/features/profile/profile.dart';

class _TestMemoryTokenStorage implements TokenStorage {
  StoredTokens? _tokens;

  @override
  Future<void> clear() async => _tokens = null;

  @override
  Future<String?> readAccessToken() async => _tokens?.accessToken;

  @override
  Future<String?> readRefreshToken() async => _tokens?.refreshToken;

  @override
  Future<void> saveTokens(StoredTokens tokens) async => _tokens = tokens;
}

Future<void> _pumpSafe(WidgetTester tester, {int ticks = 12}) async {
  for (var i = 0; i < ticks; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

Widget _wrapApp({
  required SharedPreferences prefs,
  required Widget home,
  Size viewport = const Size(430, 932),
}) {
  return ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      tokenStorageProvider.overrideWithValue(_TestMemoryTokenStorage()),
      apiConfigProvider.overrideWithValue(
        const ApiConfig(
          baseUrl: 'http://localhost:8080/api/v1',
          enableDebugLogs: false,
        ),
      ),
    ],
    child: MotionPreferencesScope(
      preferences: const MotionPreferences(),
      child: MediaQuery(
        data: MediaQueryData(size: viewport),
        child: MaterialApp(
          theme: AppTheme.light(isDesktop: viewport.width >= 1024),
          home: Scaffold(body: home),
        ),
      ),
    ),
  );
}

void main() {
  test('all 49 A08 assets exist inside apps/venue_booking_app/assets/', () {
    final banners = Directory('assets/decor/banners')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.webp'))
        .length;
    final events = Directory('assets/decor/events')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.webp'))
        .length;
    final objects = Directory('assets/decor/objects')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.webp'))
        .length;
    final video =
        File('assets/videos/confirmation_backdrop_portrait.mp4').existsSync();

    expect(banners, 6);
    expect(events, 14);
    expect(objects, 28);
    expect(video, isTrue);
  });

  testWidgets(
      'CustomisePage renders Guided form and Describe flow with chips and Best Match gauge',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await tester.binding.setSurfaceSize(const Size(430, 932));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    String? bookedSlug;
    BookingPrefillData? bookedPrefill;

    await tester.pumpWidget(
      _wrapApp(
        prefs: prefs,
        home: CustomisePage(
          onOpenVenueBooking: (slug, prefill) {
            bookedSlug = slug;
            bookedPrefill = prefill;
          },
        ),
      ),
    );
    await _pumpSafe(tester, ticks: 16);

    expect(find.text('Plan your event'), findsOneWidget);
    expect(find.byType(DynamicFormRenderer), findsOneWidget);

    // Switch to Describe natural-language planner
    await tester.tap(find.text('Describe'));
    await _pumpSafe(tester);

    // Pick first canonical example prompt & extract requirements
    await tester.tap(find.textContaining('Academic symposium for 450 guests'));
    await _pumpSafe(tester);
    await tester.tap(find.text('Extract requirements'));
    await _pumpSafe(tester, ticks: 14);

    expect(find.text('Confirmed requirements'), findsOneWidget);
    expect(find.text('Confirm and find venues'), findsOneWidget);

    await tester.ensureVisible(find.text('Confirm and find venues'));
    await tester.tap(find.text('Confirm and find venues'));
    await _pumpSafe(tester, ticks: 16);

    expect(find.text('Best match'), findsOneWidget);
    expect(find.byType(MatchGauge), findsWidgets);

    await tester.ensureVisible(find.text('View and book').first);
    await tester.tap(find.text('View and book').first);
    await _pumpSafe(tester);

    expect(bookedSlug, isNotNull);
    expect(bookedPrefill, isNotNull);
  });

  testWidgets(
      'ProfilePage displays billing info, edit sheet GSTIN validation, vault subpages, theme toggle, and delete confirmation',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await tester.binding.setSurfaceSize(const Size(430, 932));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _wrapApp(
        prefs: prefs,
        home: ProfilePage(
          onOpenDocuments: () {},
          onOpenPayments: () {},
          onOpenNotificationPreferences: () {},
          onOpenHelp: () {},
          onSignedOut: () {},
        ),
      ),
    );
    await _pumpSafe(tester, ticks: 16);

    expect(find.text('Personal & billing'), findsOneWidget);
    expect(find.text('Additional details'), findsOneWidget);

    // Open Edit bottom sheet & test GSTIN validation
    await tester.tap(find.text('Edit'));
    await _pumpSafe(tester);
    expect(find.byType(ProfileEditSheet), findsOneWidget);
    await tester.enterText(
      find.descendant(
        of: find.byType(ProfileEditSheet),
        matching: find.descendant(
          of: find.widgetWithText(AppTextField, 'GSTIN (optional)'),
          matching: find.byType(TextField),
        ),
      ),
      'BADGST',
    );
    await _pumpSafe(tester);
    await tester.scrollUntilVisible(
      find.text('Save changes'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Save changes'));
    await _pumpSafe(tester);
    expect(find.textContaining('15 characters'), findsOneWidget);
    Navigator.of(tester.element(find.byType(ProfileEditSheet))).pop();
    await _pumpSafe(tester);

    // Toggle dark theme and reduce motion
    await tester.scrollUntilVisible(
      find.text('Reduce motion'),
      260,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Dark'));
    await _pumpSafe(tester);
    await tester.tap(find.text('Dark'));
    await _pumpSafe(tester);
    final ctx = tester.element(find.byType(ProfilePage));
    final container = ProviderScope.containerOf(ctx);
    expect(container.read(themeModeProvider), ThemeMode.dark);

    await tester.ensureVisible(find.text('Reduce motion'));
    await _pumpSafe(tester);
    await tester.tap(find.text('Reduce motion'));
    await _pumpSafe(tester);
    expect(container.read(motionPreferencesProvider).reduceMotion, isTrue);

    // Open Delete my account confirmation sheet
    await tester.scrollUntilVisible(
      find.text('Delete my account'),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Delete my account'));
    await _pumpSafe(tester);
    await tester.tap(find.text('Delete my account'));
    await _pumpSafe(tester);
    expect(find.byType(ConfirmationSheet), findsOneWidget);
    await tester.tap(find.text('Keep account'));
    await _pumpSafe(tester);

    // Verify vault, payments, help subpages render cleanly
    await tester.pumpWidget(
      _wrapApp(
        prefs: prefs,
        home: DocumentsVaultPage(onBack: () {}),
      ),
    );
    await _pumpSafe(tester);
    expect(find.text('Documents vault'), findsOneWidget);

    await tester.pumpWidget(
      _wrapApp(
        prefs: prefs,
        home: PaymentsHistoryPage(onBack: () {}, onOpenBooking: (_) {}),
      ),
    );
    await _pumpSafe(tester);
    expect(find.text('Payments & invoices'), findsOneWidget);

    await tester.pumpWidget(
      _wrapApp(
        prefs: prefs,
        home: HelpAndPoliciesPage(onBack: () {}),
      ),
    );
    await _pumpSafe(tester);
    expect(find.text('Help & campus policies'), findsOneWidget);
  });

  testWidgets(
      'NotificationsPage filters unread & marks all read; NotificationPreferencesPage registers device',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await tester.binding.setSurfaceSize(const Size(430, 932));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _wrapApp(
        prefs: prefs,
        home: NotificationsPage(
          onBack: () {},
          onOpenBooking: (_) {},
          onOpenPayment: (_) {},
          onOpenPreferences: () {},
        ),
      ),
    );
    await _pumpSafe(tester, ticks: 16);

    expect(find.text('Notifications'), findsOneWidget);
    expect(find.text('Mark all read'), findsOneWidget);

    await tester.tap(find.textContaining('Unread ('));
    await _pumpSafe(tester);

    await tester.tap(find.text('Mark all read'));
    await _pumpSafe(tester);
    expect(find.text('Unread (0)'), findsOneWidget);

    // Verify notification preferences subpage
    await tester.pumpWidget(
      _wrapApp(
        prefs: prefs,
        home: NotificationPreferencesPage(onBack: () {}),
      ),
    );
    await _pumpSafe(tester);
    expect(find.text('Notification preferences'), findsOneWidget);
    await tester.drag(find.byType(ListView).first, const Offset(0, -500));
    await _pumpSafe(tester);
    await tester.tap(find.text('Enable'));
    await _pumpSafe(tester);
    expect(
      find.text('Push notifications enabled on this device'),
      findsOneWidget,
    );
  });
}
