#!/bin/bash
# Make the library of Tailscale for the Android app. It needs Go and the NDK of Android. See docs/tailnet.md.
# ARCHS can name the processors, for example ARCHS=aarch64. The names are the ones of scripts/android_build.sh.
set -Eeuo pipefail
cd "$(dirname "$0")/.."
source scripts/lib_tailnet.sh
output=$PWD/Android/app/src/main/jniLibs
ndk=${ANDROID_NDK_HOME:-}
if [[ -z $ndk ]]; then
  ndk=$(find "${ANDROID_HOME:?Set the folder of the Android SDK.}/ndk" -mindepth 1 -maxdepth 1 | sort -V | tail -1)
fi
tools=$(find "$ndk/toolchains/llvm/prebuilt" -mindepth 1 -maxdepth 1 | head -1)/bin
[[ -x $tools/clang ]] || { echo "There is no NDK in $ndk" >&2; exit 1; }
tailnet_source
/bin/rm -rf "$output"
export GOTOOLCHAIN=local CGO_ENABLED=1 GOOS=android
for arch in ${ARCHS:-aarch64 x86_64}; do
  case $arch in
  aarch64) go=arm64 folder=arm64-v8a ;;
  x86_64) go=amd64 folder=x86_64 ;;
  *) echo "Unknown processor: $arch" >&2; exit 1 ;;
  esac
  mkdir -p "$output/$folder"
  # New phones have memory pages of 16 KB.
  (cd "$source" && GOARCH=$go CC="$tools/$arch-linux-android28-clang" go build -trimpath -buildmode=c-shared \
    -ldflags "-s -w -extldflags '-Wl,-z,max-page-size=16384 -Wl,-soname,libtailnet.so'" \
    -o "$output/$folder/libtailnet.so" .)
  /bin/rm -f "$output/$folder/libtailnet.h"
done
ls -l "$output"/*
