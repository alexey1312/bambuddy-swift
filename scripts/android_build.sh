#!/bin/bash
# Build the Android app. The result is .artifacts/android/*.apk. See docs/android.md.
set -euo pipefail
cd "$(dirname "$0")/.."
export BAMBUDDY_ANDROID=1
# Skip has its own versions of the packages. An Apple build does not use this file.
cp -f Android/Package.resolved Package.resolved
skip export --project . --module LayerbayUI --android --no-ios --no-export-project --"${1:-debug}" \
  --dir .artifacts/android
ls -l .artifacts/android
