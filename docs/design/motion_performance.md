# Motion & Splash Performance Notes (`docs/design/motion_performance.md`)

## 1. Architecture & 60 fps Safeguards
- **Repaint boundaries**: `SplashSequence`, `KenBurns`, `DrawRing`, `AnimatedCheck`, `DrawRule`, `FlipCounter`, `CountUp`, `Sparkline`, `MatchGauge`, `Shimmer`, `TiltCard`, `ParallaxImage`, and `StaggeredItem` isolate their layers with `RepaintBoundary` so animations never trigger parent layout/paint invalidations.
- **Single AnimationController**: `SplashSequence` drives the entire 6.2 s 6-frame sequence (`k1..k6`, dolly, cross-dissolve, light sweep, pan, push-out, wordmark, brass rule draw) from a single `AnimationController` and `Interval` transforms, avoiding multiple competing `Ticker`s.
- **Pre-cached decoding**: `SplashSequence.didChangeDependencies()` runs `precacheImage` on all 6 keyframe plates on mount, and the initial frame (`k1`) renders immediately on the `#0F2238` canvas so there is zero blank frame.
- **Native / Web First-Frame Continuity**: Android (`launch_background.xml`), iOS (`LaunchScreen.storyboard`), and Web (`index.html` `#sjb-preloader`) all paint `#0F2238` with the arch mark and brass progress rule before Flutter renders its first frame.

## 2. Asset Footprint
| Artifact | Resolution / Rate | Size |
|---|---|---|
| `splash_portrait.mp4` | 720×1280 @ 30 fps H.264 | 1.5 MB (≤ 2.5 MB target) |
| `splash_landscape.mp4` | 1280×720 @ 30 fps H.264 | 1.6 MB (≤ 2.5 MB target) |
| `splash_preview.webp` | 300 px wide @ 8 fps animated WebP | 2.4 MB (≤ 3.0 MB target) |
| `Fraunces-Variable.ttf` + 5 static `Inter` TTFs | Bundled offline in `design_system` | 2.4 MB total (0 network font fetches) |

## 3. Reduced Motion & Low-Power Mode
- `MotionPreferencesScope` merges OS `MediaQuery.maybeDisableAnimationsOf(context)` with the in-app `reduceMotion` / `lowPowerMode` toggle.
- Under `reduceMotion`:
  - `SplashSequence` shows the still end plate with a 300 ms fade only.
  - `KenBurns`, `Shimmer`, `TiltCard`, `ParallaxImage`, and `TimelineProgress` pulse loops stop immediately.
  - `SharedAxisRoute` / `ContainerTransformRoute` degrade to simple cross-fades.
