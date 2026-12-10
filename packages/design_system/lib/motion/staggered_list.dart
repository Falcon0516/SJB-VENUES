import 'package:design_system/theme/app_theme.dart';
import 'package:flutter/widgets.dart';

/// Staggers the initial entrance of children (24 px rise + fade, 60 ms step).
class StaggeredList extends StatelessWidget {
  const StaggeredList({
    required this.children,
    this.staggerStep,
    this.riseOffset = 24,
    this.crossAxisAlignment = CrossAxisAlignment.stretch,
    this.spacing = 0,
    super.key,
  });

  final List<Widget> children;
  final Duration? staggerStep;
  final double riseOffset;
  final CrossAxisAlignment crossAxisAlignment;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    final step = staggerStep ?? context.motion.staggerBase;
    return Column(
      crossAxisAlignment: crossAxisAlignment,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          StaggeredItem(
            delay: step * i,
            riseOffset: riseOffset,
            child: children[i],
          ),
          if (spacing > 0 && i < children.length - 1) SizedBox(height: spacing),
        ],
      ],
    );
  }
}

class StaggeredItem extends StatefulWidget {
  const StaggeredItem({
    required this.child,
    this.delay = Duration.zero,
    this.riseOffset = 24,
    super.key,
  });

  final Widget child;
  final Duration delay;
  final double riseOffset;

  @override
  State<StaggeredItem> createState() => _StaggeredItemState();
}

class _StaggeredItemState extends State<StaggeredItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    _scheduleStart();
  }

  Future<void> _scheduleStart() async {
    if (widget.delay > Duration.zero) {
      await Future<void>.delayed(widget.delay);
    }
    if (mounted && !_started) {
      _started = true;
      await _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = context.motionPrefs.reduceMotion;
    if (reduce) {
      return widget.child;
    }

    final curved = CurvedAnimation(
      parent: _controller,
      curve: context.motion.curveDecelerate,
    );

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: curved,
        builder: (context, child) {
          final t = curved.value;
          return Opacity(
            opacity: t,
            child: Transform.translate(
              offset: Offset(0, widget.riseOffset * (1 - t)),
              child: child,
            ),
          );
        },
        child: widget.child,
      ),
    );
  }
}
