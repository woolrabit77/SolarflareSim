#!/bin/bash
# Records the promo clips (default: all) into .runtime/promo/clips at 1920x1080, 30 fps, with Godot Movie Maker.
# Movie Maker takes its size from the project's viewport setting, so a temporary override.cfg sets 1920x1080
# (borderless, so the window is not shrunk by the title bar) and is removed again on exit.
# The window covers the screen while a clip records (about 30-60 s each).
#   bash tools/promo/record.sh [intro toggle storm record ensemble compare outro]
set -e
cd "$(dirname "$0")/../.."
GODOT="${GODOT_BIN:-$(ls "$USERPROFILE"/Downloads/Godot_v4.7*-stable_win64.exe/*_console.exe 2>/dev/null | head -1)}"
test -x "$GODOT" || { echo "Godot not found: set GODOT_BIN to the *_console.exe"; exit 1; }
test -e override.cfg && { echo "override.cfg already exists; refusing to overwrite it"; exit 1; }
mkdir -p .runtime/promo/clips
printf '[display]\nwindow/size/viewport_width=1920\nwindow/size/viewport_height=1080\nwindow/size/borderless=true\nwindow/size/initial_position_type=0\nwindow/size/initial_position=Vector2i(0, 0)\n\n[editor]\nmovie_writer/mjpeg_quality=0.95\n' > override.cfg
trap 'rm -f override.cfg' EXIT
for c in ${@:-intro toggle storm record ensemble compare outro}; do
  "$GODOT" --path . --fixed-fps 30 --write-movie ".runtime/promo/clips/$c.avi" --script res://tools/promo/director.gd -- "$c" 2>&1 | grep -iE "movie length|error" | head -5
  echo "== $c done"
done
