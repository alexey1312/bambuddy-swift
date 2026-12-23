#!/bin/bash
# Build the Android app. The result is .artifacts/android/*.apk. See docs/android.md.
set -euo pipefail
cd "$(dirname "$0")/.."
export BAMBUDDY_ANDROID=1
# Skip has its own versions of the packages. An Apple build does not use this file.
cp -f Android/Package.resolved Package.resolved
# Without --module, Skip makes the app and not only the libraries.
skip export --project . --android --no-ios --no-export-project --"${1:-debug}" \
  --dir .artifacts/android ${ARCHS:+--arch ${ARCHS// / --arch }}
find .artifacts/android -name "*.apk" | grep -q . || { echo "There is no APK"; exit 1; }
ls -l .artifacts/android
