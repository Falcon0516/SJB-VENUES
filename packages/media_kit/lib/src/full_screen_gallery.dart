import 'package:api_client/api_client.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:media_kit/src/sjb_network_image.dart';

/// Full-screen venue gallery viewer with pinch-zoom, double-tap zoom, `1 / N` pill,
/// and swipe-down-to-dismiss with proportional background fade.
class FullScreenGalleryViewer extends StatefulWidget {
  const FullScreenGalleryViewer({
    required this.items,
    this.initialIndex = 0,
    this.onShare,
    super.key,
  });

  final List<VenueMediaDto> items;
  final int initialIndex;
  final ValueChanged<VenueMediaDto>? onShare;

  static Future<void> open(
    BuildContext context, {
    required List<VenueMediaDto> items,
    int initialIndex = 0,
    ValueChanged<VenueMediaDto>? onShare,
  }) {
    return Navigator.of(context).push(
      ContainerTransformRoute<void>(
        builder: (_) => FullScreenGalleryViewer(
          items: items,
          initialIndex: initialIndex,
          onShare: onShare,
        ),
      ),
    );
  }

  @override
  State<FullScreenGalleryViewer> createState() =>
      _FullScreenGalleryViewerState();
}

class _FullScreenGalleryViewerState extends State<FullScreenGalleryViewer> {
  late final PageController _pageController;
  late int _currentIndex;
  double _dragOffsetY = 0;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(
      0,
      widget.items.isEmpty ? 0 : widget.items.length - 1,
    );
    _pageController = PageController(initialPage: _currentIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final dismissProgress = (_dragOffsetY.abs() / 220.0).clamp(0.0, 1.0);
    final bgOpacity = (1.0 - dismissProgress * 0.7).clamp(0.25, 1.0);

    return Scaffold(
      backgroundColor: c.navy950.withValues(alpha: bgOpacity),
      body: GestureDetector(
        onVerticalDragUpdate: (d) =>
            setState(() => _dragOffsetY += d.delta.dy),
        onVerticalDragEnd: (d) {
          if (_dragOffsetY.abs() > 110 ||
              (d.primaryVelocity?.abs() ?? 0) > 700) {
            Navigator.of(context).pop();
          } else {
            setState(() => _dragOffsetY = 0);
          }
        },
        child: SafeArea(
          child: Stack(
            children: [
              Transform.translate(
                offset: Offset(0, _dragOffsetY),
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: widget.items.length,
                  onPageChanged: (i) => setState(() => _currentIndex = i),
                  itemBuilder: (context, index) {
                    final item = widget.items[index];
                    return Center(
                      child: InteractiveViewer(
                        minScale: 1,
                        maxScale: 4,
                        child: SjbNetworkImage(
                          url: item.fullUrl,
                          blurhash: item.blurhash,
                          fit: BoxFit.contain,
                          semanticLabel: item.caption,
                        ),
                      ),
                    );
                  },
                ),
              ),
              Positioned(
                top: s.md,
                left: s.md,
                right: s.md,
                child: Row(
                  children: [
                    AppIconButton(
                      icon: AppIcons.close,
                      tooltip: 'Close gallery',
                      color: c.onNavy,
                      backgroundColor: c.navy900.withValues(alpha: 0.72),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    const Spacer(),
                    if (widget.items.isNotEmpty)
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: s.sm,
                          vertical: s.xxs,
                        ),
                        decoration: BoxDecoration(
                          color: c.navy900.withValues(alpha: 0.8),
                          borderRadius: context.radii.fullBorder,
                        ),
                        child: Text(
                          '${_currentIndex + 1} / ${widget.items.length}',
                          style: t.caption.tabular.withColor(c.onNavy),
                        ),
                      ),
                    if (widget.onShare != null && widget.items.isNotEmpty) ...[
                      SizedBox(width: s.xs),
                      AppIconButton(
                        icon: AppIcons.share,
                        tooltip: 'Share photo',
                        color: c.onNavy,
                        backgroundColor: c.navy900.withValues(alpha: 0.72),
                        onPressed: () =>
                            widget.onShare!(widget.items[_currentIndex]),
                      ),
                    ],
                  ],
                ),
              ),
              if (widget.items.isNotEmpty &&
                  widget.items[_currentIndex].caption != null)
                Positioned(
                  left: s.lg,
                  right: s.lg,
                  bottom: s.lg,
                  child: Text(
                    widget.items[_currentIndex].caption!,
                    style: t.body.withColor(c.onNavy),
                    textAlign: TextAlign.center,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
