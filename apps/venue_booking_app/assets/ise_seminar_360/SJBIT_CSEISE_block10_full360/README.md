# SJBIT — CSE/ISE Block Classroom (`CSEISE_block10`) Complete 360° Flutter Viewer

Zero-dependency, 100% offline-ready **complete 360°** interactive frame-based viewer built from the authentic highest-resolution Turiya Pano2VR cube faces (`node330` / `CSEISE_block10`, 2250×2250 px per face).

- **One complete 360° view (no reversing, no crossdissolve)**: Strictly **350** Full HD (1920×1080) JPG frames spaced uniformly every **1.0286°** across the full 360° classroom.
- **Smooth on low-end devices**: Keyframe-first progressive preloading, adaptive DPR capping, and idle-aware canvas rendering.
- **Full gesture & Flutter bridge support**: Touch/mouse drag inertia, wheel scrub, pinch-to-zoom (1.0×–2.4×) with clamped vertical pan, auto-rotate play/pause, dark-glass HUD, and `window.Viewer360` JS bridge.

## Folder Structure

```text
assets/
  sjbit_cseise_block10_full360/
    index.html
    README.md
    frames/
      frame_001.jpg
      frame_002.jpg
      ...
      frame_350.jpg
```

## 1. `pubspec.yaml` Asset Declarations

```yaml
dependencies:
  flutter:
    sdk: flutter
  webview_flutter: ^4.10.0

flutter:
  assets:
    - assets/sjbit_cseise_block10_full360/index.html
    - assets/sjbit_cseise_block10_full360/frames/
```

## 2. Complete `webview_flutter` Dart Widget

```dart
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

class SjbitCseIseClassroom360Viewer extends StatefulWidget {
  const SjbitCseIseClassroom360Viewer({super.key});

  @override
  State<SjbitCseIseClassroom360Viewer> createState() =>
      _SjbitCseIseClassroom360ViewerState();
}

class _SjbitCseIseClassroom360ViewerState
    extends State<SjbitCseIseClassroom360Viewer> {
  late final WebViewController _controller;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF0B0E14))
      ..loadFlutterAsset('assets/sjbit_cseise_block10_full360/index.html');
  }

  Future<void> setFrame(int index) =>
      _controller.runJavaScript('window.Viewer360.setFrame($index);');

  Future<void> setAutoRotate(bool enabled) =>
      _controller.runJavaScript('window.Viewer360.setAutoRotate($enabled);');

  Future<void> setZoom(double level) =>
      _controller.runJavaScript('window.Viewer360.setZoom($level);');

  Future<void> resetView() =>
      _controller.runJavaScript('window.Viewer360.resetView();');

  Future<int> getTotalFrames() async {
    final res = await _controller
        .runJavaScriptReturningResult('window.Viewer360.getTotalFrames();');
    return int.tryParse(res.toString()) ?? 350;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B0E14),
      body: SafeArea(
        child: WebViewWidget(controller: _controller),
      ),
    );
  }
}
```
