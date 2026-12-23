#!/bin/bash
# Build one scheme without a signature. Usage: build_app.sh SCHEME DESTINATION [CONFIGURATION]
set -euo pipefail
cd "$(dirname "$0")/.."
xcodebuild -workspace Apps/Layerbay.xcworkspace -scheme "$1" -destination "$2" \
  -configuration "${3:-Debug}" -derivedDataPath Apps/DerivedData \
  -skipPackagePluginValidation -skipMacroValidation CODE_SIGNING_ALLOWED=NO \
  build 2>&1 | xcsift
