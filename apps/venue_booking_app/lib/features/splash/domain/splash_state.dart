import 'package:flutter/foundation.dart';

@immutable
class SplashLaunchInfo {
  const SplashLaunchInfo({
    required this.isRepeatLaunch,
    required this.hasSeenIntro,
    required this.nextRoute,
  });

  final bool isRepeatLaunch;
  final bool hasSeenIntro;
  final String nextRoute;
}
