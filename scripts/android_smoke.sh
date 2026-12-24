#!/bin/bash
# Install the app on the running emulator, start the demo and take pictures of each section.
set -euo pipefail
cd "$(dirname "$0")/.."
out=.artifacts/android/screens
app=dev.proteinunit.layerbay
mkdir -p "$out"
# The size of a usual phone, on each emulator.
trap 'adb shell wm size reset; adb shell wm density reset' EXIT
phone() { adb shell wm size 1080x2400 && adb shell wm density 420; }
phone
apk=$(find .artifacts/android -name '*.apk' | head -1)
adb install -r "$apk"
adb logcat -c
adb shell am start -W -n "$app/layerbay.ui.MainActivity"

# Wait for a text on the screen and tap it.
tap() {
  for _ in $(seq 1 15); do
    adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true
    if point=$(adb shell cat /sdcard/ui.xml | python3 scripts/find_text.py "$1"); then
      # shellcheck disable=SC2086 # the point has two numbers
      adb shell input tap $point
      return 0
    fi
    sleep 1
  done
  echo "No \"$1\" on the screen"
  adb exec-out screencap -p >"$out/failure.png"
  adb logcat -d >"$out/logcat.txt"
  return 1
}

shot() {
  sleep 3
  adb exec-out screencap -p >"$out/$1.png"
}

shot 1-connection
tap "Skip"
tap "Try the demo"
shot 2-printers
tap "Office"
shot 3-printer
# A foldable phone changes the size of the window. The layout must follow it, and the page stays open.
adb shell wm size 2208x1768
sleep 3
shot 3-printer-open-phone
adb shell uiautomator dump /sdcard/ui.xml >/dev/null
adb shell cat /sdcard/ui.xml | python3 scripts/find_text.py "Workshop" || { echo "No list next to the printer"; exit 1; }
phone
sleep 3
shot 3-printer-closed-phone
adb shell uiautomator dump /sdcard/ui.xml >/dev/null
if adb shell cat /sdcard/ui.xml | python3 scripts/find_text.py "Workshop"; then
  echo "The layout stays wide"
  exit 1
fi
adb shell input keyevent BACK
for section in Queue Models History Filament; do
  tap "$section"
  shot "4-$section"
done
adb shell cmd uimode night yes
shot 5-dark
adb logcat -d >"$out/logcat.txt"
adb shell pidof "$app"
if grep -q "FATAL EXCEPTION" "$out/logcat.txt"; then
  echo "The app stopped"
  exit 1
fi
