# SJBIT — Indoor Badminton (Complete 360°) — Flutter-Ready Complete 360° Viewer

Zero-dependency, 100% offline-ready HTML5 Canvas 360° viewer with **350 crisp HD (1280×720) frames** covering a **complete 0°–360° horizontal rotation** (`1.03°` per frame, infinite circular wrap), engineered to run smoothly at 60 fps even on low-end mobile devices.

## Folder Structure

```text
sjbit_indoor_badminton_complete_360_flutter/
├── index.html
├── README.md
└── frames/
    ├── frame_001.jpg   (0.0°)
    ├── frame_002.jpg   (1.0°)
    ├── ...
    └── frame_350.jpg   (359.0° — wraps seamlessly into frame_001.jpg)
```

## Flutter Setup (`pubspec.yaml`)

Copy `sjbit_indoor_badminton_complete_360_flutter/` to `assets/viewer360/` in your Flutter project:

```yaml
flutter:
  assets:
    - assets/viewer360/index.html
    - assets/viewer360/frames/
```

## Flutter `webview_flutter` Widget

```dart
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

class IndoorBadminton360Viewer extends StatefulWidget {
  const IndoorBadminton360Viewer({super.key});

  @override
  State<IndoorBadminton360Viewer> createState() => _IndoorBadminton360ViewerState();
}

class _IndoorBadminton360ViewerState extends State<IndoorBadminton360Viewer> {
  late final WebViewController _controller;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF090B10))
      ..loadFlutterAsset('assets/viewer360/index.html');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF090B10),
      body: SafeArea(child: WebViewWidget(controller: _controller)),
    );
  }
}
```
