import 'package:design_system/tokens/colors.dart';
import 'package:flutter/widgets.dart';

/// 2 px `gradKesari` scroll-depth indicator mounted below top chrome on long
/// pages (M14). Functional feedback — remains active under Reduce Motion (§5.4).
class ScrollProgressBar extends StatelessWidget {
  const ScrollProgressBar({
    this.controller,
    this.height = 2.0,
    super.key,
  });

  final ScrollController? controller;
  final double height;

  @override
  Widget build(BuildContext context) {
    final Listenable? listenable =
        controller ?? Scrollable.maybeOf(context)?.position;

    if (listenable == null) {
      return SizedBox(height: height);
    }

    return RepaintBoundary(
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: ListenableBuilder(
          listenable: listenable,
          builder: (context, _) {
            final progress = _resolveProgress(listenable);
            return FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: progress,
              child: const DecoratedBox(
                decoration: BoxDecoration(gradient: AppColors.gradKesari),
              ),
            );
          },
        ),
      ),
    );
  }

  double _resolveProgress(Listenable listenable) {
    if (listenable is ScrollController) {
      if (!listenable.hasClients || listenable.positions.length != 1) return 0;
      final pos = listenable.position;
      if (!pos.hasPixels || !pos.hasContentDimensions) return 0;
      final max = pos.maxScrollExtent;
      if (max <= 0) return 0;
      return (pos.pixels / max).clamp(0.0, 1.0);
    }
    if (listenable is ScrollPosition) {
      if (!listenable.hasPixels || !listenable.hasContentDimensions) return 0;
      final max = listenable.maxScrollExtent;
      if (max <= 0) return 0;
      return (listenable.pixels / max).clamp(0.0, 1.0);
    }
    return 0;
  }
}
