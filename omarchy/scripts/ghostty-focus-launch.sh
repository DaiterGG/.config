#!/usr/bin/env bash
set -euo pipefail

window_address=""
ghostty +new-tab --gtk-single-instance=true "$@"
sleep 0.2

window_address=$(hyprctl -j clients | jq -r '
  [.[] | select(
    [(.class // ""), (.initialClass // "")]
    | map(ascii_downcase)
    | any(. == "com.mitchellh.ghostty" or . == "ghostty" or . == "org.omarchy.terminal")
  ) | .address][0] // empty
')

if [[ -n $window_address ]]; then
  hyprctl dispatch "hl.dsp.focus({ window = \"address:$window_address\" })" >/dev/null ||
    hyprctl dispatch "focuswindow address:$window_address" >/dev/null
fi
