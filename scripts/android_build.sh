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
  # Gradle makes the debug key only for a debug build. The key has no secret: release_android.sh signs the app again.
  debug=$HOME/.android/debug.keystore
  if [[ ! -f $debug ]]; then
    mkdir -p "$HOME/.android"
    keytool -genkeypair -keystore "$debug" -storepass android -keypass android -alias androiddebugkey \
      -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US"
  fi
fi
# Without --module, Skip makes the app and not only the libraries.
skip export --project . --android --no-ios --no-export-project --"$mode" \
  --dir .artifacts/android ${ARCHS:+--arch ${ARCHS// / --arch }}
find .artifacts/android -name "*.apk" | grep -q . || { echo "There is no APK"; exit 1; }
ls -l .artifacts/android
