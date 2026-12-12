import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:venue_booking_app/features/splash/presentation/widgets/app_bundled_image.dart';
import 'package:video_player/video_player.dart';

/// Muted, looping architectural atrium video layer with zero-flash poster fallback.
///
/// Respects [MotionPreferences.reduceMotion] and [MotionPreferences.lowPowerMode],
/// and skips platform video codec initialization inside Flutter headless widget tests.
class AtriumAssetVideoPlayer extends StatefulWidget {
  const AtriumAssetVideoPlayer({
    required this.poster,
    this.assetPath,
    this.networkUrl,
    this.fit = BoxFit.cover,
    this.loop = true,
    this.muted = true,
    this.allowPlatformVideo,
    super.key,
  });

  final Widget poster;
  final String? assetPath;
  final String? networkUrl;
  final BoxFit fit;
  final bool loop;
  final bool muted;
  final bool? allowPlatformVideo;

  @override
  State<AtriumAssetVideoPlayer> createState() => _AtriumAssetVideoPlayerState();
}

class _AtriumAssetVideoPlayerState extends State<AtriumAssetVideoPlayer> {
  VideoPlayerController? _controller;
  bool _ready = false;

  bool get _isWidgetTestBinding {
    final name = WidgetsBinding.instance.runtimeType.toString();
    return name.contains('Test');
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncController();
  }

  @override
  void didUpdateWidget(covariant AtriumAssetVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.assetPath != widget.assetPath ||
        oldWidget.networkUrl != widget.networkUrl ||
        oldWidget.loop != widget.loop ||
        oldWidget.muted != widget.muted) {
      unawaited(_disposeController());
      _syncController();
    }
  }

  void _syncController() {
    final prefs = context.motionPrefs;
    final allowed = widget.allowPlatformVideo ?? !_isWidgetTestBinding;
    if (!allowed || prefs.reduceMotion || prefs.lowPowerMode) {
      if (_controller != null) {
        unawaited(_disposeController());
      }
      return;
    }

    if (_controller != null) return;

    final asset = widget.assetPath?.trim();
    final remote = widget.networkUrl?.trim();
    final VideoPlayerController? created;
    if (asset != null && asset.isNotEmpty) {
      created = VideoPlayerController.asset(asset);
    } else if (remote != null &&
        remote.isNotEmpty &&
        (remote.startsWith('http://') || remote.startsWith('https://'))) {
      final uri = Uri.tryParse(remote);
      created = uri != null ? VideoPlayerController.networkUrl(uri) : null;
    } else {
      created = null;
    }

    if (created == null) return;
    _controller = created;
    unawaited(_initController(created));
  }

  Future<void> _initController(VideoPlayerController controller) async {
    try {
      await controller.initialize();
      await controller.setLooping(widget.loop);
      await controller.setVolume(widget.muted ? 0 : 1);
      await controller.play();
      if (!mounted || _controller != controller) return;
      setState(() => _ready = true);
    } catch (_) {
      // Keep calm architectural poster fallback active if codec init fails.
      if (mounted && _controller == controller) {
        setState(() => _ready = false);
      }
    }
  }

  Future<void> _disposeController() async {
    final existing = _controller;
    _controller = null;
    if (mounted) {
      setState(() => _ready = false);
    } else {
      _ready = false;
    }
    if (existing != null) {
      try {
        await existing.dispose();
      } catch (_) {
        // Ignore disposal errors during shutdown.
      }
    }
  }

  @override
  void dispose() {
    final existing = _controller;
    _controller = null;
    if (existing != null) {
      unawaited(existing.dispose());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final size = controller?.value.size;
    final showVideo = _ready &&
        controller != null &&
        controller.value.isInitialized &&
        size != null &&
        size.width > 0 &&
        size.height > 0;

    return Stack(
      fit: StackFit.expand,
      children: [
        widget.poster,
        AnimatedOpacity(
          opacity: showVideo ? 1 : 0,
          duration: context.motion.slow,
          curve: context.motion.curveStandard,
          child: showVideo
              ? FittedBox(
                  fit: widget.fit,
                  clipBehavior: Clip.hardEdge,
                  child: SizedBox(
                    width: size.width,
                    height: size.height,
                    child: VideoPlayer(controller),
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }
}

/// Framed architectural calm empty-state illustration backed by
/// `assets/videos/empty_atrium_calm_loop.mp4` and transparent brass still-life plates.
class AtriumEmptyIllustration extends StatelessWidget {
  const AtriumEmptyIllustration({
    this.objectAssetPath = 'assets/decor/objects/blank_card_on_tray@card.webp',
    this.fallbackDecor = AppDecorAssets.archLightOnWall,
    this.height = 128,
    super.key,
  });

  final String objectAssetPath;
  final AppDecorAsset fallbackDecor;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Center(
      child: Container(
        width: 176,
        height: height,
        decoration: BoxDecoration(
          color: c.navy900,
          borderRadius: context.radii.lgBorder,
          border: Border.all(color: c.brass500.withValues(alpha: 0.4)),
        ),
        clipBehavior: Clip.antiAlias,
        child: ArchFrame(
          showBrassBorder: true,
          child: Stack(
            fit: StackFit.expand,
            children: [
              AtriumAssetVideoPlayer(
                assetPath: 'assets/videos/empty_atrium_calm_loop.mp4',
                poster: Image(
                  image: fallbackDecor.cardImage(),
                  fit: BoxFit.cover,
                ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      c.navy950.withValues(alpha: 0.2),
                      c.navy950.withValues(alpha: 0.65),
                    ],
                  ),
                ),
              ),
              Center(
                child: Padding(
                  padding: EdgeInsets.all(context.space.md),
                  child: AppBundledImage(
                    assetPath: objectAssetPath,
                    fallbackAsset: AppDecorAssets.brassRuleDetail,
                    useCardFallback: true,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
