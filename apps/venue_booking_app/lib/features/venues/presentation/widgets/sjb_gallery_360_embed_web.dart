import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

class SjbGallery360Embed extends StatefulWidget {
  const SjbGallery360Embed({super.key});

  @override
  State<SjbGallery360Embed> createState() => _SjbGallery360EmbedState();
}

class _SjbGallery360EmbedState extends State<SjbGallery360Embed> {
  late final String _viewType;

  @override
  void initState() {
    super.initState();
    _viewType = 'sjb-gallery-360-${identityHashCode(this)}';
    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int viewId) {
      final iframe = web.document.createElement('iframe') as web.HTMLIFrameElement
        ..src = 'assets/assets/sjb_gallery_360/index.html'
        ..style.border = 'none'
        ..style.width = '100%'
        ..style.height = '100%';
      return iframe;
    });
  }

  @override
  Widget build(BuildContext context) {
    return HtmlElementView(viewType: _viewType);
  }
}
