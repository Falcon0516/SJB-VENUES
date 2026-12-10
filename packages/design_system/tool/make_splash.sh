#!/usr/bin/env bash
set -euo pipefail

# Generates splash_portrait.mp4, splash_landscape.mp4, and splash_preview.webp
# from architectural keyframe plates using ffmpeg.
# Usage: ./make_splash.sh [keyframes_dir]

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PKG_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
OUT_DIR="$PKG_ROOT/assets/splash"
SRC_DIR="${1:-$PKG_ROOT/assets/brand}"

mkdir -p "$OUT_DIR"

K1="$SRC_DIR/stone_wall_navy.webp"
K2="$SRC_DIR/arch_light_on_wall.webp"
K3="$PKG_ROOT/assets/decor/surfaces/navy_stone_honed.webp"
K4="$SRC_DIR/brass_rule_detail.webp"
K5="$SRC_DIR/texture_navy_linen.webp"
K6="$PKG_ROOT/assets/decor/surfaces/navy_plaster.webp"

echo "Generating splash_landscape.mp4..."
ffmpeg -y -hide_banner -loglevel error \
  -loop 1 -t 1.2 -i "$K1" \
  -loop 1 -t 1.2 -i "$K2" \
  -loop 1 -t 1.3 -i "$K3" \
  -loop 1 -t 1.2 -i "$K4" \
  -loop 1 -t 1.0 -i "$K5" \
  -loop 1 -t 1.3 -i "$K6" \
  -filter_complex "
    [0:v]scale=1280:720:force_original_aspect_ratio=increase,crop=1280:720,setsar=1,format=yuv420p[v0];
    [1:v]scale=1280:720:force_original_aspect_ratio=increase,crop=1280:720,setsar=1,format=yuv420p[v1];
    [2:v]scale=1280:720:force_original_aspect_ratio=increase,crop=1280:720,setsar=1,format=yuv420p[v2];
    [3:v]scale=1280:720:force_original_aspect_ratio=increase,crop=1280:720,setsar=1,format=yuv420p[v3];
    [4:v]scale=1280:720:force_original_aspect_ratio=increase,crop=1280:720,setsar=1,format=yuv420p[v4];
    [5:v]scale=1280:720:force_original_aspect_ratio=increase,crop=1280:720,setsar=1,format=yuv420p[v5];
    [v0][v1]xfade=transition=fade:duration=0.26:offset=0.80[x01];
    [x01][v2]xfade=transition=fade:duration=0.26:offset=1.70[x02];
    [x02][v3]xfade=transition=smoothleft:duration=0.26:offset=2.70[x03];
    [x03][v4]xfade=transition=fade:duration=0.26:offset=3.60[x04];
    [x04][v5]xfade=transition=fade:duration=0.35:offset=4.40,fps=30[vout]
  " \
  -map "[vout]" -c:v libx264 -preset medium -crf 24 -movflags +faststart \
  "$OUT_DIR/splash_landscape.mp4"

echo "Generating splash_portrait.mp4..."
ffmpeg -y -hide_banner -loglevel error \
  -loop 1 -t 1.2 -i "$K1" \
  -loop 1 -t 1.2 -i "$K2" \
  -loop 1 -t 1.3 -i "$K3" \
  -loop 1 -t 1.2 -i "$K4" \
  -loop 1 -t 1.0 -i "$K5" \
  -loop 1 -t 1.3 -i "$K6" \
  -filter_complex "
    [0:v]scale=720:1280:force_original_aspect_ratio=increase,crop=720:1280,setsar=1,format=yuv420p[v0];
    [1:v]scale=720:1280:force_original_aspect_ratio=increase,crop=720:1280,setsar=1,format=yuv420p[v1];
    [2:v]scale=720:1280:force_original_aspect_ratio=increase,crop=720:1280,setsar=1,format=yuv420p[v2];
    [3:v]scale=720:1280:force_original_aspect_ratio=increase,crop=720:1280,setsar=1,format=yuv420p[v3];
    [4:v]scale=720:1280:force_original_aspect_ratio=increase,crop=720:1280,setsar=1,format=yuv420p[v4];
    [5:v]scale=720:1280:force_original_aspect_ratio=increase,crop=720:1280,setsar=1,format=yuv420p[v5];
    [v0][v1]xfade=transition=fade:duration=0.26:offset=0.80[x01];
    [x01][v2]xfade=transition=fade:duration=0.26:offset=1.70[x02];
    [x02][v3]xfade=transition=smoothleft:duration=0.26:offset=2.70[x03];
    [x03][v4]xfade=transition=fade:duration=0.26:offset=3.60[x04];
    [x04][v5]xfade=transition=fade:duration=0.35:offset=4.40,fps=30[vout]
  " \
  -map "[vout]" -c:v libx264 -preset medium -crf 24 -movflags +faststart \
  "$OUT_DIR/splash_portrait.mp4"

echo "Generating splash_preview.webp..."
TMP_FRAMES="$(mktemp -d)"
trap 'rm -rf "$TMP_FRAMES"' EXIT
ffmpeg -y -hide_banner -loglevel error \
  -i "$OUT_DIR/splash_portrait.mp4" \
  -vf "fps=8,scale=300:-2:flags=lanczos" \
  "$TMP_FRAMES/frame_%04d.png"

if command -v img2webp >/dev/null 2>&1; then
  img2webp -loop 0 -d 125 -q 38 -m 6 "$TMP_FRAMES"/frame_*.png -o "$OUT_DIR/splash_preview.webp"
else
  python3 -c "
import glob
from PIL import Image
frames = [Image.open(p) for p in sorted(glob.glob('$TMP_FRAMES/frame_*.png'))]
frames[0].save('$OUT_DIR/splash_preview.webp', save_all=True, append_images=frames[1:], duration=125, loop=0, quality=38)
"
fi

ls -lh "$OUT_DIR"
