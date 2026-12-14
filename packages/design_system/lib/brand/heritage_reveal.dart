import 'package:design_system/theme/app_theme.dart';
import 'package:flutter/widgets.dart';

/// Entrance choreography for the Full Heritage Banner artwork (UIUX §4.8.5):
/// fades 0 -> 1 and rises 12 dp -> 0 without distorting or animating the pixels
/// themselves. Renders final frame immediately when reduce-motion is enabled.
class HeritageFullReveal extends StatefulWidget {
  const HeritageFullReveal({
    required this.child,
    this.progress,
    this.delay = const Duration(milliseconds: 300),
    this.duration = const Duration(milliseconds: 500),
    this.riseOffset = 12,
    this.autoPlay = true,
    super.key,
  });

  final Widget child;
  final Animation<double>? progress;
  final Duration delay;
  final Duration duration;
  final double riseOffset;
  final bool autoPlay;

  @override
  State<HeritageFullReveal> createState() => _HeritageFullRevealState();
}

class _HeritageFullRevealState extends State<HeritageFullReveal>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  bool _scheduled = false;

  @override
  void initState() {
    super.initState();
    if (widget.progress == null) {
      _controller = AnimationController(
        vsync: this,
        duration: widget.duration,
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = context.motionPrefs.reduceMotion;
    final ctrl = _controller;
    if (ctrl == null) return;
    if (reduce) {
      ctrl.value = 1;
      return;
    }
    if (widget.autoPlay && !_scheduled) {
      _scheduled = true;
      if (widget.delay == Duration.zero) {
        ctrl.forward();
      } else {
        Future<void>.delayed(widget.delay, () {
          if (mounted) ctrl.forward();
        });
      }
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (context.motionPrefs.reduceMotion) {
      return widget.child;
    }
    final anim = widget.progress ?? _controller!;
    final curved = CurvedAnimation(
      parent: anim,
      curve: context.motion.curveEmphasizedDecel,
    );

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: curved,
        builder: (context, child) {
          final t = curved.value.clamp(0.0, 1.0);
          return Transform.translate(
            offset: Offset(0, widget.riseOffset * (1 - t)),
            child: child,
          );
        },
        child: FadeTransition(
          opacity: curved,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Staggered interval choreography for coded medallion variants (UIUX §4.4):
/// exposes four [Animation<double>] curves strictly in ① -> ④ order
/// (`0.00..0.35`, `0.12..0.47`, `0.24..0.59`, `0.36..0.71`), plus hairline and
/// text sequence animations.
class HeritageStaggerReveals {
  HeritageStaggerReveals(
    this.controller, {
    bool reduceMotion = false,
  }) : _reduceMotion = reduceMotion;

  final Animation<double> controller;
  final bool _reduceMotion;

  static const List<Interval> slotIntervals = <Interval>[
    Interval(0, 0.35, curve: Cubic(0.2, 0, 0, 1)),
    Interval(0.12, 0.47, curve: Cubic(0.2, 0, 0, 1)),
    Interval(0.24, 0.59, curve: Cubic(0.2, 0, 0, 1)),
    Interval(0.36, 0.71, curve: Cubic(0.2, 0, 0, 1)),
  ];

  List<Animation<double>> get reveals {
    if (_reduceMotion) {
      return List<Animation<double>>.filled(
        4,
        const AlwaysStoppedAnimation<double>(1),
      );
    }
    return slotIntervals
        .map(
          (interval) => CurvedAnimation(parent: controller, curve: interval),
        )
        .toList(growable: false);
  }

  Animation<double> get hairline => _reduceMotion
      ? const AlwaysStoppedAnimation<double>(1)
      : CurvedAnimation(
          parent: controller,
          curve: const Interval(0.45, 0.75, curve: Cubic(0.2, 0, 0, 1)),
        );

  Animation<double> get text => _reduceMotion
      ? const AlwaysStoppedAnimation<double>(1)
      : CurvedAnimation(
          parent: controller,
          curve: const Interval(0.55, 0.90, curve: Cubic(0.2, 0, 0, 1)),
        );
}
