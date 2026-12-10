import 'package:design_system/design_system.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';
import 'package:venue_booking_app/features/intro/domain/intro_step.dart';
import 'package:venue_booking_app/features/splash/data/splash_repository.dart';

final introRepositoryProvider = Provider<IntroRepository>((ref) {
  return IntroRepository(prefs: ref.watch(sharedPreferencesProvider));
});

class IntroRepository {
  const IntroRepository({required SharedPreferences prefs}) : _prefs = prefs;

  final SharedPreferences _prefs;

  bool hasSeenIntro() => _prefs.getBool(SplashRepository.hasSeenIntroKey) ?? false;

  Future<void> markIntroSeen() async {
    await _prefs.setBool(SplashRepository.hasSeenIntroKey, true);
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
