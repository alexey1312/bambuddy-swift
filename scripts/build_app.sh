#!/bin/bash
# Build one scheme without a signature. Usage: build_app.sh SCHEME DESTINATION [CONFIGURATION]
# A Debug build uses the compilation cache. BUILD_CACHE=0 turns it off. See docs/build-cache.md.
set -euo pipefail
cd "$(dirname "$0")/.."
# Each platform has its own folder, so two builds can run at the same time.
platform=$(sed -E 's/.*platform=([A-Za-z]+).*/\1/' <<<"$2")
configuration=${3:-Debug}
derived=Apps/DerivedData/$platform
cache=$derived/CompilationCache.noindex

# A new worktree starts with a copy of the cache of the main checkout. On APFS, the copy uses no space at first.
copy_cache() {
  local main source part
  main=$(git worktree list --porcelain | sed -n '1s/^worktree //p')
  source=$main/$cache
  # Xcode also makes the cache folder when the cache is off. Only the folder "builtin" has the results of the compiler.
  [[ -d $source/builtin && ! -e $cache/builtin ]] || return 0
  # A build in the main checkout writes to its cache. A copy at that time can be damaged.
  if [[ -n $(lsof -t +D "$source" 2>/dev/null || true) ]]; then
    echo "The main checkout builds now: this build starts with an empty cache." >&2
    return 0
  fi
  mkdir -p "$derived"
  part=$cache.$$
  if cp -Rc "$source" "$part" 2>/dev/null; then
    rm -rf "$cache"
    mv "$part" "$cache"
  else
    rm -rf "$part"
  fi
}

options=()
if [[ $configuration == Debug && -z ${CI:-} && ${BUILD_CACHE:-1} != 0 ]]; then
  copy_cache
  options=(-xcconfig Apps/Cache.xcconfig "COMPILATION_CACHE_CAS_PATH=$PWD/$cache")
fi

xcodebuild -workspace Apps/Layerbay.xcworkspace -scheme "$1" -destination "$2" \
  -configuration "$configuration" -derivedDataPath "$derived" ${options[@]+"${options[@]}"} \
  -skipPackagePluginValidation -skipMacroValidation CODE_SIGNING_ALLOWED=NO \
  build 2>&1 | xcsift
