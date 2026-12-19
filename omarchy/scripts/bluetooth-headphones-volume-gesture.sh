#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 1 || ( "$1" != "up" && "$1" != "down" ) ]]; then
  printf 'Usage: %s up|down\n' "$0" >&2
  exit 2
fi

key=$1
state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/omarchy"
last_press="$state_dir/bluetooth-headphones-volume-press"
lock_file="$state_dir/bluetooth-headphones-volume-press.lock"

mkdir -p "$state_dir"
now=$(date +%s%3N)

exec 9>"$lock_file"
flock -x 9

last_time=
last_key=
if [[ -f "$last_press" ]]; then
  read -r last_time last_key < "$last_press" || true
fi

if [[ "$last_key" != "$key" && "$last_time" =~ ^[0-9]+$ ]] &&
  (( now >= last_time && now - last_time <= 100 )); then
  : > "$last_press"
  flock -u 9
  exec 9>&-
  exec /home/user1/.config/omarchy/scripts/bluetooth-headphones-pause.sh
fi

printf '%s %s\n' "$now" "$key" > "$last_press"
