#!/bin/bash
# Makes the pictures of the site from the demo of the app. It needs a Mac and cwebp (brew install webp).
#
# website_pictures.sh            draws the phone screens and the Live Activity, light and dark (three to four minutes)
# website_pictures.sh RUN        also takes the Apple TV and the watch from a run of the workflow "Apple"
#
# RENDERED=folder uses screens that ScreenTests saved before.
set -euo pipefail
cd "$(dirname "$0")/.."
out=site/images
work=$(mktemp -d)
trap '/bin/rm -rf "$work"' EXIT
mkdir -p "$out"

screens=${RENDERED:-$work/screens}
if [[ -z ${RENDERED:-} ]]; then
  mkdir -p "$screens"
  RENDER_SCALE=3 RENDER_LANGUAGE=en RENDER_SCREENS=$screens swift test --filter ScreenTests
fi
for scheme in light dark; do
  for screen in printers queue library filament history; do
    cwebp -quiet -q 84 -crop 0 0 1179 2556 -resize 640 0 "$screens/$screen-$scheme.png" -o "$out/$screen-$scheme.webp"
  done
  cwebp -quiet -q 84 -crop 0 0 1179 2556 -resize 786 0 "$screens/printer-1-$scheme.png" -o "$out/printer-$scheme.webp"
  # The list and the printer of a wide window. The drawing of the sidebar is not correct outside a real window.
  cwebp -quiet -q 84 -crop 632 0 2908 2340 -resize 1300 0 "$screens/mac-$scheme.png" -o "$out/window-$scheme.webp"
  # Only the first of the two activities.
  cwebp -quiet -q 88 -crop 0 80 1110 260 "$screens/activity-$scheme.png" -o "$out/activity-$scheme.webp"
done

if [[ -n ${1:-} ]]; then
  gh run download "$1" --name apple --dir "$work/run"
  shots=$(dirname "$(find "$work/run" -name tv-2-printers.png | head -1)")
  cwebp -quiet -q 84 -resize 1440 0 "$shots/tv-2-printers.png" -o "$out/tv.webp"
  cwebp -quiet -q 88 "$shots/watch-3-printer.png" -o "$out/watch.webp"
fi
du -ch "$out"/* | tail -1
