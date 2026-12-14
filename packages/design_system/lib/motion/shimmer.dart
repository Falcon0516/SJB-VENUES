import 'package:design_system/theme/app_theme.dart';
import 'package:flutter/widgets.dart';

/// Subtle 1.4 s warm dawn shimmer placeholder synced to Saffron Atrium tokens (M16).
class Shimmer extends StatefulWidget {
  const Shimmer({
    required this.child,
    this.enabled = true,
    super.key,
  });

  final Widget child;
  final bool enabled;

  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncShimmer();
  }

  @override
  void didUpdateWidget(covariant Shimmer oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncShimmer();
  }

  void _syncShimmer() {
    final shouldRun = widget.enabled && !context.motionPrefs.disableLoops;
    if (shouldRun) {
      if (!_controller.isAnimating) {
        _controller.repeat();
      }
    } else if (_controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final disableLoops = context.motionPrefs.disableLoops;
    if (!widget.enabled || disableLoops) {
      return widget.child;
    }

    final c = context.colors;
    final baseColor = c.canvasRecessed;
    final highlightColor = c.isDark ? c.surfaceRaised : const Color(0xFFFFE2BF);

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final slide = (_controller.value * 2) - 0.5;
          return ShaderMask(
            blendMode: BlendMode.srcATop,
            shaderCallback: (bounds) {
              return LinearGradient(
                begin: Alignment(slide - 0.6, 0),
                end: Alignment(slide + 0.6, 0),
                colors: [
                  baseColor,
                  highlightColor,
                  baseColor,
                ],
                stops: const [0.0, 0.5, 1.0],
              ).createShader(bounds);
            },
            child: child,
          );
        },
        child: widget.child,
      ),
    );
  }
}
