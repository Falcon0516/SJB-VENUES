# Heritage assets (v3)

## 1. Banner artwork — FINAL, owner-supplied (Full variant)
`banner/` holds the four approved banners. PNG = lossless master, WebP (lossless) = runtime file.

| Breakpoint | Light | Dark | Size | Ratio |
|---|---|---|---|---|
| Desktop / tablet (container >= 720 dp) | heritage_laptop_light | heritage_laptop_dark | 2880 x 560 | 5.14 : 1 |
| Mobile (container < 720 dp) | heritage_mobile_light | heritage_mobile_dark | 1170 x 450 | 2.60 : 1 |

* Reading order is the fixed order: 1 (left, top) -> 2 (left, bottom) -> 3 (right, top) -> 4 emblem (right, bottom).
* Background is flat `#FFF8F0` (light = canvas) and `#0C1054` (dark = anchor). They are seamless ONLY on those surfaces; elsewhere wrap in a container filled with the same colour.
* Text is baked into the image. Do not overlay or re-typeset it; give the widget one Semantics label (`heritage.json` -> banner.semanticLabel) and exclude the image from semantics.
* Never crop, tint, filter, blur, recolour, stretch (use BoxFit.contain, keep aspect), mirror or upscale beyond 1x of the file.
* Pick by theme brightness + container width, not by platform.

## 2. Medallions (Compact / Mini variants, Heritage sheet) — PROVISIONAL
| Slot | Key | Provisional (dev only) | Final (owner adds) |
|---|---|---|---|
| 1 | heritage_1 | provisional/heritage_1.webp | final/heritage_1.webp (original >= 1200x1200) |
| 2 | heritage_2 | provisional/heritage_2.webp | final/heritage_2.webp |
| 3 | heritage_3 | provisional/heritage_3.webp | final/heritage_3.webp |
| 4 | college_emblem | provisional/college_emblem.webp | final/college_emblem.svg (or PNG >= 1024, transparent) |

* Provisional files are 234-250 px crops: fine at <= 96 dp / <= 2x DPR, **not for release**.
* Load `heritage.json`; use `final_file` when it exists, otherwise `file`. No code change when finals arrive.
* Never regenerate, redraw, enhance, upscale or "AI-restore" any of these. Never create stand-in faces.
* Run `python tools/verify_heritage.py` after any change.
