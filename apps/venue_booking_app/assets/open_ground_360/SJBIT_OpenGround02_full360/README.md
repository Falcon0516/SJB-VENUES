# SJBIT — Open Ground (`OpenGround02`) Complete 360° Flutter Viewer

Zero-dependency, 100% offline-ready **full 360°** interactive frame-based viewer built from the authentic high-resolution Turiya Pano2VR cube faces (`node60` / `OpenGround02`, 3000×3000 px per face).

- **Complete 360° continuous orbit**: 350 Full HD (1920×1080) JPG frames spaced at an exact **1.0286°** per frame across the entire 360° circle, with infinite wrap-around drag, scroll, and auto-rotate.
- **Low-end device optimization**: Keyframe-first progressive preloading (Frame 1 renders immediately, 30 keyframes load first for instant 360° scrubbing, remaining frames stream in low-concurrency batches), adaptive DPR capping, and idle-aware canvas redraws.
- **Full controls**: Touch/mouse drag with momentum inertia, mouse-wheel/trackpad scrubbing, two-finger pinch-to-zoom (1.0×–2.4×) with clamped vertical pan, auto-rotate play/pause, dark-glass HUD, and Flutter JS bridge (`window.Viewer360`).

## Folder Structure

```text
assets/
  sjbit_openground02_full360/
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
    - assets/sjbit_openground02_full360/index.html
    - assets/sjbit_openground02_full360/frames/
```

## 2. Complete `webview_flutter` Dart Widget

```dart
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

class SjbitOpenGroundFull360Viewer extends StatefulWidget {
  const SjbitOpenGroundFull360Viewer({super.key});

  @override
  State<SjbitOpenGroundFull360Viewer> createState() =>
      _SjbitOpenGroundFull360ViewerState();
}

class _SjbitOpenGroundFull360ViewerState
    extends State<SjbitOpenGroundFull360Viewer> {
  late final WebViewController _controller;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF0B0E14))
      ..loadFlutterAsset('assets/sjbit_openground02_full360/index.html');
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
