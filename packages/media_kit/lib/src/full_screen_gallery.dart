import 'package:api_client/api_client.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:media_kit/src/sjb_network_image.dart';

/// Full-screen venue gallery viewer with pinch-zoom, double-tap `2.5x` zoom toggle,
/// `1 / N` pill, optional caption badge, top-right `×` close pill button, and
/// swipe-down-to-dismiss with smooth background scrim.
class FullScreenGalleryViewer extends StatefulWidget {
  const FullScreenGalleryViewer({
    required this.items,
    this.initialIndex = 0,
    this.onShare,
    this.captions,
    super.key,
  });

  final List<VenueMediaDto> items;
  final int initialIndex;
  final ValueChanged<VenueMediaDto>? onShare;
  final List<String>? captions;

  static Future<void> open(
    BuildContext context, {
    required List<VenueMediaDto> items,
    int initialIndex = 0,
    ValueChanged<VenueMediaDto>? onShare,
    List<String>? captions,
  }) {
    return Navigator.of(context).push(
      ContainerTransformRoute<void>(
        builder: (_) => FullScreenGalleryViewer(
          items: items,
          initialIndex: initialIndex,
          onShare: onShare,
          captions: captions,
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
  bool _isZoomed = false;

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

  String? _captionForIndex(int index) {
    if (widget.items.isEmpty || index < 0 || index >= widget.items.length) {
      return null;
    }
    final captions = widget.captions;
    if (captions != null && index < captions.length) {
      final overrideCaption = captions[index].trim();
      if (overrideCaption.isNotEmpty) return overrideCaption;
    }
    final dtoCaption = widget.items[index].caption?.trim();
    if (dtoCaption != null && dtoCaption.isNotEmpty) return dtoCaption;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final r = context.radii;
    final dismissProgress = (_dragOffsetY.abs() / 220.0).clamp(0.0, 1.0);
    final bgOpacity = (1.0 - dismissProgress * 0.72).clamp(0.22, 1.0);
    final activeCaption = _captionForIndex(_currentIndex);

    return Scaffold(
      backgroundColor: c.navy950.withValues(alpha: bgOpacity),
      body: GestureDetector(
        onVerticalDragUpdate: _isZoomed
            ? null
            : (d) => setState(() => _dragOffsetY += d.delta.dy),
        onVerticalDragEnd: _isZoomed
            ? null
            : (d) {
                if (_dragOffsetY.abs() > 110 ||
                    (d.primaryVelocity?.abs() ?? 0) > 700) {
                  Navigator.of(context).maybePop();
                } else {
                  setState(() => _dragOffsetY = 0);
                }
              },
        child: SafeArea(
          child: Stack(
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          c.navy950.withValues(alpha: 0.65 * bgOpacity),
                          Colors.transparent,
                          Colors.transparent,
                          c.navy950.withValues(alpha: 0.72 * bgOpacity),
                        ],
                        stops: const [0.0, 0.22, 0.76, 1.0],
                      ),
                    ),
                  ),
                ),
              ),
              Transform.translate(
                offset: Offset(0, _dragOffsetY),
                child: PageView.builder(
                  controller: _pageController,
                  physics: _isZoomed
                      ? const NeverScrollableScrollPhysics()
                      : const PageScrollPhysics(),
                  itemCount: widget.items.length,
                  onPageChanged: (i) => setState(() {
                    _currentIndex = i;
                    _isZoomed = false;
                  }),
                  itemBuilder: (context, index) {
                    final item = widget.items[index];
                    return _ZoomableGalleryPage(
                      item: item,
                      caption: _captionForIndex(index),
                      onZoomChanged: (zoomed) {
                        if (_isZoomed != zoomed) {
                          setState(() => _isZoomed = zoomed);
                        }
                      },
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
                    if (widget.items.isNotEmpty)
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: s.sm,
                          vertical: s.xs,
                        ),
                        decoration: BoxDecoration(
                          color: c.navy900.withValues(alpha: 0.84),
                          borderRadius: r.fullBorder,
                          border: Border.all(color: c.lineOnDark),
                        ),
                        child: Text(
                          '${_currentIndex + 1} / ${widget.items.length}',
                          style: t.caption.semibold.tabular.withColor(c.onNavy),
                        ),
                      ),
                    const Spacer(),
                    if (widget.onShare != null && widget.items.isNotEmpty) ...[
                      AppIconButton(
                        icon: AppIcons.share,
                        tooltip: 'Share photo',
                        color: c.onNavy,
                        backgroundColor: c.navy900.withValues(alpha: 0.84),
                        borderColor: c.lineOnDark,
                        onPressed: () =>
                            widget.onShare!(widget.items[_currentIndex]),
                      ),
                      SizedBox(width: s.xs),
                    ],
                    MergeSemantics(
                      child: Tooltip(
                        message: 'Close gallery',
                        excludeFromSemantics: true,
                        child: Material(
                          color: c.navy900.withValues(alpha: 0.84),
                          borderRadius: r.fullBorder,
                          child: InkWell(
                            onTap: () => Navigator.of(context).maybePop(),
                            borderRadius: r.fullBorder,
                            child: Container(
                              constraints: BoxConstraints(
                                minWidth: s.minTouchTarget,
                                minHeight: s.minTouchTarget,
                              ),
                              padding: EdgeInsets.symmetric(horizontal: s.sm),
                              decoration: BoxDecoration(
                                borderRadius: r.fullBorder,
                                border: Border.all(color: c.lineOnDark),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  AppIcon(
                                    AppIcons.close,
                                    size: 18,
                                    color: c.onNavy,
                                    semanticLabel: 'Close gallery',
                                  ),
                                  SizedBox(width: s.xxs),
                                  ExcludeSemantics(
                                    child: Text(
                                      'Close',
                                      style: t.caption.semibold.withColor(c.onNavy),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (activeCaption != null)
                Positioned(
                  left: s.lg,
                  right: s.lg,
                  bottom: s.lg,
                  child: Center(
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: s.md,
                        vertical: s.xs,
                      ),
                      decoration: BoxDecoration(
                        color: c.navy900.withValues(alpha: 0.86),
                        borderRadius: r.mdBorder,
                        border: Border.all(color: c.lineOnDark),
                      ),
                      child: Text(
                        activeCaption,
                        style: t.body.withColor(c.onNavy),
                        textAlign: TextAlign.center,
                      ),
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

class _ZoomableGalleryPage extends StatefulWidget {
  const _ZoomableGalleryPage({
    required this.item,
    required this.onZoomChanged,
    this.caption,
  });

  final VenueMediaDto item;
  final String? caption;
  final ValueChanged<bool> onZoomChanged;

  @override
  State<_ZoomableGalleryPage> createState() => _ZoomableGalleryPageState();
}

class _ZoomableGalleryPageState extends State<_ZoomableGalleryPage>
    with SingleTickerProviderStateMixin {
  late final TransformationController _transformController;
  late final AnimationController _zoomAnim;
  Animation<Matrix4>? _matrixAnimation;
  TapDownDetails? _doubleTapDetails;

  @override
  void initState() {
    super.initState();
    _transformController = TransformationController()
      ..addListener(_notifyZoom);
    _zoomAnim = AnimationController(vsync: this)
      ..addListener(() {
        if (_matrixAnimation != null) {
          _transformController.value = _matrixAnimation!.value;
        }
      });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _zoomAnim.duration = context.motion.base;
  }

  void _notifyZoom() {
    final scale = _transformController.value.getMaxScaleOnAxis();
    widget.onZoomChanged(scale > 1.05);
  }

  void _handleDoubleTap() {
    final currentScale = _transformController.value.getMaxScaleOnAxis();
    final Matrix4 target;
    if (currentScale > 1.05) {
      target = Matrix4.identity();
    } else {
      final pos = _doubleTapDetails?.localPosition ?? Offset.zero;
      const scale = 2.5;
      target = Matrix4.identity()
        ..setEntry(0, 0, scale)
        ..setEntry(1, 1, scale)
        ..setEntry(0, 3, -pos.dx * (scale - 1))
        ..setEntry(1, 3, -pos.dy * (scale - 1));
    }

    if (context.motionPrefs.reduceMotion) {
      _transformController.value = target;
      return;
    }

    _matrixAnimation = Matrix4Tween(
      begin: _transformController.value,
      end: target,
    ).animate(
      CurvedAnimation(
        parent: _zoomAnim,
        curve: context.motion.curveStandard,
      ),
    );
    _zoomAnim.forward(from: 0);
  }

  @override
  void dispose() {
    _zoomAnim.dispose();
    _transformController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return InteractiveViewer(
      transformationController: _transformController,
      minScale: 1,
      maxScale: 4,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onDoubleTapDown: (d) => _doubleTapDetails = d,
        onDoubleTap: _handleDoubleTap,
        child: SizedBox.expand(
          child: Center(
            child: SjbNetworkImage(
              url: widget.item.fullUrl,
              blurhash: widget.item.blurhash,
              fit: BoxFit.contain,
              semanticLabel: widget.caption ?? widget.item.caption,
            ),
          ),
        ),
      ),
    );
  }
}
