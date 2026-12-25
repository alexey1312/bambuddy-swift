#!/bin/bash
# Build the Android app. The result is .artifacts/android/*.apk. See docs/android.md.
set -euo pipefail
cd "$(dirname "$0")/.."
export BAMBUDDY_ANDROID=1
# Skip has its own versions of the packages. An Apple build does not use this file.
cp -f Android/Package.resolved Package.resolved
mode=${1:-debug}
if [[ $mode == release ]]; then
  # Android installs an update only when this number grows.
  [[ $(git rev-parse --is-shallow-repository) == false ]] || { echo "The build needs the full history"; exit 1; }
  cp Skip.env "${TMPDIR:-/tmp}/Skip.env.saved"
  trap 'cp "${TMPDIR:-/tmp}/Skip.env.saved" Skip.env' EXIT
  sed -i.old "s/^CURRENT_PROJECT_VERSION = .*/CURRENT_PROJECT_VERSION = $(git rev-list --count HEAD)/" Skip.env
  rm -f Skip.env.old
fi
# Without --module, Skip makes the app and not only the libraries.
skip export --project . --android --no-ios --no-export-project --"$mode" \
  --dir .artifacts/android ${ARCHS:+--arch ${ARCHS// / --arch }}
find .artifacts/android -name "*.apk" | grep -q . || { echo "There is no APK"; exit 1; }
if [[ $mode == release ]]; then
  # The app has no symbols. Without this file nobody can read a crash report of this build.
  symbols=$(find . -type d -path '*/merged_native_libs/release/*' -name lib 2>/dev/null | head -1)
  [[ -n $symbols ]] || { echo "There are no libraries with symbols"; exit 1; }
  (cd "$symbols" && zip -q -r - .) >.artifacts/android/symbols.zip
fi
ls -l .artifacts/android
