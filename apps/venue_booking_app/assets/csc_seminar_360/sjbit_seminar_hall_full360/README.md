# SJBIT Seminar Hall (CSE/ISE Block) — Complete 360° Flutter Viewer

100% offline, zero-dependency **full 360°** frame-based viewer extracted directly from the Turiya Pano2VR tour (`node369` / `CSEISE_block11`, 1920×1080 Full HD, 120 frames at `3.0°` per frame starting from `pan=97.91°`, `tilt=0°`, `fov=75°` with seamless infinite 360° wraparound).

## Folder Structure

```text
assets/
  sjbit_seminar_hall_full360/
    index.html
    README.md
    frames/
      frame_001.jpg   (0°)
      frame_002.jpg   (3°)
      ...
      frame_120.jpg   (357° -> wraps seamlessly to 0°)
```

## 1. `pubspec.yaml` Asset Declarations

```yaml
dependencies:
  flutter:
    sdk: flutter
  webview_flutter: ^4.10.0

flutter:
  assets:
    - assets/sjbit_seminar_hall_full360/index.html
    - assets/sjbit_seminar_hall_full360/frames/
```

## 2. JavaScript Bridge (`window.Viewer360`)

- `window.Viewer360.setFrame(index)` — Jumps to frame `0..119` (wraps modulo 120 across 360°).
- `window.Viewer360.setAutoRotate(bool)` — Toggles continuous 360° auto-rotation.
- `window.Viewer360.setZoom(level)` — Sets zoom (`1.0`–`2.4`) with clamped vertical pan.
- `window.Viewer360.resetView()` — Resets to `0°`, `1.0×` zoom, and centered vertical pan.
- `window.Viewer360.getTotalFrames()` — Returns `120`.

## 3. Complete `webview_flutter` Dart Widget

```dart
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

class SeminarHallFull360Viewer extends StatefulWidget {
  const SeminarHallFull360Viewer({super.key});

  @override
  State<SeminarHallFull360Viewer> createState() => _SeminarHallFull360ViewerState();
}

class _SeminarHallFull360ViewerState extends State<SeminarHallFull360Viewer> {
  late final WebViewController _controller;
  bool _autoRotate = true;
  double _zoom = 1.0;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF090B10))
      ..loadFlutterAsset('assets/sjbit_seminar_hall_full360/index.html');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF090B10),
      appBar: AppBar(
        title: const Text('SJBIT Seminar Hall — Full 360°'),
        backgroundColor: const Color(0xFF0F131C),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: Icon(_autoRotate ? Icons.pause_circle_outline : Icons.play_circle_outline),
            onPressed: () {
              setState(() => _autoRotate = !_autoRotate);
              _controller.runJavaScript('window.Viewer360?.setAutoRotate($_autoRotate);');
            },
          ),
          IconButton(
            icon: const Icon(Icons.zoom_in),
            onPressed: () {
              setState(() => _zoom = (_zoom + 0.35).clamp(1.0, 2.4));
              _controller.runJavaScript('window.Viewer360?.setZoom(${_zoom.toStringAsFixed(2)});');
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              setState(() { _autoRotate = false; _zoom = 1.0; });
              _controller.runJavaScript('window.Viewer360?.resetView();');
            },
          ),
        ],
      ),
      body: WebViewWidget(controller: _controller),
    );
  }
}
```
