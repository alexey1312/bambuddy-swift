# A time zone where it is seven in the evening now, so a picture never shows the middle of the night.
evening() {
  local shift=$((19 - 10#$(date -u +%H)))
  [[ $shift -gt 14 ]] && shift=$((shift - 24))
  # The names have the opposite sign.
  if [[ $shift -ge 0 ]]; then echo "Etc/GMT-$shift"; else echo "Etc/GMT+$((-shift))"; fi
}
