# SJBIT — Indoor Badminton (Full 360°) — Flutter-Ready Full 360° Frame Viewer

Offline-ready, zero-dependency HTML5 Canvas 360° interactive viewer with **350 crisp Full HD (1920×1080) frames** covering a **complete 360° horizontal rotation** (1.03° per frame, seamless infinite wrap) rendered directly from the stitched 3000×3000 Turiya Pano2VR cube faces (`node56` / `IndoorBadminton`).

## Folder Structure

```text
sjbit_indoor_badminton_full360_flutter/
├── index.html
├── README.md
└── frames/
    ├── frame_001.jpg   (0.0° — starting at pan -72.44°)
    ├── frame_002.jpg
    ├── ...
    └── frame_350.jpg   (359.0° — wraps seamlessly into frame_001.jpg)
```

## Key Features & Low-End Device Optimizations
- **Complete 360° infinite rotation**: Drag, scroll, hold pan buttons, or auto-rotate endlessly across the full 360° room with zero hard stops.
- **Keyframe-first startup**: Loads 35 evenly spaced keyframes first so the viewer opens in under a second, then streams remaining frames in the background.
- **Adaptive LRU memory cache**: Automatically caps decoded images in memory on low-RAM mobile devices (`navigator.deviceMemory <= 4`) while keeping keyframes resident so there is never a black flicker or WebView crash.
- **Capped DPR & dirty-flag RAF**: Caps canvas DPR at `2×` and skips redraws when idle.

## 1. Declare Assets in `pubspec.yaml`

Copy `sjbit_indoor_badminton_full360_flutter/` into `assets/viewer360/` in your Flutter project:

```yaml
flutter:
  assets:
    - assets/viewer360/index.html
    - assets/viewer360/frames/
```

## 2. Complete `webview_flutter` Dart Widget

```dart
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

class IndoorBadmintonFull360Viewer extends StatefulWidget {
  const IndoorBadmintonFull360Viewer({super.key});

  @override
  State<IndoorBadmintonFull360Viewer> createState() =>
      _IndoorBadmintonFull360ViewerState();
}

class _IndoorBadmintonFull360ViewerState
    extends State<IndoorBadmintonFull360Viewer> {
  late final WebViewController _controller;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF090B10))
      ..loadFlutterAsset('assets/viewer360/index.html');
  }

  Future<void> jumpToFrame(int index) =>
      _controller.runJavaScript('window.Viewer360.setFrame($index);');

  Future<void> setAutoRotate(bool enabled) =>
      _controller.runJavaScript('window.Viewer360.setAutoRotate($enabled);');

  Future<void> setZoom(double zoom) =>
      _controller.runJavaScript('window.Viewer360.setZoom($zoom);');

  Future<void> resetView() =>
      _controller.runJavaScript('window.Viewer360.resetView();');

  Future<int> getTotalFrames() async {
    final res = await _controller.runJavaScriptReturningResult(
      'window.Viewer360.getTotalFrames();',
    );
    return int.tryParse(res.toString()) ?? 350;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF090B10),
      body: SafeArea(
        child: WebViewWidget(controller: _controller),
      ),
    );
  }
}
```
