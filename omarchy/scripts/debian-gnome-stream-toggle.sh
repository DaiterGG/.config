#!/usr/bin/env bash
set -euo pipefail

remote="root@100.104.118.20"
ssh_options=(
  -o BatchMode=yes
  -o ConnectTimeout=5
  -o HostKeyAlias=10.42.0.244
  -i "$HOME/.ssh/copilot-debian-root"
)

if ! status=$(ssh "${ssh_options[@]}" "$remote" 'grdctl --system --headless status 2>/dev/null'); then
  notify-send "Debian GNOME" "Could not reach Debian over Tailscale."
  exit 1
fi

if ! ssh "${ssh_options[@]}" "$remote" \
  'systemctl start tailscale-rdp-guard.service gdm.service gnome-remote-desktop.service && if ! grdctl --system --headless status 2>/dev/null | grep -Fq "Status: enabled"; then grdctl --system --headless rdp enable; fi'
then
  notify-send "Debian GNOME" "Could not start remote desktop on Debian."
  exit 1
fi

for _ in {1..30}; do
  if ssh -q "${ssh_options[@]}" "$remote" 'ss -ltn | grep -q ":3389"'; then
    notify-send "Debian GNOME" "Remote desktop is ready. Opening Remmina."
    exec remmina -c "rdp://remote@debian.tailf431d2.ts.net:3389"
  fi
  sleep 1
done

notify-send "Debian GNOME" "RDP did not start listening on port 3389."
exit 1
