#!/usr/bin/env bash
# Super+Space: disconnect the WH-CH710N and pause auto-reconnect for one minute.
set -u

MAC="30:53:C1:0E:38:2B"

# Record when reconnect attempts may resume. The reconnect script reads this.
state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/omarchy"
mkdir -p "$state_dir"
printf '%s\n' "$(( $(date +%s) + 60 ))" > "$state_dir/bluetooth-headphones-pause-until"

# Drop the current link.
bluetoothctl disconnect "$MAC" >/dev/null 2>&1 || true

notify-send -t 3000 "WH-CH710N disconnected" "Auto-reconnect paused for 1 minute" 2>/dev/null || true
