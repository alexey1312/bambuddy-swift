#!/bin/bash
# Take the pictures of the Apple TV app for the App Store from the demo, in English and Russian.
# Build the app first: mise run build:tv. The pictures go to .artifacts/apple/store-tv/LANGUAGE/NUMBER-NAME.png
set -Eeuo pipefail
cd "$(dirname "$0")/.."
source scripts/lib_simulator.sh
source scripts/lib_evening.sh
swift build --product reflex
app=dev.proteinunit.layerbay
export REFLEX_PORT=9196
reflex() { perl -e 'alarm 60; exec @ARGV' .build/debug/reflex "$@"; }

# The other type of this device has only 1080 lines.
make_simulator store-tv "Apple TV 4K.*generation\\)$" tvOS
trap 'delete_simulator "$device"' EXIT
xcrun simctl install "$device" Apps/DerivedData/tvOS/Build/Products/Debug-appletvsimulator/LayerbayTVApp.app
for language in en ru; do
  out=.artifacts/apple/store-tv/$language number=0
  mkdir -p "$out"
  shot() { sleep 4; number=$((number + 1)); xcrun simctl io "$device" screenshot "$out/$number-$1.png" 2>/dev/null; }
  xcrun simctl terminate "$device" $app 2>/dev/null || true
  sleep 3
  SIMCTL_CHILD_TZ=$(evening) SIMCTL_CHILD_REFLEX_PORT=$REFLEX_PORT xcrun simctl launch "$device" $app \
    -AppleLanguages "($language)" -AppleLocale "$language"
  for _ in $(seq 1 60); do reflex ls >/dev/null 2>&1 && break; sleep 1; done
  sleep 4
  # The tour has no screen on the TV, but its actions hide the actions of the connection.
  reflex do close >/dev/null 2>&1 || true
  reflex do startDemo >/dev/null
  shot printers
  reflex do openPrinter '{"id":1}' >/dev/null
  shot printer
  reflex do closePrinter >/dev/null
  sleep 3
  # This printer waits for a person.
  reflex do openPrinter '{"id":3}' >/dev/null
  shot problem
  reflex do closePrinter >/dev/null
done
