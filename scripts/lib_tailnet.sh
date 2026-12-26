# The source of the official library of Tailscale. The scripts for Apple and for Android use it.
commit=6e39932dde8ba75d13a79281cb0792d78e74e79f
work=$PWD/.artifacts/tailnet
source=$work/source

tailnet_source() {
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
  # Android forbids an app to read the list of networks. This module of Tailscale finds the address in a different way.
  # An app has no home folder, and the library does not read the variables of the process. Without a folder it stops the app.
  cat >"$source/layerbay_android.go" <<'GO'
package main

import "C"

import (
	"os"

	_ "tailscale.com/feature/androidbin"
)

//export layerbay_set_folder
func layerbay_set_folder(folder *C.char) {
	os.Setenv("TS_LOGS_DIR", C.GoString(folder))
}
GO
}
