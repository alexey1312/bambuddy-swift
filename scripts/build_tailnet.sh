#!/bin/bash
# Make .artifacts/Tailnet.xcframework from the official library of Tailscale. It needs Go. See docs/tailnet.md.
set -Eeuo pipefail
cd "$(dirname "$0")/.."
source scripts/lib_tailnet.sh
root=$PWD
tailnet_source
export GOTOOLCHAIN=local CGO_ENABLED=1 GOARCH=arm64

library() { # NAME SDK GOOS TARGET
  mkdir -p "$work/$1"
  local flags
  flags="-target $4 -isysroot $(xcrun --sdk "$2" --show-sdk-path)"
  (cd "$source" && GOOS=$3 CC="$(xcrun --sdk "$2" --find clang)" CGO_CFLAGS="$flags" CGO_LDFLAGS="$flags" \
    go build -trimpath -ldflags "-s -w" -buildmode=c-archive -o "$work/$1/libtailscale.a")
}

library phone iphoneos ios arm64-apple-ios18.0
library simulator iphonesimulator ios arm64-apple-ios18.0-simulator
library mac macosx darwin arm64-apple-macos15.0
mkdir -p "$work/headers/CTailscale"
/bin/cp "$source/tailscale.h" "$work/headers/CTailscale/"
printf 'module CTailscale {\n  header "tailscale.h"\n  export *\n}\n' >"$work/headers/CTailscale/module.modulemap"
/bin/rm -rf "$root/.artifacts/Tailnet.xcframework"
arguments=()
for name in phone simulator mac; do
  arguments+=(-library "$work/$name/libtailscale.a" -headers "$work/headers")
done
xcodebuild -create-xcframework "${arguments[@]}" -output "$root/.artifacts/Tailnet.xcframework"
