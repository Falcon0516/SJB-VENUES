# SJBIT Seminar Hall (CSE/ISE Block) — Complete 360° Flutter Viewer (360 Full HD Frames)

100% offline, zero-dependency, **complete 360°** frame-based viewer rendered directly from the stitched 2250×2250 Turiya Pano2VR cube faces (`node369` / `CSEISE_block11`) at **1920×1080 Full HD** (`1.00°` per frame, `frame_001.jpg`–`frame_360.jpg`, seamless infinite wrap-around).

## Why This Version Is Smooth on Low-End Devices
- **Bounded Sliding-Window LRU Bitmap Cache:** Never decodes all 360 Full HD frames into RAM at once (which would take ~3 GB and freeze low-end phones). Instead, it pins a lightweight 360° anchor ring + a directional ±12 to ±28 rolling window around the active angle and immediately frees evicted frames.
- **Off-Main-Thread Decoding (`img.decode()`):** Throttled to 3–4 concurrent decodes prioritized in the direction of drag/rotation so frames are ready before the camera reaches them.
- **Dirty-Flag Canvas Rendering + Adaptive DPR:** Redraws only when angle or zoom changes, eliminating idle GPU/CPU drain.

## Folder Structure

```text
assets/
  sjbit_seminar_hall_full360/
    index.html
    README.md
    frames/
      frame_001.jpg   (pan = 97.91°, 0° relative)
      frame_002.jpg   (pan = 96.91°, 1° relative)
      ...
      frame_360.jpg   (pan = -261.09°, 359° relative — wraps seamlessly to frame_001)
```

## 1. `pubspec.yaml`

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

| Method | Description |
| :--- | :--- |
| `window.Viewer360.setFrame(index)` | Jumps to any degree `0`..`359` (wraps seamlessly). |
| `window.Viewer360.setAutoRotate(bool)` | Toggles continuous 360° auto-rotation. |
| `window.Viewer360.setZoom(level)` | Sets zoom (`1.0` to `2.4`) with clamped vertical pan. |
| `window.Viewer360.resetView()` | Resets to `frame_001` (`0°`), `1.0×` zoom, centered pan. |
| `window.Viewer360.getTotalFrames()` | Returns `360`. |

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

  Future<void> _toggleAutoRotate() async {
    setState(() => _autoRotate = !_autoRotate);
    await _controller.runJavaScript('window.Viewer360?.setAutoRotate($_autoRotate);');
  }

  Future<void> _setZoom(double value) async {
    final clamped = value.clamp(1.0, 2.4);
    setState(() => _zoom = clamped);
    await _controller.runJavaScript('window.Viewer360?.setZoom(${clamped.toStringAsFixed(2)});');
  }

  Future<void> _resetView() async {
    setState(() {
      _autoRotate = false;
      _zoom = 1.0;
    });
    await _controller.runJavaScript('window.Viewer360?.resetView();');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF090B10),
      appBar: AppBar(
        title: const Text('SJBIT Seminar Hall — 360°'),
        backgroundColor: const Color(0xFF0F131C),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: Icon(_autoRotate ? Icons.pause_circle_outline : Icons.play_circle_outline),
            onPressed: _toggleAutoRotate,
          ),
          IconButton(
            icon: const Icon(Icons.zoom_in),
            onPressed: () => _setZoom(_zoom + 0.35),
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _resetView,
          ),
        ],
      ),
      body: WebViewWidget(controller: _controller),
    );
  }
}
```
