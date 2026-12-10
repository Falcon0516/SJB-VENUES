#!/usr/bin/env python3
"""Generates Android adaptive/mipmap icons & launch screens, iOS AppIcon & LaunchScreen,
and Web favicons/manifest/preloader across venue_booking_app, staff_console, and gallery."""

import json
import subprocess
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[3]
DESIGN_BRAND = ROOT / "packages" / "design_system" / "assets" / "brand"

NAVY_BG = (15, 34, 56, 255)  # #0F2238
NAVY_HEX = "#0F2238"


def render_svg_to_png(svg_path: Path, out_png: Path, size: int) -> None:
    out_png.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(
        [
            "rsvg-convert",
            "-w",
            str(size),
            "-h",
            str(size),
            str(svg_path),
            "-o",
            str(out_png),
        ],
        check=True,
    )


def compose_app_icon(svg_path: Path, out_png: Path, size: int, rounded: bool = False) -> None:
    out_png.parent.mkdir(parents=True, exist_ok=True)
    tmp_fg = out_png.with_suffix(".fg.tmp.png")
    mark_size = int(size * 0.68)
    render_svg_to_png(svg_path, tmp_fg, mark_size)
    fg = Image.open(tmp_fg).convert("RGBA")
    tmp_fg.unlink()

    canvas = Image.new("RGBA", (size, size), NAVY_BG if not rounded else (0, 0, 0, 0))
    if rounded:
        mask = Image.new("L", (size, size), 0)
        draw = ImageDraw.Draw(mask)
        radius = int(size * 0.22)
        draw.rounded_rectangle([(0, 0), (size - 1, size - 1)], radius=radius, fill=255)
        bg = Image.new("RGBA", (size, size), NAVY_BG)
        canvas.paste(bg, (0, 0), mask)

    offset = ((size - mark_size) // 2, (size - mark_size) // 2)
    canvas.paste(fg, offset, fg)
    canvas.save(out_png, format="PNG")


def update_web(app_dir: Path, title: str, short_name: str, description: str, svg_path: Path) -> None:
    web_dir = app_dir / "web"
    if not web_dir.exists():
        return
    icons_dir = web_dir / "icons"
    icons_dir.mkdir(parents=True, exist_ok=True)

    compose_app_icon(svg_path, web_dir / "favicon.png", 32, rounded=True)
    compose_app_icon(svg_path, web_dir / "apple-touch-icon.png", 180, rounded=False)
    compose_app_icon(svg_path, icons_dir / "Icon-192.png", 192, rounded=True)
    compose_app_icon(svg_path, icons_dir / "Icon-512.png", 512, rounded=True)
    compose_app_icon(svg_path, icons_dir / "Icon-maskable-192.png", 192, rounded=False)
    compose_app_icon(svg_path, icons_dir / "Icon-maskable-512.png", 512, rounded=False)

    manifest = {
        "name": title,
        "short_name": short_name,
        "start_url": ".",
        "display": "standalone",
        "background_color": NAVY_HEX,
        "theme_color": NAVY_HEX,
        "description": description,
        "orientation": "any",
        "prefer_related_applications": False,
        "icons": [
            {"src": "icons/Icon-192.png", "sizes": "192x192", "type": "image/png"},
            {"src": "icons/Icon-512.png", "sizes": "512x512", "type": "image/png"},
            {
                "src": "icons/Icon-maskable-192.png",
                "sizes": "192x192",
                "type": "image/png",
                "purpose": "maskable",
            },
            {
                "src": "icons/Icon-maskable-512.png",
                "sizes": "512x512",
                "type": "image/png",
                "purpose": "maskable",
            },
        ],
    }
    (web_dir / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")

    svg_inline = svg_path.read_text(encoding="utf-8").strip()
    html = f"""<!DOCTYPE html>
<html lang="en">
<head>
  <base href="$FLUTTER_BASE_HREF">
  <meta charset="UTF-8">
  <meta content="IE=Edge" http-equiv="X-UA-Compatible">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <meta name="description" content="{description}">
  <meta name="theme-color" content="{NAVY_HEX}">
  <meta name="mobile-web-app-capable" content="yes">
  <meta name="apple-mobile-web-app-status-bar-style" content="black-translucent">
  <meta name="apple-mobile-web-app-title" content="{short_name}">
  <link rel="apple-touch-icon" href="apple-touch-icon.png">
  <link rel="icon" type="image/png" sizes="32x32" href="favicon.png">
  <link rel="manifest" href="manifest.json">
  <title>{title}</title>
  <style>
    html, body {{
      margin: 0;
      padding: 0;
      width: 100%;
      height: 100%;
      background-color: {NAVY_HEX};
      color: #FAF8F4;
      font-family: Georgia, serif;
      overflow: hidden;
    }}
    #sjb-preloader {{
      position: fixed;
      inset: 0;
      display: flex;
      flex-direction: column;
      align-items: center;
      justify-content: center;
      background-color: {NAVY_HEX};
      z-index: 9999;
      transition: opacity 260ms ease;
    }}
    #sjb-preloader .mark {{
      width: 64px;
      height: 64px;
      margin-bottom: 18px;
    }}
    #sjb-preloader .wordmark {{
      font-size: 26px;
      letter-spacing: -0.01em;
      color: #FAF8F4;
      margin-bottom: 14px;
    }}
    #sjb-preloader .rule-track {{
      width: 128px;
      height: 2px;
      background: rgba(250, 248, 244, 0.14);
      overflow: hidden;
      border-radius: 2px;
    }}
    #sjb-preloader .rule-fill {{
      width: 48%;
      height: 100%;
      background: #B08D57;
      animation: sjbRuleSweep 1.2s cubic-bezier(0.2, 0, 0, 1) infinite;
    }}
    @keyframes sjbRuleSweep {{
      0% {{ transform: translateX(-100%); }}
      100% {{ transform: translateX(260%); }}
    }}
  </style>
</head>
<body>
  <div id="sjb-preloader" aria-label="Loading {title}">
    <div class="mark">{svg_inline}</div>
    <div class="wordmark">{title}</div>
    <div class="rule-track"><div class="rule-fill"></div></div>
  </div>
  <script>
    window.addEventListener('flutter-first-frame', function () {{
      var el = document.getElementById('sjb-preloader');
      if (el) {{
        el.style.opacity = '0';
        setTimeout(function () {{ el.remove(); }}, 280);
      }}
    }});
  </script>
  <script src="flutter_bootstrap.js" async></script>
</body>
</html>
"""
    (web_dir / "index.html").write_text(html, encoding="utf-8")


def update_android(app_dir: Path, svg_path: Path) -> None:
    res = app_dir / "android" / "app" / "src" / "main" / "res"
    if not res.exists():
        return
    sizes = {
        "mipmap-mdpi": 48,
        "mipmap-hdpi": 72,
        "mipmap-xhdpi": 96,
        "mipmap-xxhdpi": 144,
        "mipmap-xxxhdpi": 192,
    }
    for folder, px in sizes.items():
        compose_app_icon(svg_path, res / folder / "ic_launcher.png", px, rounded=True)
        render_svg_to_png(svg_path, res / folder / "ic_launcher_foreground.png", px)

    render_svg_to_png(svg_path, res / "drawable" / "launch_mark.png", 160)
    (res / "values" / "colors.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n    <color name="ic_launcher_background">#0F2238</color>\n</resources>\n',
        encoding="utf-8",
    )
    (res / "drawable" / "launch_background.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<layer-list xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <item android:drawable="@color/ic_launcher_background" />\n'
        '    <item>\n'
        '        <bitmap\n'
        '            android:gravity="center"\n'
        '            android:src="@drawable/launch_mark" />\n'
        '    </item>\n'
        '</layer-list>\n',
        encoding="utf-8",
    )
    anydpi = res / "mipmap-anydpi-v26"
    anydpi.mkdir(parents=True, exist_ok=True)
    (anydpi / "ic_launcher.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <background android:drawable="@color/ic_launcher_background" />\n'
        '    <foreground android:drawable="@mipmap/ic_launcher_foreground" />\n'
        '    <monochrome android:drawable="@mipmap/ic_launcher_foreground" />\n'
        '</adaptive-icon>\n',
        encoding="utf-8",
    )


def update_ios(app_dir: Path, svg_path: Path) -> None:
    ios_res = app_dir / "ios" / "Runner"
    if not ios_res.exists():
        return
    appicon = ios_res / "Assets.xcassets" / "AppIcon.appiconset"
    if appicon.exists():
        for png in appicon.glob("Icon-App-*.png"):
            with Image.open(png) as im:
                sz = im.size[0]
            compose_app_icon(svg_path, png, sz, rounded=False)

    launch_set = ios_res / "Assets.xcassets" / "LaunchImage.imageset"
    if launch_set.exists():
        render_svg_to_png(svg_path, launch_set / "LaunchImage.png", 120)
        render_svg_to_png(svg_path, launch_set / "LaunchImage@2x.png", 240)
        render_svg_to_png(svg_path, launch_set / "LaunchImage@3x.png", 360)

    storyboard = ios_res / "Base.lproj" / "LaunchScreen.storyboard"
    if storyboard.exists():
        text = storyboard.read_text(encoding="utf-8")
        text = text.replace(
            'red="1" green="1" blue="1" alpha="1"',
            'red="0.0588" green="0.1333" blue="0.2196" alpha="1"',
        )
        storyboard.write_text(text, encoding="utf-8")


def main() -> None:
    renter_svg = DESIGN_BRAND / "logo_mark_ivory.svg"
    staff_svg = DESIGN_BRAND / "logo_mark_staff.svg"

    renter_dir = ROOT / "apps" / "venue_booking_app"
    update_web(
        renter_dir,
        "SJB Venue Hub",
        "SJB Venues",
        "Book auditoriums, seminar halls, galleries, and campus spaces at SJB Institute of Technology.",
        renter_svg,
    )
    update_android(renter_dir, renter_svg)
    update_ios(renter_dir, renter_svg)

    staff_dir = ROOT / "apps" / "staff_console"
    update_web(
        staff_dir,
        "SJB Staff Console",
        "SJB Staff",
        "SJB Institute of Technology venue approvals, master calendar, and configuration console.",
        staff_svg,
    )
    update_android(staff_dir, staff_svg)
    update_ios(staff_dir, staff_svg)

    gallery_dir = ROOT / "packages" / "design_system" / "gallery"
    update_web(
        gallery_dir,
        "SJB Design Gallery",
        "SJB Gallery",
        "The Quiet Atrium — Design System Component Gallery.",
        renter_svg,
    )
    print("Native branding, icons, and preloaders generated successfully.")


if __name__ == "__main__":
    main()
