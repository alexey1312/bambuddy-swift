#!/bin/bash
# Start the built apps in simulators, start the demo through the introspection and take pictures.
# It makes its own simulators and deletes them. Usage: apple_smoke.sh [phone|pad|tv|watch]...
set -Eeuo pipefail
cd "$(dirname "$0")/.."
out=.artifacts/apple/screens
mkdir -p "$out"
swift build --product reflex
# An app in the background does not answer. A command then stops after a minute with an error.
reflex() { perl -e 'alarm 60; exec @ARGV' .build/debug/reflex "$@"; }
products=Apps/DerivedData

# With --terminate-running-process, tvOS often puts the new process behind the home screen.
restart() { # DEVICE BUNDLE PORT ARGUMENT...
  xcrun simctl terminate "$1" "$2" 2>/dev/null || true
  sleep 3
  SIMCTL_CHILD_REFLEX_PORT=$3 xcrun simctl launch "$1" "$2" "${@:4}"
}

run() { # NAME TYPE RUNTIME APP BUNDLE PORT
  local type runtime device
  read -r type runtime < <(xcrun simctl list runtimes -j | python3 scripts/pick_simulator.py "$3" "$2")
  echo "$1: $type, $runtime"
  device=$(xcrun simctl create "layerbay-$1" "$type" "$runtime")
  # shellcheck disable=SC2064 # the device must have its value now
  trap "xcrun simctl shutdown $device 2>/dev/null; xcrun simctl delete $device" RETURN
  xcrun simctl bootstatus "$device" -b >/dev/null
  xcrun simctl install "$device" "$4"
  export REFLEX_PORT=$6
  SIMCTL_CHILD_REFLEX_PORT=$6 xcrun simctl launch "$device" "$5"
  if [[ $1 == tv ]]; then
    # The first seconds of the app: a wrong screen must not flash.
    for frame in $(seq 10 25); do xcrun simctl io "$device" screenshot "$out/$1-0-start-$frame.png" >/dev/null 2>&1; done
  fi
  for _ in $(seq 1 60); do reflex ls >/dev/null 2>&1 && break; sleep 1; done
  sleep 4
  shot() { sleep 3; xcrun simctl io "$device" screenshot "$out/$1.png" >/dev/null 2>&1; }
  shot "$1-1-connection"
  # The tour of the first start has no screen on the TV, but its actions hide the actions of the connection.
  if [[ $1 == tv ]]; then reflex do close >/dev/null; fi
  if [[ $1 == tv ]] && reflex do showForm '{"isOpen":true}' >/dev/null 2>&1; then
    shot "$1-1-form"
    reflex do showForm '{"isOpen":false}' >/dev/null
  fi
  local video=""
  if [[ $1 == phone ]]; then
    xcrun simctl io "$device" recordVideo --codec h264 --force "$out/phone.mp4" 2>/dev/null &
    video=$!
    sleep 5
  fi
  reflex do startDemo >/dev/null
  sleep 3
  shot "$1-2-printers"
  # A wide screen opens the first printer without a command.
  if [[ $(reflex ls) != *'"from" : "printer"'* ]]; then
    reflex do openPrinter '{"id":1}' >/dev/null
  fi
  shot "$1-3-printer"
  if [[ -n $video ]]; then
    sleep 3
    reflex do pause >/dev/null
    sleep 4
    kill -INT "$video"
    wait "$video" || true
  fi
  if [[ $1 == phone || $1 == pad ]]; then
    for section in queue models history filament; do
      reflex do selectSection "{\"section\":\"$section\"}" >/dev/null
      shot "$1-4-$section"
    done
    reflex do selectSection '{"section":"models"}' >/dev/null
    reflex do selectModelsPage '{"page":"makerWorld"}' >/dev/null
    save_model
    shot "$1-4-model"
    reflex do save >/dev/null
    shot "$1-4-saved"
    reflex do close >/dev/null
    sleep 1
    xcrun simctl ui "$device" appearance dark
    xcrun simctl ui "$device" content_size accessibility-extra-large
    reflex do selectSection '{"section":"printers"}' >/dev/null
    shot "$1-5-dark-large"
    # The demo opens again after a new start, now in Russian.
    xcrun simctl ui "$device" appearance light
    xcrun simctl ui "$device" content_size large
    restart "$device" "$5" "$6" -AppleLanguages '(ru)' -AppleLocale ru_RU
    sleep 6
    shot "$1-6-russian"
  fi
  if [[ $1 == tv ]]; then
    # A phone makes the import. The TV shows the last ones.
    reflex do closePrinter >/dev/null
    reflex do selectSection '{"section":"models"}' >/dev/null
    reflex do selectModelsPage '{"page":"makerWorld"}' >/dev/null
    save_model
    reflex do save >/dev/null
    sleep 2
    reflex do close >/dev/null
    reflex do selectSection '{"section":"printers"}' >/dev/null
    shot "$1-4-saved"
    reflex do openSettings >/dev/null
    shot "$1-5-settings"
    reflex do closeSettings >/dev/null
    for language in ru kk; do
      restart "$device" "$5" "$6" -AppleLanguages "($language)" -AppleLocale "${language}_KZ"
      sleep 6
      # A build without a signature keeps no session, so each start shows the connection screen.
      shot "$1-6-$language-connection"
      reflex do startDemo >/dev/null
      sleep 2
      shot "$1-6-$language-printers"
      reflex do openPrinter '{"id":1}' >/dev/null
      shot "$1-6-$language-printer"
      reflex do closePrinter >/dev/null
      reflex do openSettings >/dev/null
      shot "$1-6-$language-settings"
    done
  fi
  echo "$1 is complete"
}

save_model() { # Opens the card of the example of the demo
  sleep 1
  reflex do save >/dev/null
  sleep 2
}

ios=$products/iOS/Build/Products/Debug-iphonesimulator/Layerbay.app
app=dev.proteinunit.layerbay
report() { # The reason when an app stops
  mkdir -p .artifacts/apple/crashes
  sleep 5
  cp -f ~/Library/Logs/DiagnosticReports/Layerbay*.ips .artifacts/apple/crashes/ 2>/dev/null || true
}
trap report ERR
for name in "${@:-phone}"; do
  case $name in
  phone) run phone "iPhone .* Pro$" iOS "$ios" $app 9191 ;;
  pad) run pad "iPad Pro 11" iOS "$ios" $app 9192 ;;
  tv) run tv "Apple TV 4K" tvOS $products/tvOS/Build/Products/Debug-appletvsimulator/LayerbayTVApp.app $app 9193 ;;
  watch) run watch "Apple Watch Series.*46mm" watchOS $products/watchOS/Build/Products/Debug-watchsimulator/LayerbayWatchApp.app $app.watch 9194 ;;
  esac
done
