#!/bin/bash
# Take the pictures for the App Store on both displays of a booted iPhone Duo simulator, in each language.
# Usage: duo_pictures.sh UDID. It needs the built iPhone app and the tool `hinge` (docs/foldables.md).
# The pictures go to .artifacts/apple/store/LANGUAGE/duo-DISPLAY-NAME.png. The phone goes back to its old pose.
set -euo pipefail
cd "$(dirname "$0")/.."
device=${1:?Give the UDID of a booted iPhone Duo simulator}
app=dev.proteinunit.layerbay
export REFLEX_PORT=9196
swift build --product reflex
reflex=.build/debug/reflex

posture() { hinge -d "$device" posture --json | python3 -c "import json, sys; print(json.load(sys.stdin)['$1'])"; }
# A jump of the hinge can stop the change of the display, so it always moves.
move() { hinge -d "$device" sweep "$(posture angle)" "$1" 0.6 >/dev/null; sleep 2; }
do_action() { "$reflex" do "$@" >/dev/null; }
shot() { sleep 2; xcrun simctl io "$device" screenshot --display="$1" "$out/duo-$2.png" 2>/dev/null; }

angle=$(posture angle) orientation=$(posture orientation)
finish() {
  xcrun simctl status_bar "$device" clear
  move "$angle"
  hinge -d "$device" orient "$orientation" >/dev/null
}
trap finish EXIT
hinge -d "$device" orient portrait >/dev/null
xcrun simctl install "$device" Apps/DerivedData/iOS/Build/Products/Debug-iphonesimulator/Layerbay.app
xcrun simctl status_bar "$device" override --time 9:41 --batteryState charged --batteryLevel 100 --wifiBars 3
for language in en ru kk; do
  out=.artifacts/apple/store/$language
  mkdir -p "$out"
  move 0
  SIMCTL_CHILD_REFLEX_PORT=$REFLEX_PORT xcrun simctl launch --terminate-running-process "$device" $app \
    -AppleLanguages "($language)" -AppleLocale "$language"
  for _ in $(seq 1 60); do "$reflex" ls >/dev/null 2>&1 && break; sleep 1; done
  # The demo stays open after the first start.
  "$reflex" do startDemo >/dev/null 2>&1 || true
  sleep 2
  do_action selectSection '{"section":"printers"}'
  do_action openPrinter '{"id":1}'
  shot 1 outer-printer
  move 180
  shot 3 inner-printers
  do_action selectSection '{"section":"history"}'
  shot 3 inner-history
  do_action selectSection '{"section":"models"}'
  shot 3 inner-models
  move 0
  do_action selectSection '{"section":"filament"}'
  shot 1 outer-filament
done
