import 'package:api_client/api_client.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';
import 'package:venue_booking_app/core/cms_text_utils.dart';
import 'package:venue_booking_app/features/intro/domain/intro_step.dart';
import 'package:venue_booking_app/features/splash/data/splash_repository.dart';

final introRepositoryProvider = Provider<IntroRepository>((ref) {
  return IntroRepository(
    prefs: ref.watch(sharedPreferencesProvider),
    ref: ref,
  );
});

final introStepsProvider = FutureProvider<List<IntroStep>>((ref) {
  return ref.watch(introRepositoryProvider).fetchLiveSteps();
});

class IntroRepository {
  const IntroRepository({
    required SharedPreferences prefs,
    Ref? ref,
  })  : _prefs = prefs,
        _ref = ref;

  final SharedPreferences _prefs;
  final Ref? _ref;

  bool hasSeenIntro() => _prefs.getBool(SplashRepository.hasSeenIntroKey) ?? false;

  Future<void> markIntroSeen() async {
    await _prefs.setBool(SplashRepository.hasSeenIntroKey, true);
  }

  Future<List<IntroStep>> fetchLiveSteps() async {
    final defaults = getSteps();
    final ref = _ref;
    if (ref == null) return defaults;
    final env = ref.read(appEnvProvider);
    if (env.useFakeApi) return defaults;

    try {
      final dio = ref.read(dioProvider);
      final res = await dio.get<Map<String, dynamic>>(
        resolveV1Path(dio.options.baseUrl, '/content/onboarding'),
      );
      final content = res.data?['content'];
      final rawSteps = content is Map ? content['steps'] : null;
      if (rawSteps is! List || rawSteps.isEmpty) return defaults;

      final liveMaps = rawSteps.whereType<Map<dynamic, dynamic>>().toList();
      if (liveMaps.isEmpty) return defaults;

      final merged = <IntroStep>[];
      for (var i = 0; i < defaults.length; i++) {
        final base = defaults[i];
        Map<dynamic, dynamic>? match;
        for (final m in liveMaps) {
          if (m['numeral']?.toString().trim() == base.numeral) {
            match = m;
            break;
          }
        }
        match ??= i < liveMaps.length ? liveMaps[i] : null;
        if (match == null) {
          merged.add(base);
          continue;
        }
        final title = (match['title'] ?? '').toString().trim();
        final desc = (match['line'] ??
                match['description'] ??
                match['subtitle'] ??
                '')
            .toString()
            .trim();
        merged.add(
          IntroStep(
            numeral: base.numeral,
            title: title.isNotEmpty ? title : base.title,
            description: desc.isNotEmpty ? desc : base.description,
            assetPath: base.assetPath,
            fallbackAsset: base.fallbackAsset,
            icon: base.icon,
          ),
        );
      }
      return merged;
    } catch (_) {
      return defaults;
    }
  }

  List<IntroStep> getSteps() {
    return const [
      IntroStep(
        numeral: '01',
        title: 'Explore',
        description:
            'Browse auditoriums, seminar halls, galleries, and campus courts.',
        assetPath: 'assets/decor/onboarding/step_explore@card.webp',
        fallbackAsset: AppDecorAssets.archReliefIvory,
        icon: AppIcons.explore,
      ),
      IntroStep(
        numeral: '02',
        title: 'Customise',
        description:
            'Describe your gathering or pick options to see tailored venue matches.',
        assetPath: 'assets/decor/onboarding/step_customise@card.webp',
        fallbackAsset: AppDecorAssets.hairlineGridIvory,
        icon: AppIcons.customise,
      ),
      IntroStep(
        numeral: '03',
        title: 'Book',
        description:
            'Choose a 30-minute window, add equipment, and confirm online.',
        assetPath: 'assets/decor/onboarding/step_book@card.webp',
        fallbackAsset: AppDecorAssets.travertinePale,
        icon: AppIcons.calendarCheck,
      ),
    ];
  }
}
