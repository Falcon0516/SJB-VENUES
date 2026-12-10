import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:venue_booking_app/app.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';
import 'package:venue_booking_app/l10n/app_localizations.dart';
import 'package:venue_booking_app/router/app_router.dart';

Future<SharedPreferences> initMockPrefs([
  Map<String, Object> values = const {},
]) async {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

Widget buildTestRouterApp({
  required SharedPreferences prefs,
  String initialLocation = '/explore',
  ThemeMode themeMode = ThemeMode.light,
  bool reduceMotion = true,
  double textScale = 1.0,
  AppEnv? env,
  List<Override> extraOverrides = const [],
}) {
  return ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      routerInitialLocationProvider.overrideWithValue(initialLocation),
      themeModeProvider.overrideWith((ref) => themeMode),
      motionPreferencesProvider.overrideWith(
        (ref) => MotionPreferences(reduceMotion: reduceMotion),
      ),
      if (env != null) appEnvProvider.overrideWithValue(env),
      tokenStorageProvider.overrideWithValue(MemoryTokenStorage()),
      ...extraOverrides,
    ],
    child: Consumer(
      builder: (context, ref, _) {
        const app = VenueBookingApp();
        if (textScale == 1.0) return app;
        return MediaQuery(
          data: MediaQueryData.fromView(
            View.of(context),
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: app,
        );
      },
    ),
  );
}

Widget buildTestMaterialWidget({
  required SharedPreferences prefs,
  required Widget child,
  ThemeMode themeMode = ThemeMode.light,
  bool reduceMotion = true,
  bool isDesktop = false,
  double textScale = 1.0,
  AppEnv? env,
  List<Override> extraOverrides = const [],
}) {
  return ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      if (env != null) appEnvProvider.overrideWithValue(env),
      tokenStorageProvider.overrideWithValue(MemoryTokenStorage()),
      ...extraOverrides,
    ],
    child: MotionPreferencesScope(
      preferences: MotionPreferences(reduceMotion: reduceMotion),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(isDesktop: isDesktop),
        darkTheme: AppTheme.dark(isDesktop: isDesktop),
        themeMode: themeMode,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, inner) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
          ),
          child: inner ?? const SizedBox.shrink(),
        ),
        home: Scaffold(body: child),
      ),
    ),
  );
}

class OfflineVenuesFakeApi extends FakeApi {
  @override
  Future<Result<CursorPage<VenueSummaryDto>, AppFailure>> listVenues({
    String? query,
    String? category,
    int? minCapacity,
    DateTime? date,
    bool instantOnly = false,
  }) async {
    return const Result.err(OfflineFailure());
  }

  @override
  Future<Result<VenueDetailDto, AppFailure>> getVenueBySlug(String slug) async {
    return const Result.err(OfflineFailure());
  }
}

class ErrorVenuesFakeApi extends FakeApi {
  @override
  Future<Result<CursorPage<VenueSummaryDto>, AppFailure>> listVenues({
    String? query,
    String? category,
    int? minCapacity,
    DateTime? date,
    bool instantOnly = false,
  }) async {
    return const Result.err(NetworkFailure(message: 'Simulated API error.'));
  }

  @override
  Future<Result<VenueDetailDto, AppFailure>> getVenueBySlug(String slug) async {
    return const Result.err(NetworkFailure(message: 'Simulated detail error.'));
  }
}
