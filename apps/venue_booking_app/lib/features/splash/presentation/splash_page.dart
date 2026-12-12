import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:media_kit/media_kit.dart';
import 'package:venue_booking_app/features/splash/data/splash_repository.dart';
import 'package:venue_booking_app/features/splash/domain/splash_state.dart';
import 'package:venue_booking_app/l10n/app_localizations.dart';

class SplashPage extends ConsumerStatefulWidget {
  const SplashPage({this.fromLocation, super.key});

  final String? fromLocation;

  @override
  ConsumerState<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends ConsumerState<SplashPage> {
  late final SplashLaunchInfo _launchInfo;
  late final SplashController _controller;
  bool _sequenceFinished = false;
  bool _warmupFinished = false;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    final repo = ref.read(splashRepositoryProvider);
    _launchInfo = repo.readLaunchInfo(requestedTarget: widget.fromLocation);
    _controller = SplashController(
      isRepeatLaunch: _launchInfo.isRepeatLaunch,
    );
    unawaited(_runWarmup(repo));
  }

  Future<void> _runWarmup(SplashRepository repo) async {
    await repo.warmUp(ref);
    _warmupFinished = true;
    await _maybeProceed();
  }

  Future<void> _onSequenceComplete() async {
    _sequenceFinished = true;
    await _maybeProceed();
  }

  Future<void> _maybeProceed() async {
    if (_navigated || !mounted) return;
    final canSkipImmediately = _controller.skipped;
    if ((!_sequenceFinished || !_warmupFinished) && !canSkipImmediately) {
      return;
    }
    _navigated = true;
    await ref.read(splashRepositoryProvider).markLaunched();
    if (!mounted) return;
    context.go(_launchInfo.nextRoute);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final c = context.colors;
    final size = MediaQuery.sizeOf(context);
    final isLandscape = size.width > size.height;
    final framePaths = AppDecorAssets.splashFramePaths(
      isLandscape: isLandscape,
      packagePrefixed: false,
    );

    return Scaffold(
      backgroundColor: c.navy900,
      body: SplashSequence(
        controller: _controller,
        framePaths: framePaths,
        framePackage: AppDecorAsset.package,
        backdropMotionBuilder: (ctx, progress) => FrameSequencePlayer(
          framePaths: framePaths,
          package: AppDecorAsset.package,
          progress: progress,
          lowPowerMode: ctx.motionPrefs.lowPowerMode,
          fallback: Image(
            image: AppDecorAssets.archLightOnWall.cardImage(),
            fit: BoxFit.cover,
          ),
        ),
        tagline: l10n.brandTagline,
        skipLabel: l10n.skipLabel,
        onComplete: _onSequenceComplete,
      ),
    );
  }
}
