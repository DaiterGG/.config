#!/usr/bin/env bash
set -euo pipefail

export DRI_PRIME=pci-0000_01_00_0
export LIBGL_ALWAYS_SOFTWARE=1
export GALLIUM_DRIVER=llvmpipe

window_address=""
working_directory=""

for arg in "$@"; do
  case "$arg" in
    --working-directory=*)
      working_directory=${arg#*=}
      ;;
  esac
done

if [[ $working_directory == file://* ]]; then
  working_directory=${working_directory#file://}
elif [[ $working_directory == /* ]]; then
  working_directory=$working_directory
fi

working_directory=$(python3 - "$working_directory" <<'PY'
import sys
from urllib.parse import unquote

print(unquote(sys.argv[1]))
PY
)

if [[ -n $working_directory && -d $working_directory ]]; then
  ghostty +new-tab --gtk-single-instance=true \
    -e bash -c 'cd -- "$1" && exec bash' bash "$working_directory"
else
  ghostty +new-tab --gtk-single-instance=true
fi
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
