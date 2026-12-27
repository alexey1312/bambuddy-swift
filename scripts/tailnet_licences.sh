#!/bin/bash
# Write docs/licences-tailscale.md: the licence of each module in the Tailscale library.
set -Eeuo pipefail
cd "$(dirname "$0")/.."
output=$PWD/docs/licences-tailscale.md
cd .artifacts/tailnet/source
{
  printf '# Licences of the Tailscale library\n\nThe iPhone, iPad and Mac app and the Android app contain these modules.\n'
  printf '\n## libtailscale\n\n```text\n%s\n```\n' "$(<LICENSE)"
  for system in ios android; do
    GOOS=$system GOARCH=arm64 CGO_ENABLED=1 go list -deps \
      -f '{{with .Module}}{{if not .Main}}{{.Path}} {{.Version}} {{.Dir}}{{end}}{{end}}' .
  done | sort -u | while read -r path version folder; do
    printf '\n## %s %s\n' "$path" "$version"
    found=
    for file in "$folder"/{LICENSE,LICENCE,COPYING,NOTICE,PATENTS}*; do
      [[ -f $file ]] || continue
      found=1
      printf '\n```text\n%s\n```\n' "$(<"$file")"
    done
    [[ -n $found ]] || { echo "No licence: $path" >&2; exit 1; }
  done
} >"$output"
