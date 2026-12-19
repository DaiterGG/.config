#!/usr/bin/env bash
set -euo pipefail

omarchy install browser firefox
yay -S --needed openscreen
omarchy default browser firefox
yay -S --needed happ-desktop-bin
omarchy pkg add discord
omarchy pkg add dolphin
omarchy pkg add telegram-desktop
omarchy pkg add spotify
omarchy pkg add wine
omarchy pkg add dotnet-sdk mono mono-msbuild
yay -S --needed unityhub
curl -fsSL https://unity.com/install.sh | bash

# Push-to-unmute from the Logitech G305 mouse 5 button.
# Discord should use Voice Activity; ptt-mic gates the default PipeWire source.
omarchy pkg add python-evdev
ptt_mic_dir="$HOME/.local/src/ptt-mic"
if [ ! -d "$ptt_mic_dir/.git" ]; then
  mkdir -p "$HOME/.local/src"
  git clone --depth 1 https://github.com/maiza172/ptt-mic.git "$ptt_mic_dir"
fi
mkdir -p "$HOME/.config/ptt-mic"
if [ ! -f "$HOME/.config/ptt-mic/config" ]; then
  printf 'device_name = Logitech G305\nbutton = BTN_EXTRA\n' > "$HOME/.config/ptt-mic/config"
fi
"$ptt_mic_dir/install.sh"
sudo install -m 644 "$ptt_mic_dir/udev/65-ptt-mic.rules" /etc/udev/rules.d/65-ptt-mic.rules
sudo install -m 644 "$HOME/.config/ptt-mic/64-ptt-mic-g305-access.rules" /etc/udev/rules.d/64-ptt-mic-g305-access.rules
sudo udevadm control --reload-rules
sudo udevadm trigger --action=change --subsystem-match=input
sudo udevadm settle
systemctl --user daemon-reload
systemctl --user enable --now ptt-mic.service
