import 'package:flutter/material.dart';

/// Interactive 360° frame scrubber for mobile when HTML iframe is not available.
class SjbGallery360Embed extends StatefulWidget {
  const SjbGallery360Embed({super.key});

  @override
  State<SjbGallery360Embed> createState() => _SjbGallery360EmbedState();
}

class _SjbGallery360EmbedState extends State<SjbGallery360Embed> {
  int _frame = 1;

  @override
  Widget build(BuildContext context) {
    final padded = _frame.toString().padLeft(3, '0');
    return GestureDetector(
      onHorizontalDragUpdate: (details) {
        setState(() {
          final delta = (details.delta.dx * 0.6).round();
          _frame = ((_frame - 1 + delta) % 360 + 360) % 360 + 1;
        });
      },
      child: Image.asset(
        'assets/sjb_gallery_360/sjb_gallery_360_hq/frames/frame_$padded.webp',
        fit: BoxFit.cover,
        gaplessPlayback: true,
      ),
    );
  }
}
