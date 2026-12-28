#!/bin/bash
# Take the pictures of the Apple TV app for the App Store from the demo, in English and Russian.
# Build the app first: mise run build:tv. The pictures go to .artifacts/apple/store-tv/LANGUAGE/NUMBER-NAME.png
set -Eeuo pipefail
cd "$(dirname "$0")/.."
source scripts/lib_simulator.sh
swift build --product reflex
app=dev.proteinunit.layerbay
export REFLEX_PORT=9196
reflex() { perl -e 'alarm 60; exec @ARGV' .build/debug/reflex "$@"; }

make_simulator store-tv "Apple TV 4K" tvOS
trap 'delete_simulator "$device"' EXIT
xcrun simctl install "$device" Apps/DerivedData/tvOS/Build/Products/Debug-appletvsimulator/LayerbayTVApp.app
for language in en ru; do
  out=.artifacts/apple/store-tv/$language number=0
  mkdir -p "$out"
  shot() { sleep 4; number=$((number + 1)); xcrun simctl io "$device" screenshot "$out/$number-$1.png" 2>/dev/null; }
  xcrun simctl terminate "$device" $app 2>/dev/null || true
  sleep 3
  SIMCTL_CHILD_REFLEX_PORT=$REFLEX_PORT xcrun simctl launch "$device" $app \
    -AppleLanguages "($language)" -AppleLocale "$language"
  for _ in $(seq 1 60); do reflex ls >/dev/null 2>&1 && break; sleep 1; done
  sleep 4
  # The tour has no screen on the TV, but its actions hide the actions of the connection.
  reflex do close >/dev/null 2>&1 || true
  reflex do startDemo >/dev/null
  shot printers
  reflex do openPrinter '{"id":1}' >/dev/null
  shot printer
  reflex do openPanel '{"panel":"camera"}' >/dev/null
  shot camera
  reflex do closePanel >/dev/null
  reflex do closePrinter >/dev/null
  reflex do openSettings >/dev/null
  shot settings
  reflex do closeSettings >/dev/null
done
