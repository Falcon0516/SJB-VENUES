#!/usr/bin/env python3
"""Checks heritage.json order + banner artwork + medallion assets. Exit 1 on hard failure.
Banner artwork (Full variant) is FINAL; medallions may be provisional (blocks RELEASE READY)."""
import json, sys, pathlib
require_final = "--require-final" in sys.argv
root = pathlib.Path(__file__).resolve().parent.parent / "packages" / "design_system" / "assets" / "heritage"
cfg = json.loads((root / "heritage.json").read_text(encoding="utf-8"))
EXPECT = ["heritage_1", "heritage_2", "heritage_3", "college_emblem", "silver_jubilee_25"]
fail = 0
try:
    from PIL import Image
except ImportError:
    Image = None

if cfg["order"] != EXPECT:
    print("FAIL order must be", EXPECT, "got", cfg["order"]); fail = 1
extras = [cfg["emblem"]] + ([cfg["silver_jubilee"]] if "silver_jubilee" in cfg else [])
ids = [s["id"] for s in cfg["slots"]] + [e["id"] for e in extras]
if ids != EXPECT:
    print("FAIL slot order mismatch", ids); fail = 1

# ---- banner artwork (Full variant) ----
print("-- banner artwork")
SURF = {"light": (255, 248, 240), "dark": (15, 34, 56)}       # #FFF8F0 / #0F2238
for bp in ("desktop", "mobile"):
    for theme in ("light", "dark"):
        v = cfg["banner"]["variants"][bp][theme]
        for key in ("file", "master"):
            p = root / v[key]
            if not p.exists():
                print("FAIL missing", v[key]); fail = 1; continue
            msg = f"{bp:8s} {theme:5s} {key:6s} {v[key]}"
            if Image:
                im = Image.open(p).convert("RGB")
                px22 = im.getpixel((2, 2))
                msg += f" {im.size[0]}x{im.size[1]} (2,2)={px22}"
                if list(im.size) != v["size"]:
                    print("FAIL size", v[key], im.size, "expected", v["size"]); fail = 1
                if px22 != SURF[theme]:
                    print("FAIL edge colour of", v[key], "is not the", theme, "surface colour"); fail = 1
            print(msg)

# ---- medallions ----
print("-- medallions")
items = cfg["slots"] + extras
final_ready = True
for it in items:
    fin, prov = root / it["final_file"], root / it["file"]
    path = fin if fin.exists() else prov
    if not fin.exists(): final_ready = False
    if not path.exists():
        print("FAIL missing", path); fail = 1; continue
    kind = "FINAL" if path == fin else "PROVISIONAL"
    msg = f"{it['id']:15s} {kind:11s} {path.relative_to(root)}"
    if Image and path.suffix.lower() in (".png", ".webp", ".jpg"):
        w, h = Image.open(path).size
        msg += f" {w}x{h}"
        if kind == "FINAL" and it["id"] not in ("college_emblem", "silver_jubilee_25") and min(w, h) < 1200:
            print("FAIL", it["id"], "final portrait must be >= 1200 px"); fail = 1
    print(msg)
names_ok = True
for s in cfg["slots"]:
    if s["name"].startswith("TODO"):
        names_ok = False
        print("WARN", s["id"], "name/designation not confirmed by administration")
print("RELEASE READY" if (final_ready and names_ok and not fail)
      else "NOT RELEASE READY (provisional medallions / unconfirmed names / failures)")
if require_final and not (final_ready and names_ok):
    fail = 1
sys.exit(fail)
