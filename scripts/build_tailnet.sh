#!/bin/bash
# Make .artifacts/Tailnet.xcframework from the official library of Tailscale. It needs Go. See docs/tailnet.md.
set -Eeuo pipefail
cd "$(dirname "$0")/.."
commit=6e39932dde8ba75d13a79281cb0792d78e74e79f
root=$PWD
work=$root/.artifacts/tailnet
source=$work/source
mkdir -p "$work"
if [[ $(git -C "$source" rev-parse HEAD 2>/dev/null || true) != "$commit" ]]; then
  /bin/rm -rf "$source"
  git init -q "$source"
  git -C "$source" fetch -q --depth 1 https://github.com/tailscale/libtailscale.git "$commit"
  git -C "$source" checkout -q FETCH_HEAD
fi
# The library sends its logs to Tailscale without this file.
cat >"$source/layerbay.go" <<'GO'
package main

import "tailscale.com/envknob"

func init() { envknob.SetNoLogsNoSupport() }
GO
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
