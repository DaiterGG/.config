#!/usr/bin/env bash
set -euo pipefail

app_dir=/opt/zapret-discord-youtube-linux
conf_file="$app_dir/conf.env"

if [[ ! -r "$conf_file" || ! -d "$app_dir/zapret-latest" ||
      ! -d "$app_dir/custom-strategies" ]]; then
  echo "Zapret is not installed or its configuration is unavailable." >&2
  exit 1
fi

read_config() {
  awk -F= -v key="$1" '$1 == key { sub(/^[^=]*=/, ""); print; exit }' "$conf_file"
}

current_strategy=$(read_config strategy)
interface=$(read_config interface)
gamefiltertcp=$(read_config gamefiltertcp)
gamefilterudp=$(read_config gamefilterudp)
firewall_backend=$(read_config firewall_backend)
firewall_backend=${firewall_backend:-auto}

if [[ -z "$current_strategy" || -z "$interface" ||
      ! "$gamefiltertcp" =~ ^(true|false)$ ||
      ! "$gamefilterudp" =~ ^(true|false)$ ]]; then
  echo "Zapret configuration is incomplete or invalid." >&2
  exit 1
fi

strategy_list=$(
  find "$app_dir/custom-strategies" "$app_dir/zapret-latest" \
    -maxdepth 1 -type f \( -name 'general*.bat' -o -name 'discord*.bat' \) \
    -printf '%f\n' | sort -u
)
mapfile -t strategies <<< "$strategy_list"

if [[ -z "$strategy_list" ]]; then
  echo "No Zapret scenarios were found." >&2
  exit 1
fi

set +e
selected=$(printf '%s\n' "${strategies[@]}" |
  fzf --prompt='Zapret scenario > ' \
      --header="Current: $current_strategy | Enter: apply | Esc: cancel" \
      --query="$current_strategy" --height=80% --layout=reverse --border)
fzf_status=$?
set -e

if [[ $fzf_status -eq 130 || $fzf_status -eq 1 ]]; then
  exit 0
elif [[ $fzf_status -ne 0 ]]; then
  exit "$fzf_status"
fi

if [[ "$selected" == "$current_strategy" ]]; then
  echo "Already using $current_strategy."
  exit 0
fi

cmd=("$app_dir/service.sh" config set "$selected" "$interface")
[[ "$gamefiltertcp" == true ]] && cmd+=(-gt)
[[ "$gamefilterudp" == true ]] && cmd+=(-gu)
cmd+=(-fb "$firewall_backend")

omarchy-shell -q omarchy.polkit expect "${cmd[*]}" \
  "Apply the selected scenario and restart the Zapret service"
exec pkexec "${cmd[@]}"
