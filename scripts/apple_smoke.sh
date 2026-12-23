#!/bin/bash
# Start the built apps in simulators, start the demo through the introspection and take pictures.
# It makes its own simulators and deletes them. Usage: apple_smoke.sh [phone|pad|tv|watch]...
set -euo pipefail
cd "$(dirname "$0")/.."
out=.artifacts/apple/screens
mkdir -p "$out"
swift build --product reflex
reflex=.build/debug/reflex
products=Apps/DerivedData

run() { # NAME TYPE RUNTIME APP BUNDLE PORT
  local type runtime device
  type=$(xcrun simctl list devicetypes -j | python3 scripts/pick_simulator.py type "$2")
  runtime=$(xcrun simctl list runtimes -j | python3 scripts/pick_simulator.py runtime "$3")
  device=$(xcrun simctl create "layerbay-$1" "$type" "$runtime")
  # shellcheck disable=SC2064 # the device must have its value now
  trap "xcrun simctl shutdown $device 2>/dev/null; xcrun simctl delete $device" RETURN
  xcrun simctl bootstatus "$device" -b >/dev/null
  xcrun simctl install "$device" "$4"
  export REFLEX_PORT=$6
  SIMCTL_CHILD_REFLEX_PORT=$6 xcrun simctl launch "$device" "$5"
  for _ in $(seq 1 60); do "$reflex" ls >/dev/null 2>&1 && break; sleep 1; done
  sleep 4
  shot() { sleep 3; xcrun simctl io "$device" screenshot "$out/$1.png" >/dev/null 2>&1; }
  shot "$1-1-connection"
  "$reflex" do startDemo >/dev/null
  sleep 3
  shot "$1-2-printers"
  "$reflex" do openPrinter '{"id":1}' >/dev/null
  shot "$1-3-printer"
  if [[ $1 == phone || $1 == pad ]]; then
    "$reflex" do closePrinter >/dev/null
    for section in queue archive filament; do
      "$reflex" do selectSection "{\"section\":\"$section\"}" >/dev/null
      shot "$1-4-$section"
    done
    xcrun simctl ui "$device" appearance dark
    xcrun simctl ui "$device" content_size accessibility-extra-large
    "$reflex" do selectSection '{"section":"printers"}' >/dev/null
    shot "$1-5-dark-large"
  fi
  echo "$1 is complete"
}

ios=$products/iOS/Build/Products/Debug-iphonesimulator/Layerbay.app
app=dev.proteinunit.layerbay
for name in "${@:-phone}"; do
  case $name in
  phone) run phone "iPhone .* Pro$" iOS "$ios" $app 9191 ;;
  pad) run pad "iPad Pro 11" iOS "$ios" $app 9192 ;;
  tv) run tv "Apple TV 4K" tvOS $products/tvOS/Build/Products/Debug-appletvsimulator/LayerbayTVApp.app $app.tv 9193 ;;
  watch) run watch "Apple Watch Series.*46mm" watchOS $products/watchOS/Build/Products/Debug-watchsimulator/LayerbayWatchApp.app $app.watch 9194 ;;
  esac
done
