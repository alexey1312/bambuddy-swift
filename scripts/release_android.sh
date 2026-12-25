#!/bin/bash
# Sign the Android app with the key of the owner and publish it in a GitHub release. See docs/android.md.
# Usage: release_android.sh key|sign RUN|publish NOTES
#   key          make the key, one time
#   sign RUN     take the APK of a run of the workflow "Android" with the build "release", sign it and verify it
#   publish FILE make the GitHub release with the text of FILE
# The key stays on this computer and in the password store of the owner. GitHub never gets it.
set +x
set -Eeuo pipefail
trap 'echo "Failed at line $LINENO" >&2' ERR
cd "$(dirname "$0")/.."
folder=${LAYERBAY_ANDROID_KEYS:-$HOME/.layerbay}
store=$folder/android-release.p12
password=$folder/android-release.password
out=$PWD/.artifacts/android-release
version=$(sed -n 's/^MARKETING_VERSION = //p' Skip.env)
code=$(git rev-list --count HEAD)
apk=$out/Layerbay-$version.apk
symbols=$out/Layerbay-$version-symbols.zip
sdk=${ANDROID_HOME:?Set the folder of the Android SDK.}
# The toolchain of Swift for Android has this tool. See docs/android.md.
strip=$HOME/Library/Developer/Toolchains/swift-$(cat .swift-version)-RELEASE.xctoolchain/usr/bin/llvm-objcopy
tools=$(find "$sdk/build-tools" -mindepth 1 -maxdepth 1 | sort -V | tail -1)

clean_tree() {
  [[ -z $(git status --porcelain) ]] || { echo "Commit the changes first" >&2; exit 1; }
}

case ${1:-} in
key)
  # Android accepts an update only with the same key. A second key would stop all updates.
  [[ ! -e $store && ! -e $password ]] || { echo "The key exists: $store" >&2; exit 1; }
  umask 077
  mkdir -p "$folder"
  openssl rand -hex 24 | tr -d '\n' >"$password"
  keytool -genkeypair -keystore "$store" -storetype PKCS12 -storepass:file "$password" -alias layerbay \
    -keyalg RSA -keysize 4096 -validity 12000 -dname "CN=Layerbay" 2>/dev/null
  keytool -list -keystore "$store" -storepass:file "$password" 2>/dev/null | grep fingerprint
  ;;
sign)
  clean_tree
  run=${2:?Give the number of the run.}
  [[ $(gh run view "$run" --json headSha -q .headSha) == $(git rev-parse HEAD) ]] ||
    { echo "The run has a different commit" >&2; exit 1; }
  rm -rf "$out"
  mkdir -p "$out/run"
  gh run download "$run" --name android --dir "$out/run"
  source=$(find "$out/run" -name '*-release*.apk')
  [[ -f $source ]] || { echo "The run has no release APK" >&2; exit 1; }
  # The libraries of Swift have symbols, which are two thirds of the app. A crash report needs them, a phone does not.
  unzip -q "$source" 'lib/*' -d "$out/run"
  (cd "$out/run" && zip -q -r "$symbols" lib)
  for library in "$out"/run/lib/*/*.so; do
    "$strip" --strip-unneeded "$library"
    [[ $(file "$library") == *", stripped"* ]] || { echo "$library has symbols" >&2; exit 1; }
  done
  (cd "$out/run" && zip -q -9 -r "$source" lib)
  "$tools/zipalign" -f -P 16 4 "$source" "$out/aligned.apk"
  "$tools/apksigner" sign --ks "$store" --ks-key-alias layerbay --ks-pass "file:$password" \
    --v4-signing-enabled false --out "$apk" "$out/aligned.apk"
  rm "$out/aligned.apk"
  # The certificate of the key, and not the one of a debug build.
  signer=$("$tools/apksigner" verify --print-certs "$apk" | sed -n 's/.*certificate SHA-256 digest: //p' | sort -u)
  own=$(keytool -exportcert -keystore "$store" -storepass:file "$password" -alias layerbay 2>/dev/null | shasum -a 256 | cut -d' ' -f1)
  [[ $signer == "$own" ]] || { echo "The signature is wrong" >&2; exit 1; }
  info=$("$tools/aapt2" dump badging "$apk")
  [[ $info == *"name='dev.proteinunit.layerbay' versionCode='$code' versionName='$version'"* ]] ||
    { echo "The version is wrong: ${info%%$'\n'*}" >&2; exit 1; }
  [[ $info != *application-debuggable* ]] || { echo "This is a debug build" >&2; exit 1; }
  (cd "$out" && shasum -a 256 "$(basename "$apk")" >"$(basename "$apk").sha256")
  echo "Correct: version $version, code $code, $(stat -f %z "$apk") bytes, certificate $signer"
  ;;
publish)
  clean_tree
  notes=${2:?Give the file with the text of the release.}
  [[ -f $apk && -f $apk.sha256 && -f $symbols ]] || { echo "Sign the app first" >&2; exit 1; }
  git fetch -q origin main
  git merge-base --is-ancestor HEAD origin/main || { echo "Push the commit first" >&2; exit 1; }
  gh release create "v$version" "$apk" "$apk.sha256" "$symbols" --target "$(git rev-parse HEAD)" \
    --title "Layerbay $version" --notes-file "$notes"
  ;;
*)
  sed -n '3,6p' "$0"
  exit 1
  ;;
esac
