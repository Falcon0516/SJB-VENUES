import 'dart:async';
import 'dart:math' as math;

import 'package:design_system/theme/app_theme.dart';
import 'package:flutter/widgets.dart';

/// Reveals [child] once with a calm fade + 24 px vertical rise (`520 ms`,
/// `curveEmphasizedDecel`) when entering the viewport (M5).
///
/// Uses [FadeTransition] + [RepaintBoundary] (never `Opacity` on subtrees) and
/// renders immediately when `context.motionPrefs.reduceMotion` is enabled.
class ScrollReveal extends StatefulWidget {
  const ScrollReveal({
    required this.child,
    this.delay = Duration.zero,
    this.offset = 24,
    this.duration = const Duration(milliseconds: 520),
    super.key,
  });

  final Widget child;
  final Duration delay;
  final double offset;
  final Duration duration;

  @override
  State<ScrollReveal> createState() => _ScrollRevealState();
}

class _ScrollRevealState extends State<ScrollReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  late final CurvedAnimation _curved = CurvedAnimation(
    parent: _controller,
    curve: const Cubic(0.05, 0.70, 0.10, 1),
  );
  ScrollPosition? _pos;
  Timer? _delayTimer;
  bool _done = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.motionPrefs.reduceMotion) {
      _controller.value = 1;
      _done = true;
      return;
    }
    _pos?.removeListener(_check);
    _pos = Scrollable.maybeOf(context)?.position;
    _pos?.addListener(_check);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  void _check() {
    if (_done || !mounted) return;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final viewportHeight = MediaQuery.sizeOf(context).height;
    if (box.localToGlobal(Offset.zero).dy < viewportHeight * 0.92) {
      _done = true;
      _pos?.removeListener(_check);
      if (widget.delay == Duration.zero) {
        _controller.forward();
      } else {
        _delayTimer?.cancel();
        _delayTimer = Timer(widget.delay, () {
          if (mounted) _controller.forward();
        });
      }
    }
  }

  @override
  void dispose() {
    _delayTimer?.cancel();
    _pos?.removeListener(_check);
    _curved.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (context.motionPrefs.reduceMotion) {
      return widget.child;
    }

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _curved,
        builder: (context, child) {
          final dy = (1 - _curved.value.clamp(0.0, 1.0)) * widget.offset;
          return Transform.translate(
            offset: Offset(0, dy),
            child: child,
          );
        },
        child: FadeTransition(
          opacity: _curved,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Staggers grid or list children with `60 ms` steps capped at 8 items (M5).
class StaggerGrid extends StatelessWidget {
  const StaggerGrid({
    required this.children,
    this.crossAxisCount,
    this.spacing = 16,
    this.runSpacing = 16,
    this.delayStep = const Duration(milliseconds: 60),
    this.cap = 8,
    this.offset = 24,
    super.key,
  });

  final List<Widget> children;
  final int? crossAxisCount;
  final double spacing;
  final double runSpacing;
  final Duration delayStep;
  final int cap;
  final double offset;

  /// Canonical stagger delay (`60 ms * min(index, 8)`).
  static Duration delayFor(
    int index, {
    Duration step = const Duration(milliseconds: 60),
    int cap = 8,
  }) {
    return step * math.min(index, cap);
  }

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();

    final revealed = <Widget>[
      for (var i = 0; i < children.length; i++)
        ScrollReveal(
          delay: delayFor(i, step: delayStep, cap: cap),
          offset: offset,
          child: children[i],
        ),
    ];

    final cols = crossAxisCount;
    if (cols == null || cols <= 1) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < revealed.length; i++) ...[
            revealed[i],
            if (runSpacing > 0 && i < revealed.length - 1)
              SizedBox(height: runSpacing),
          ],
        ],
      );
    }

    final rows = <Widget>[];
    for (var start = 0; start < revealed.length; start += cols) {
      final end = math.min(start + cols, revealed.length);
      rows.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var j = 0; j < cols; j++) ...[
              if (j > 0) SizedBox(width: spacing),
              Expanded(
                child: start + j < end
                    ? revealed[start + j]
                    : const SizedBox.shrink(),
              ),
            ],
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          rows[i],
          if (runSpacing > 0 && i < rows.length - 1)
            SizedBox(height: runSpacing),
        ],
      ],
    );
  }
}
