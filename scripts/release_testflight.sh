#!/bin/bash
# Make the iPhone and iPad app, with the watch app in it, or the Mac app or the Apple TV app for TestFlight. See docs/release.md.
# Usage: [PLATFORM=mac|tv] release_testflight.sh archive|export|verify|upload|all
# The team and the key come from the environment. They are not in the repository.
set +x
set -Eeuo pipefail
trap 'echo "Failed at line $LINENO" >&2' ERR
cd "$(dirname "$0")/.."
: "${APPLE_TEAM_ID:?Set the identifier of the Apple team.}"
: "${ASC_KEY_ID:?Set the identifier of the App Store Connect key.}"
: "${ASC_ISSUER_ID:?Set the issuer of the App Store Connect key.}"
: "${ASC_PRIVATE_KEY_PATH:?Set the path of the App Store Connect key file.}"
[[ -r $ASC_PRIVATE_KEY_PATH ]] || { echo "The key file is not readable" >&2; exit 1; }

platform=${PLATFORM:-ios}
out=$PWD/.artifacts/$platform
archive=$out/Layerbay.xcarchive
scheme=Layerbay
[[ $platform != tv ]] || scheme=LayerbayTV
case $platform in
  ios) destination='generic/platform=iOS' package=$out/export/Layerbay.ipa ;;
  mac) destination='generic/platform=macOS' package=$out/export/Layerbay.pkg ;;
  tv) destination='generic/platform=tvOS' package=$out/export/LayerbayTVApp.ipa ;;
  *) echo "The platform is ios, mac or tv" >&2; exit 2 ;;
esac
identifier=dev.proteinunit.layerbay

clean_tree() {
  [[ -z $(git status --porcelain) ]] || { echo "Commit the changes first" >&2; exit 1; }
}

xcode() {
  xcodebuild "$@" -allowProvisioningUpdates -authenticationKeyPath "$ASC_PRIVATE_KEY_PATH" \
    -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID"
}

# A small download is more important here than speed. The settings of the project do not reach the package,
# so the command has the optimization level.
make_archive() {
  clean_tree
  local number=${BUILD_NUMBER:-$(git rev-list --count HEAD)}
  # The Apple TV app has no Tailscale inside.
  [[ $platform == tv ]] || mise run tailnet
  mise run project
  /bin/rm -rf "$archive" "$out/export"
  mkdir -p "$out"
  xcode archive -workspace Apps/Layerbay.xcworkspace -scheme "$scheme" -configuration Release \
    -destination "$destination" -derivedDataPath "Apps/DerivedData/Release-$platform" -archivePath "$archive" \
    -skipPackagePluginValidation -skipMacroValidation \
    SWIFT_OPTIMIZATION_LEVEL=-Osize \
    CODE_SIGN_STYLE=Automatic "DEVELOPMENT_TEAM=$APPLE_TEAM_ID" "CURRENT_PROJECT_VERSION=$number"
  git rev-parse HEAD >"$out/commit.txt"
}

# Apple signs the build with a certificate in its cloud.
# A local distribution certificate in a different keychain stops the export, so hide it until the end.
export_archive() ( # DESTINATION FOLDER
  [[ $(cat "$out/commit.txt") == "$(git rev-parse HEAD)" ]] || { echo "Archive this commit first" >&2; exit 1; }
  options=$out/ExportOptions-$1.plist
  /bin/rm -f "$options"
  plutil -create xml1 "$options"
  plutil -insert method -string app-store-connect "$options"
  plutil -insert destination -string "$1" "$options"
  plutil -insert signingStyle -string automatic "$options"
  plutil -insert teamID -string "$APPLE_TEAM_ID" "$options"
  plutil -insert manageAppVersionAndBuildNumber -bool false "$options"
  saved=()
  while IFS= read -r line; do
    line=${line#*\"}
    saved+=("${line%\"*}")
  done < <(security list-keychains -d user)
  trap 'security list-keychains -d user -s "${saved[@]}"' EXIT
  security list-keychains -d user -s "$HOME/Library/Keychains/login.keychain-db"
  xcode -exportArchive -archivePath "$archive" -exportOptionsPlist "$options" -exportPath "$2"
)

verify() (
  work=$(mktemp -d)
  trap '/bin/rm -rf "$work"' EXIT
  items=(".:" "PlugIns/LayerbayShare.appex:.share" "PlugIns/LayerbayWidgets.appex:.widgets")
  [[ $platform == ios ]] && items+=("PlugIns/LayerbayNotice.appex:.notice")
  if [[ $platform == mac ]]; then
    pkgutil --check-signature "$package" >/dev/null
    pkgutil --expand-full "$package" "$work/package"
    app=$(find "$work/package" -type d -name Layerbay.app | head -1)
    contents=Contents/ program=$app/Contents/MacOS/Layerbay
  else
    ditto -x -k "$package" "$work"
    contents=''
    if [[ $platform == tv ]]; then
      app=$work/Payload/LayerbayTVApp.app program=$app/LayerbayTVApp
      items=(".:")
    else
      app=$work/Payload/Layerbay.app program=$app/Layerbay
      items+=("Watch/LayerbayWatchApp.app:.watch")
    fi
  fi
  for item in "${items[@]}"; do
    bundle=$app
    [[ ${item%%:*} == . ]] || bundle=$app/$contents${item%%:*}
    codesign --verify --deep --strict "$bundle"
    [[ $(plutil -extract CFBundleIdentifier raw "$bundle/${contents}Info.plist") == "$identifier${item#*:}" ]]
    [[ $(plutil -extract CFBundleVersion raw "$bundle/${contents}Info.plist") == \
      "$(plutil -extract CFBundleVersion raw "$app/${contents}Info.plist")" ]]
  done
  # The app and its extensions must have the same keychain group, or an extension finds no session.
  if [[ $platform != tv ]]; then
    # The first item is the app itself.
    for item in "${items[@]}"; do
      # The watch has its own session.
      [[ ${item%%:*} == Watch/* ]] && continue
      bundle="$app/${contents}${item%%:*}"
      [[ ${item%%:*} == . ]] && bundle=$app
      codesign -d --entitlements - --xml "$bundle" >"$work/entitlements.plist" 2>/dev/null
      grep -q "<string>$APPLE_TEAM_ID.$identifier.shared</string>" "$work/entitlements.plist"
      [[ $(plutil -extract SessionKeychainGroup raw "$bundle/${contents}Info.plist") == "$APPLE_TEAM_ID.$identifier.shared" ]]
    done
  fi
  if [[ $platform == tv ]]; then
    # App Store Connect refuses an app without these pictures.
    for key in CFBundleIcons.CFBundlePrimaryIcon TVTopShelfImage.TVTopShelfPrimaryImageWide; do
      plutil -extract "$key" raw "$app/Info.plist" >/dev/null || { echo "The build has no $key" >&2; exit 1; }
    done
  fi
  # A release has no symbols, but the names of the types and the texts stay in the file.
  # The code of the app is in the framework. The Tailscale library is in the app itself.
  local programs=("$program") kit=$app/${contents}Frameworks/LayerbayKit.framework
  if [[ $platform != tv ]]; then
    [[ $platform == mac ]] && kit+=/Versions/A
    [[ -f $kit/LayerbayKit ]] || { echo "The build has no LayerbayKit" >&2; exit 1; }
    programs+=("$kit/LayerbayKit")
  fi
  strings -a "${programs[@]}" >"$work/texts.txt"
  if grep -q IntrospectionServer "$work/texts.txt"; then
    echo "The build contains the introspection server" >&2
    exit 1
  fi
  [[ $platform == tv ]] || grep -q 'controlplane\.tailscale\.com' "$work/texts.txt" || { echo "The build has no Tailscale" >&2; exit 1; }
  echo "Correct: version $(plutil -extract CFBundleShortVersionString raw "$app/${contents}Info.plist")," \
    "build $(plutil -extract CFBundleVersion raw "$app/${contents}Info.plist"), $(stat -f %z "$package") bytes"
)

# Do not join the steps with `&&`: Bash then ignores an error inside a step.
case "${1:-}" in
  archive) make_archive ;;
  export) export_archive export "$out/export" ;;
  verify) verify ;;
  upload)
    clean_tree
    verify
    export_archive upload "$out/upload"
    ;;
  all)
    make_archive
    export_archive export "$out/export"
    verify
    export_archive upload "$out/upload"
    ;;
  *)
    echo "Usage: $0 archive|export|verify|upload|all" >&2
    exit 2
    ;;
esac
