#!/usr/bin/env python3
"""Pure-Pillow asset re-grade and Midnight Navy (#0F2238) color-match pipeline.

1. Remaps flat #0C1054 (12, 16, 84) purplish-indigo background pixels (plus smooth
   dark-halo transitions where B > R+18 and B > G+18 outside circular medallion
   bounds) to exact Midnight Navy #0F2238 (15, 34, 56) in:
   - packages/design_system/assets/heritage/banner/heritage_laptop_dark.{png,webp}
   - packages/design_system/assets/heritage/banner/heritage_mobile_dark.{png,webp}
   - packages/design_system/assets/decor/atrium/G04_navy_plaster_tile_1024.webp
   Updates packages/design_system/assets/heritage/heritage.json ("dark": "#0F2238").

2. Applies a subtle warm Dawn 3D LUT (+warmth highlights -> #FFE2BF, darks -> #0F2238)
   across packages/design_system/assets/decor/{surfaces,patterns,overlays}/*.webp
   and packages/design_system/assets/brand/*.webp preserving dimensions & alpha.
"""

from __future__ import annotations

import json
import math
import pathlib
import sys
from typing import Iterable

from PIL import Image, ImageFilter

OLD_BG = (12, 16, 84)      # #0C1054 purplish-indigo
NEW_BG = (15, 34, 56)      # #0F2238 Midnight Navy
DAWN_HI = (255, 226, 191)  # #FFE2BF warm Dawn highlight

BANNER_SPECS = {
    "heritage_laptop_dark": {
        "centers": [(175.5, 167.5), (175.5, 391.5), (2703.5, 167.5), (2703.5, 391.5)],
        "radius": 96.0,
    },
    "heritage_mobile_dark": {
        "centers": [(113.5, 131.5), (113.5, 317.5), (1055.5, 131.5), (1055.5, 317.5)],
        "radius": 78.0,
    },
}


def _clamp_u8(val: float) -> int:
    return 0 if val < 0 else (255 if val > 255 else int(round(val)))


def remap_dark_banner(im: Image.Image, centers: list[tuple[float, float]], radius: float) -> Image.Image:
    """Remap #0C1054 background and outer dark-halo pixels outside medallions to #0F2238."""
    rgb = im.convert("RGB")
    w, h = rgb.size
    px = rgb.load()
    r2 = radius * radius

    dr = NEW_BG[0] - OLD_BG[0]  # +3
    dg = NEW_BG[1] - OLD_BG[1]  # +18
    db = NEW_BG[2] - OLD_BG[2]  # -28

    for y in range(h):
        for x in range(w):
            # Preserve circular medallion interiors, portraits, emblem disc, and orange rings.
            inside = False
            for cx, cy in centers:
                dx = x - cx
                dy = y - cy
                if dx * dx + dy * dy <= r2:
                    inside = True
                    break
            if inside:
                continue

            r, g, b = px[x, y]
            if (r, g, b) == OLD_BG:
                px[x, y] = NEW_BG
            elif b > r + 18 and b > g + 18:
                m = r if r > g else g
                if m < 200:
                    # Smoothly shift only the #0C1054 background component in anti-aliased
                    # text/hairline/glow pixels; leave #D5D2F0 (213, 210, 240) and bright text untouched.
                    w_bg = (200.0 - m) / (200.0 - 16.0)
                    if w_bg > 1.0:
                        w_bg = 1.0
                    elif w_bg < 0.0:
                        w_bg = 0.0
                    px[x, y] = (
                        _clamp_u8(r + w_bg * dr),
                        _clamp_u8(g + w_bg * dg),
                        _clamp_u8(b + w_bg * db),
                    )
    return rgb


def remap_navy_plaster_tile(im: Image.Image) -> Image.Image:
    """Shift G04 purplish-indigo plaster tile (#12174A avg) to Midnight Navy #0F2238."""
    rgb = im.convert("RGB")
    w, h = rgb.size
    px = rgb.load()

    # Source G04 tile averages ~(18, 23.5, 74). Re-center plaster relief onto #0F2238 (15, 34, 56).
    src_r, src_g, src_b = 18.0, 23.5, 74.0
    scale = 0.85
    for y in range(h):
        for x in range(w):
            r, g, b = px[x, y]
            px[x, y] = (
                _clamp_u8(NEW_BG[0] + (r - src_r) * scale),
                _clamp_u8(NEW_BG[1] + (g - src_g) * scale),
                _clamp_u8(NEW_BG[2] + (b - src_b) * scale),
            )
    return rgb


def build_dawn_lut() -> ImageFilter.Color3DLUT:
    """Subtle warm Dawn 3D LUT (+6% warmth toward #FFE2BF, darks toward #0F2238, -4% contrast)."""
    navy = (NEW_BG[0] / 255.0, NEW_BG[1] / 255.0, NEW_BG[2] / 255.0)
    dawn = (DAWN_HI[0] / 255.0, DAWN_HI[1] / 255.0, DAWN_HI[2] / 255.0)

    def lut_fn(r: float, g: float, b: float) -> tuple[float, float, float]:
        lum = 0.2126 * r + 0.7152 * g + 0.0722 * b

        # -4% contrast around neutral midtone
        rc = 0.5 + 0.96 * (r - 0.5)
        gc = 0.5 + 0.96 * (g - 0.5)
        bc = 0.5 + 0.96 * (b - 0.5)

        # Warm highlights toward #FFE2BF (+6% warmth scaled by luminance)
        w_hi = 0.06 * (lum ** 1.25)
        rc = rc * (1.0 - w_hi) + dawn[0] * w_hi
        gc = gc * (1.0 - w_hi) + dawn[1] * w_hi
        bc = bc * (1.0 - w_hi) + dawn[2] * w_hi

        # Pull low-mid darks gently toward #0F2238 while keeping pure black (lum=0) anchored
        w_sh = 0.14 * ((1.0 - lum) ** 2.0) * (1.0 - math.exp(-lum * 18.0))
        rc = rc * (1.0 - w_sh) + navy[0] * w_sh
        gc = gc * (1.0 - w_sh) + navy[1] * w_sh
        bc = bc * (1.0 - w_sh) + navy[2] * w_sh

        return (
            0.0 if rc < 0.0 else (1.0 if rc > 1.0 else rc),
            0.0 if gc < 0.0 else (1.0 if gc > 1.0 else gc),
            0.0 if bc < 0.0 else (1.0 if bc > 1.0 else bc),
        )

    return ImageFilter.Color3DLUT.generate(17, lut_fn)


def apply_lut_preserve_alpha(im: Image.Image, lut: ImageFilter.Color3DLUT) -> Image.Image:
    """Apply Color3DLUT while preserving original dimensions, mode, and alpha channel."""
    has_alpha = im.mode in ("RGBA", "LA") or (im.mode == "P" and "transparency" in im.info)
    if has_alpha:
        rgba = im.convert("RGBA")
        r, g, b, a = rgba.split()
        graded = Image.merge("RGB", (r, g, b)).filter(lut)
        gr, gg, gb = graded.split()
        return Image.merge("RGBA", (gr, gg, gb, a))
    return im.convert("RGB").filter(lut)


def iter_regrade_targets(assets_root: pathlib.Path) -> Iterable[pathlib.Path]:
    dirs = [
        assets_root / "decor" / "surfaces",
        assets_root / "decor" / "patterns",
        assets_root / "decor" / "overlays",
        assets_root / "brand",
    ]
    for d in dirs:
        if d.exists():
            for p in sorted(d.glob("*.webp")):
                yield p


def main() -> int:
    repo_root = pathlib.Path(__file__).resolve().parent.parent
    assets_root = repo_root / "packages" / "design_system" / "assets"
    heritage_root = assets_root / "heritage"
    banner_dir = heritage_root / "banner"

    # 1. Color-match dark Heritage banners (#0C1054 -> #0F2238)
    for stem, spec in BANNER_SPECS.items():
        png_path = banner_dir / f"{stem}.png"
        webp_path = banner_dir / f"{stem}.webp"
        if not png_path.exists():
            print(f"ERROR: missing {png_path}", file=sys.stderr)
            return 1
        with Image.open(png_path) as im:
            out = remap_dark_banner(im, spec["centers"], spec["radius"])
        out.save(png_path, format="PNG", optimize=True)
        out.save(webp_path, format="WEBP", lossless=True, quality=100)
        print(f"Color-matched banner: {png_path.name} & {webp_path.name} (2,2)={out.getpixel((2, 2))}")

    # 2. Color-match G04_navy_plaster_tile_1024.webp
    g04_path = assets_root / "decor" / "atrium" / "G04_navy_plaster_tile_1024.webp"
    if g04_path.exists():
        with Image.open(g04_path) as im:
            out_g04 = remap_navy_plaster_tile(im)
        out_g04.save(g04_path, format="WEBP", quality=88, method=6)
        print(f"Color-matched plaster tile: {g04_path.name} (2,2)={out_g04.getpixel((2, 2))}")

    # 3. Update heritage.json dark surface hex to #0F2238
    cfg_path = heritage_root / "heritage.json"
    cfg = json.loads(cfg_path.read_text(encoding="utf-8"))
    cfg["banner"]["surface"]["dark"] = "#0F2238"
    cfg_path.write_text(json.dumps(cfg, indent=2) + "\n", encoding="utf-8")
    print(f"Updated {cfg_path.relative_to(repo_root)} surface.dark -> #0F2238")

    # 4. Subtle warm Dawn LUT across decor/{surfaces,patterns,overlays}/*.webp and brand/*.webp
    lut = build_dawn_lut()
    before_bytes = 0
    after_bytes = 0
    count = 0
    for target in iter_regrade_targets(assets_root):
        orig_size = target.stat().st_size
        before_bytes += orig_size
        with Image.open(target) as im:
            orig_dims = im.size
            graded = apply_lut_preserve_alpha(im, lut)
        assert graded.size == orig_dims, f"Dimension mismatch on {target}"
        graded.save(target, format="WEBP", quality=86, method=6)
        after_bytes += target.stat().st_size
        count += 1

    print(
        f"Re-graded {count} WebP plates with Dawn LUT: "
        f"{before_bytes / 1024 / 1024:.2f} MB -> {after_bytes / 1024 / 1024:.2f} MB"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
