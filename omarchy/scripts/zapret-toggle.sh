#!/usr/bin/env bash
set -euo pipefail

service=zapret-rust.service
if systemctl is-active --quiet "$service"; then
  action=stop
else
  action=start
fi

cmd=(systemctl "$action" "$service")
omarchy-shell -q omarchy.polkit expect "${cmd[*]}" "Toggle the Zapret Discord/YouTube network service"
exec pkexec "${cmd[@]}"
