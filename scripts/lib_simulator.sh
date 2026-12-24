# Functions for the scripts that make their own simulator. Use: source scripts/lib_simulator.sh

make_simulator() { # NAME TYPE RUNTIME -> the variable "device"
  local type runtime
  read -r type runtime < <(xcrun simctl list runtimes -j | python3 scripts/pick_simulator.py "$3" "$2")
  echo "$1: $type, $runtime"
  device=$(xcrun simctl create "layerbay-$1" "$type" "$runtime")
  xcrun simctl bootstatus "$device" -b >/dev/null
}

delete_simulator() { # DEVICE
  xcrun simctl shutdown "$1" 2>/dev/null || true
  xcrun simctl delete "$1"
}
