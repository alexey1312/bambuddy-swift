#!/bin/bash
# Go through the Apple TV app with the remote in a simulator. The result goes to .artifacts/apple/remote.txt.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib_simulator.sh
out=.artifacts/apple
mkdir -p "$out"
make_simulator remote "Apple TV 4K" tvOS
trap 'delete_simulator "$device"' EXIT
rm -rf "$out/remote.xcresult"
status=0
xcodebuild test -workspace Apps/Layerbay.xcworkspace -scheme LayerbayTVRemote -destination "id=$device" \
  -derivedDataPath Apps/DerivedData/tvOS -resultBundlePath "$out/remote.xcresult" \
  -skipPackagePluginValidation -skipMacroValidation CODE_SIGNING_ALLOWED=NO >"$out/remote.log" 2>&1 || status=$?
grep -E "^REMOTE|: error: |Test Case .*(passed|failed)" "$out/remote.log" | tee "$out/remote.txt" || true
xcrun xcresulttool export attachments --path "$out/remote.xcresult" --output-path "$out/remote-pictures" || true
exit $status
