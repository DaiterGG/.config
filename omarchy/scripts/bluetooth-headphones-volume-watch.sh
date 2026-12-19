#!/usr/bin/env bash
set -euo pipefail

sink_prefix="bluez_output.30_53_C1_0E_38_2B"
headset_sink_id=
headset_sink_name=
last_volume=
last_direction=
last_change_ms=0

find_headset_sink() {
  pactl list short sinks |
    awk -v prefix="$sink_prefix" 'index($2, prefix) == 1 { print $1, $2; exit }'
}

read_volume() {
  local volume
  volume=$(pactl get-sink-volume "$1" |
    awk -F/ 'NR == 1 { value = $2; sub(/%.*/, "", value); gsub(/[^0-9]/, "", value); print value; exit }')
  if [[ ! "$volume" =~ ^[0-9]+$ ]]; then
    printf 'Could not read sink volume for %s\n' "$1" >&2
    return 1
  fi
  printf '%s\n' "$volume"
}

read -r headset_sink_id headset_sink_name < <(find_headset_sink) || true
if [[ -n "$headset_sink_name" ]]; then
  last_volume=$(read_volume "$headset_sink_name")
fi

pactl subscribe | while IFS= read -r event; do
  [[ "$event" == *"on sink #"* ]] || continue

  sink_id=${event##*#}
  [[ "$sink_id" =~ ^[0-9]+$ ]] || continue

  sink_info=$(pactl list short sinks |
    awk -v id="$sink_id" '$1 == id { print $1, $2; exit }')
  if [[ -z "$sink_info" ]]; then
    if [[ "$sink_id" == "$headset_sink_id" ]]; then
      headset_sink_id=
      headset_sink_name=
      last_volume=
      last_direction=
      last_change_ms=0
    fi
    continue
  fi

  read -r sink_id sink_name <<< "$sink_info"
  [[ "$sink_name" == "$sink_prefix"* ]] || continue

  if [[ "$sink_id" != "$headset_sink_id" ]]; then
    headset_sink_id=$sink_id
    headset_sink_name=$sink_name
    last_volume=$(read_volume "$sink_name")
    last_direction=
    last_change_ms=0
    continue
  fi

  volume=$(read_volume "$sink_name")
  [[ "$volume" != "$last_volume" ]] || continue

  now=$(date +%s%3N)
  direction=down
  (( volume > last_volume )) && direction=up
  last_volume=$volume

  if [[ -n "$last_direction" && "$direction" != "$last_direction" ]] &&
    (( now >= last_change_ms && now - last_change_ms <= 250 )); then
    last_direction=
    last_change_ms=0
    /home/user1/.config/omarchy/scripts/bluetooth-headphones-pause.sh
  else
    last_direction=$direction
    last_change_ms=$now
  fi
done
