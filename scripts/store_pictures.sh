#!/bin/bash
# Take the pictures for the App Store from the demo, in each language of the app.
# Usage: store_pictures.sh [large]. The pictures go to .artifacts/apple/store/LANGUAGE/DEVICE-NUMBER-NAME.png
# With "large", the text has a size for accessibility and the pictures are only for a check: .artifacts/apple/large
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib_simulator.sh
swift build --product reflex
reflex=.build/debug/reflex
app=dev.proteinunit.layerbay
port=9195
folder=store languages="en ru kk"
[[ ${1:-} == large ]] && folder=large languages="en ru"

pictures() { # NAME TYPE
  make_simulator "$1" "$2" iOS
  xcrun simctl install "$device" Apps/DerivedData/iOS/Build/Products/Debug-iphonesimulator/Layerbay.app
  xcrun simctl status_bar "$device" override --time 9:41 --batteryState charged --batteryLevel 100 --wifiBars 3
  [[ $folder == store ]] || xcrun simctl ui "$device" content_size accessibility-extra-large
  local language
  for language in $languages; do
    local out=.artifacts/apple/$folder/$language number=0
    mkdir -p "$out"
    REFLEX_PORT=$port SIMCTL_CHILD_REFLEX_PORT=$port xcrun simctl launch --terminate-running-process "$device" $app \
      -AppleLanguages "($language)" -AppleLocale "$language"
    export REFLEX_PORT=$port
    for _ in $(seq 1 60); do "$reflex" ls >/dev/null 2>&1 && break; sleep 1; done
    sleep 3
    # The demo stays open after the first start.
    "$reflex" do startDemo >/dev/null 2>&1 || true
    sleep 3
    shot() { sleep 3; number=$((number + 1)); xcrun simctl io "$device" screenshot "$out/$name-$number-$1.png" 2>/dev/null; }
    name=$1
    "$reflex" do selectSection '{"section":"printers"}' >/dev/null
    # An iPad shows a printer next to the list.
    [[ $name == pad ]] || "$reflex" do closePrinter >/dev/null 2>&1 || true
    shot printers
    # A printer on the screen hides "openPrinter", but the app always has "openLink".
    "$reflex" do openLink '{"id":1}' >/dev/null
    shot printer
    "$reflex" do selectSection '{"section":"history"}' >/dev/null
    "$reflex" do selectHistoryPage '{"page":"statistics"}' >/dev/null
    shot statistics
    "$reflex" do selectSection '{"section":"filament"}' >/dev/null
    shot filament
    "$reflex" do selectSection '{"section":"models"}' >/dev/null
    shot models
    "$reflex" do selectSection '{"section":"queue"}' >/dev/null
    shot queue
    if [[ $folder == large ]]; then
      "$reflex" do selectSection '{"section":"filament"}' >/dev/null
      "$reflex" do openSpool '{"id":1}' >/dev/null
      shot spool
    fi
  done
  delete_simulator "$device"
}

pictures phone "iPhone .* Pro Max$"
if [[ $folder == store ]]; then pictures pad "iPad Pro 13"; fi
