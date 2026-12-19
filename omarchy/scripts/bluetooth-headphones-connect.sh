#!/usr/bin/env bash
# Reconnect the Sony WH-CH710N headphones whenever they come back into range.
# Invoked every 10 seconds by bluetooth-headphones-connect.timer.

set -u

# Hard-coded Bluetooth address of the WH-CH710N.
MAC="30:53:C1:0E:38:2B"

# Super+Space can pause reconnects for a minute.
pause_file="${XDG_STATE_HOME:-$HOME/.local/state}/omarchy/bluetooth-headphones-pause-until"
if [[ -f "$pause_file" ]] && (( $(<"$pause_file") > $(date +%s) )); then
  exit 0
fi

info="$(bluetoothctl info "$MAC" 2>/dev/null)" || exit 0

# Already connected - nothing to do.
case "$info" in
  *"Connected: yes"*) exit 0 ;;
esac

# A blocked device can't be connected.
case "$info" in
  *"Blocked: yes"*) exit 0 ;;
esac

# The connect attempt is also the "in range" check: BlueZ can only establish
# the link when the headset is powered on and nearby, so out-of-range attempts
# simply fail without any lasting effect.
bluetoothctl connect "$MAC" >/dev/null 2>&1 || true
