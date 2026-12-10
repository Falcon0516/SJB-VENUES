import 'package:design_system/theme/app_theme.dart';
import 'package:flutter/widgets.dart';

/// Applies up to 8% vertical inner parallax to a child image as it moves across the viewport.
class ParallaxImage extends StatelessWidget {
  const ParallaxImage({
    required this.child,
    this.parallaxFraction = 0.08,
    super.key,
  });

  final Widget child;
  final double parallaxFraction;

  @override
  Widget build(BuildContext context) {
    if (context.motionPrefs.disableParallaxAndTilt) {
      return child;
    }

    final scrollable = Scrollable.maybeOf(context);
    if (scrollable == null) {
      return child;
    }

    return RepaintBoundary(
      child: ClipRect(
        child: Flow(
          delegate: _ParallaxFlowDelegate(
            scrollable: scrollable,
            itemContext: context,
            fraction: parallaxFraction,
          ),
          children: [child],
        ),
      ),
    );
  }
}

class _ParallaxFlowDelegate extends FlowDelegate {
  _ParallaxFlowDelegate({
    required this.scrollable,
    required this.itemContext,
    required this.fraction,
  }) : super(repaint: scrollable.position);

  final ScrollableState scrollable;
  final BuildContext itemContext;
  final double fraction;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) {
    return BoxConstraints.tightFor(
      width: constraints.maxWidth,
      height: constraints.maxHeight * (1 + fraction * 2),
    );
  }

  @override
  void paintChildren(FlowPaintingContext context) {
    final scrollableBox = scrollable.context.findRenderObject() as RenderBox?;
    final itemBox = itemContext.findRenderObject() as RenderBox?;
    if (scrollableBox == null || itemBox == null || !itemBox.hasSize) {
      context.paintChild(0);
      return;
    }

    final itemOffset = itemBox.localToGlobal(
      itemBox.size.centerLeft(Offset.zero),
      ancestor: scrollableBox,
    );
    final viewportHeight = scrollable.position.viewportDimension;
    final scrollFraction =
        (itemOffset.dy / (viewportHeight <= 0 ? 1 : viewportHeight))
            .clamp(0.0, 1.0);
    final alignmentY = scrollFraction * 2 - 1;
    final childSize = context.getChildSize(0) ?? Size.zero;
    final dy = ((context.size.height - childSize.height) * 0.5) +
        (alignmentY * context.size.height * fraction * 0.5);

    context.paintChild(
      0,
      transform: Matrix4.translationValues(0, dy, 0),
    );
  }

  @override
  bool shouldRepaint(_ParallaxFlowDelegate oldDelegate) =>
      scrollable != oldDelegate.scrollable || fraction != oldDelegate.fraction;
}
