#!/bin/bash
# Run the accessibility audit of Apple on an iPhone simulator. The findings go to .artifacts/apple/audit.txt.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib_simulator.sh
out=.artifacts/apple
mkdir -p "$out"
make_simulator audit "iPhone .* Pro$" iOS
trap 'delete_simulator "$device"' EXIT
rm -rf .artifacts/apple/audit.xcresult
status=0
xcodebuild test -workspace Apps/Layerbay.xcworkspace -scheme LayerbayAudit -destination "id=$device" \
  -derivedDataPath Apps/DerivedData/iOS -resultBundlePath "$out/audit.xcresult" \
  -skipPackagePluginValidation -skipMacroValidation CODE_SIGNING_ALLOWED=NO >"$out/audit.log" 2>&1 || status=$?
grep -E "^AUDIT|: error: |Test Case .*(passed|failed)" "$out/audit.log" >"$out/audit.txt" || true
xcrun xcresulttool export attachments --path "$out/audit.xcresult" --output-path "$out/audit-pictures" || true
grep -c "^AUDIT|" "$out/audit.txt" || true
exit $status
