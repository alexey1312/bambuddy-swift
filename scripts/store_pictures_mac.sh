#!/bin/bash
# Take the pictures of the Mac app for the App Store from the demo, in English and Russian.
# It changes the displays and photographs the screen, so it runs only in CI: gh workflow run apple.yml -f devices=store-mac
# The pictures go to .artifacts/apple/store-mac/LANGUAGE/NUMBER-NAME.png: only the window, at 2x.
# render_store_pictures.py then makes the pages from them.
set -Eeuo pipefail
cd "$(dirname "$0")/.."
[[ -n ${CI:-} ]] || { echo "This script changes the displays of the computer. Start it in CI." >&2; exit 1; }
source scripts/lib_evening.sh
work=$(mktemp -d)
app=0 display=0
trap 'kill $app $display 2>/dev/null; rm -rf "$work"' EXIT
clang -fobjc-arc -Wl,-undefined,dynamic_lookup -framework AppKit scripts/mac_pictures.m -o "$work/helper"
swift build --product reflex
export REFLEX_PORT=9197
reflex() { perl -e 'alarm 60; exec @ARGV' .build/debug/reflex "$@"; }

"$work/helper" display >"$work/display" &
display=$!
sleep 8
cat "$work/display"
# Without the second display, the pictures are not sharp, but they show if the rest works.
kill -0 $display 2>/dev/null || { echo "::warning::No display with 2x"; display=0; }

for language in en ru; do
  out=.artifacts/apple/store-mac/$language number=0
  mkdir -p "$out"
  TZ=$(evening) LAYERBAY_MEMORY=1 Apps/DerivedData/macOS/Build/Products/Debug/Layerbay.app/Contents/MacOS/Layerbay \
    -AppleLanguages "($language)" -AppleLocale "$language" -ApplePersistenceIgnoreState YES -AppleShowScrollBars WhenScrolling &
  app=$!
  for _ in $(seq 1 60); do reflex ls >/dev/null 2>&1 && break; sleep 1; done
  osascript -e "tell application \"System Events\" to set frontmost of (first process whose unix id is $app) to true" || true
  shot() {
    sleep 4
    number=$((number + 1))
    screencapture -x -o -l "$("$work/helper" window $app)" "$out/$number-$1.png"
  }
  reflex do close >/dev/null 2>&1 || true
  reflex do startDemo >/dev/null
  sleep 4
  reflex do selectSection '{"section":"printers"}' >/dev/null
  reflex do openLink '{"id":1}' >/dev/null
  shot printer
  reflex do selectSection '{"section":"queue"}' >/dev/null
  shot queue
  reflex do selectSection '{"section":"models"}' >/dev/null
  shot models
  reflex do selectSection '{"section":"filament"}' >/dev/null
  shot filament
  reflex do selectSection '{"section":"history"}' >/dev/null
  reflex do selectHistoryPage '{"page":"statistics"}' >/dev/null
  shot statistics
  kill $app
  wait $app 2>/dev/null || true
done
