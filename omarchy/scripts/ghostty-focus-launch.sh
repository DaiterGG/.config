#!/usr/bin/env bash
set -euo pipefail

export DRI_PRIME=pci-0000_01_00_0

window_address=""
working_directory=""
ghostty_args=()

while (($#)); do
  case "$1" in
    --working-directory=*|--dir=*)
      working_directory=${1#*=}
      shift
      ;;
    --working-directory|--dir)
      working_directory=${2:?$1 requires a path}
      shift 2
      ;;
    --class=*|--app-id=*)
      shift
      ;;
    --class|--app-id)
      shift 2
      ;;
    -e|--)
      ghostty_args+=("$@")
      break
      ;;
    *)
      ghostty_args+=("$1")
      shift
      ;;
  esac
done

if [[ $working_directory == file://* ]]; then
  working_directory=${working_directory#file://}
elif [[ $working_directory == /* ]]; then
  working_directory=$working_directory
fi

if [[ -n $working_directory ]]; then
  working_directory=$(python3 - "$working_directory" <<'PY'
import sys
from urllib.parse import unquote

print(unquote(sys.argv[1]))
PY
  )

  if [[ -d $working_directory ]]; then
    command_index=-1
    for i in "${!ghostty_args[@]}"; do
      if [[ ${ghostty_args[i]} == -e || ${ghostty_args[i]} == -- ]]; then
        command_index=$i
        break
      fi
    done

    if ((command_index >= 0)); then
      command_args=("${ghostty_args[@]:command_index+1}")
      ghostty_args=(
        "${ghostty_args[@]:0:command_index}"
        -e bash -c 'cd -- "$1" && shift && exec "$@"' bash "$working_directory"
        "${command_args[@]}"
      )
    else
      ghostty_args+=(
        -e bash -c 'cd -- "$1" && exec "${SHELL:-/bin/bash}" -l' bash "$working_directory"
      )
    fi
  fi
fi

ghostty +new-tab --gtk-single-instance=true "${ghostty_args[@]}"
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
