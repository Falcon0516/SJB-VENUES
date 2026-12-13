# SJB Gallery — 1080p High-Resolution 360° Frame Viewer (Flutter Ready)

## Folder Structure
```text
sjb_gallery_360_hq/
├── index.html          # Zero-dependency 1080p interactive viewer (progressive 36-anchor + LRU loader)
├── frames/
│   ├── frame_001.webp  # 360 extracted Full HD (1920×1080) high-clarity WebP frames
│   ├── frame_002.webp
│   └── ...
│   └── frame_360.webp
└── README.md
```

## Highlights
- **360 Full HD (1920×1080) frames** (3× denser than 120 frames, ~0.40° per frame) for ultra-smooth, razor-sharp scrolling with zero blur.
- **Progressive anchor loading + LRU cache** unlocks the viewer in under a second while streaming all 360 Full HD frames smoothly in the background.
- **Retina-sharp rendering** (`devicePixelRatio` up to 3× + `imageSmoothingQuality = 'high'`) with drag, inertia, mouse wheel, pinch-zoom (up to 2.5×), scrubber, and auto-rotate.

## Embed in Flutter (`webview_flutter`)
1. Copy `sjb_gallery_360_hq/` into `assets/sjb_gallery_360_hq/`.
2. Add to `pubspec.yaml`:
```yaml
flutter:
  assets:
    - assets/sjb_gallery_360_hq/index.html
    - assets/sjb_gallery_360_hq/frames/
```
3. Load in your widget:
```dart
_controller = WebViewController()
  ..setJavaScriptMode(JavaScriptMode.unrestricted)
  ..setBackgroundColor(const Color(0xFF0B0F17))
  ..loadFlutterAsset('assets/sjb_gallery_360_hq/index.html');
```
