import 'package:design_system/theme/app_theme.dart';
import 'package:flutter/widgets.dart';

/// Slow 12-second Ken Burns drift (1.00 to 1.04 scale) for Intro hero and atmospheric plates.
class KenBurns extends StatefulWidget {
  const KenBurns({
    required this.child,
    this.maxScale = 1.04,
    this.duration,
    this.playing = true,
    super.key,
  });

  final Widget child;
  final double maxScale;
  final Duration? duration;
  final bool playing;

  @override
  State<KenBurns> createState() => _KenBurnsState();
}

class _KenBurnsState extends State<KenBurns>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration ?? const Duration(seconds: 12),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncPlayback();
  }

  @override
  void didUpdateWidget(covariant KenBurns oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncPlayback();
  }

  void _syncPlayback() {
    final shouldPlay = widget.playing && !context.motionPrefs.disableLoops;
    if (shouldPlay) {
      if (!_controller.isAnimating) {
        _controller.repeat(reverse: true);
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
    if (context.motionPrefs.disableLoops) {
      return widget.child;
    }

    return RepaintBoundary(
      child: ClipRect(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            final t = Curves.easeInOut.transform(_controller.value);
            final scale = 1.0 + (widget.maxScale - 1.0) * t;
            final dx = (t - 0.5) * 6;
            return Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..translateByDouble(dx, 0, 0, 1)
                ..scaleByDouble(scale, scale, 1, 1),
              child: child,
            );
          },
          child: widget.child,
        ),
      ),
    );
  }
}
