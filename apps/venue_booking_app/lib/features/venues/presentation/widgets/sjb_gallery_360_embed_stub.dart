import 'package:flutter/widgets.dart';
import 'package:venue_booking_app/features/venues/presentation/widgets/venue_360_viewer.dart';

/// Backward-compatible wrapper delegating 360° venue showcases to the shared
/// zero-lag [Venue360Viewer].
class SjbGallery360Embed extends StatelessWidget {
  const SjbGallery360Embed({
    this.framePrefix = 'assets/sjb_gallery_360/frames/frame_',
    this.frameExtension = '.jpg',
    this.totalFrames = 360,
    this.title = 'SJB Gallery — 360° View',
    super.key,
  });

  final String framePrefix;
  final String frameExtension;
  final int totalFrames;
  final String title;

  static const Venue360Spec gallerySpec = Venue360Spec(
    id: 'sjb-gallery-360',
    title: 'SJB Gallery — 360° View',
    framePathPrefix: 'assets/sjb_gallery_360/frames/frame_',
    frameExtension: '.jpg',
  );

  @override
  Widget build(BuildContext context) {
    final spec = Venue360Spec(
      id: 'embed-${framePrefix.hashCode}',
      title: title,
      framePathPrefix: framePrefix,
      frameExtension: frameExtension,
      totalFrames: totalFrames,
    );
    return Venue360Viewer(
      spec: spec,
      onOpenFullscreen: () => Venue360Viewer.openFullscreen(
        context,
        spec: spec,
      ),
    );
  }
}
