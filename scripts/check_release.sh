#!/bin/bash
# A Release build must have no introspection server. The Debug build shows that the check can find it.
set -euo pipefail
cd "$(dirname "$0")/.."
count() {
  nm "$1" | swift demangle | grep -c 'ReflexServer\.IntrospectionServer' || true
}
swift build --product reflex
swift build -c release --product reflex
debug=$(count .build/debug/reflex)
release=$(count .build/release/reflex)
echo "Symbols of the introspection server: Debug $debug, Release $release"
[[ $debug -gt 0 && $release -eq 0 ]]
