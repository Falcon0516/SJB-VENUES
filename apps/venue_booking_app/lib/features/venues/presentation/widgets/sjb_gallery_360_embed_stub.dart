import 'package:flutter/widgets.dart';
import 'package:venue_booking_app/features/venues/presentation/widgets/venue_360_viewer.dart';

/// Backward-compatible wrapper delegating SJB Gallery's 360° showcase to the
/// shared zero-lag [Venue360Viewer].
class SjbGallery360Embed extends StatelessWidget {
  const SjbGallery360Embed({super.key});

  static const Venue360Spec gallerySpec = Venue360Spec(
    id: 'sjb-gallery-360',
    title: 'SJB Gallery — 360° View',
    framePathPrefix: 'assets/sjb_gallery_360/sjb_gallery_360_hq/frames/frame_',
  );

  @override
  Widget build(BuildContext context) {
    return Venue360Viewer(
      spec: gallerySpec,
      onOpenFullscreen: () => Venue360Viewer.openFullscreen(
        context,
        spec: gallerySpec,
      ),
    );
  }
}
