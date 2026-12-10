import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';
import 'package:venue_booking_app/features/splash/domain/splash_state.dart';

/// Reads the active [AssetManifest] once so bundled A07 assets are used
/// whenever registered in `pubspec.yaml` while falling back cleanly otherwise.
final bundledAssetManifestProvider = FutureProvider<Set<String>>((ref) async {
  try {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    return manifest.listAssets().toSet();
  } catch (_) {
    return const <String>{};
  }
});

final splashRepositoryProvider = Provider<SplashRepository>((ref) {
  return SplashRepository(
    prefs: ref.watch(sharedPreferencesProvider),
  );
});

class SplashRepository {
  const SplashRepository({required SharedPreferences prefs}) : _prefs = prefs;

  static const String hasLaunchedKey = 'sjb_splash_has_launched';
  static const String hasSeenIntroKey = 'sjb_intro_seen';

  final SharedPreferences _prefs;

  SplashLaunchInfo readLaunchInfo({String? requestedTarget}) {
    final isRepeat = _prefs.getBool(hasLaunchedKey) ?? false;
    final seenIntro = _prefs.getBool(hasSeenIntroKey) ?? false;
    final sanitizedTarget = _sanitizeRelativeRoute(requestedTarget);
    final nextRoute = sanitizedTarget ?? (seenIntro ? '/explore' : '/intro');

    return SplashLaunchInfo(
      isRepeatLaunch: isRepeat,
      hasSeenIntro: seenIntro,
      nextRoute: nextRoute,
    );
  }

  Future<void> markLaunched() async {
    await _prefs.setBool(hasLaunchedKey, true);
  }

  Future<void> warmUp(WidgetRef ref) async {
    final futures = <Future<void>>[
      ref.read(bundledAssetManifestProvider.future).then((_) {}).catchError((_) {}),
      ref.read(publicSettingsProvider.future).then((_) {}).catchError((_) {}),
      ref
          .read(venuesRepositoryProvider)
          .listVenues()
          .then((_) {})
          .catchError((_) {}),
    ];

    final auth = ref.read(authControllerProvider);
    if (auth.status == AuthStatus.unknown) {
      futures.add(
        ref.read(authControllerProvider.notifier).restoreSession().catchError((_) {}),
      );
    }

    await Future.wait(futures).timeout(
      const Duration(seconds: 3),
      onTimeout: () => const <void>[],
    );
  }

  String? _sanitizeRelativeRoute(String? candidate) {
    if (candidate == null || candidate.isEmpty) return null;
    if (!candidate.startsWith('/') || candidate.startsWith('//')) return null;
    if (candidate == '/splash') return null;
    return candidate;
  }
}
