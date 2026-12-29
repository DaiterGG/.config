#!/usr/bin/env bash
set -euo pipefail

omarchy install browser firefox
yay -S --needed openscreen
omarchy default browser firefox
yay -S --needed happ-desktop-bin
omarchy pkg add discord
omarchy pkg add dnsmasq
omarchy pkg add tailscale
omarchy pkg add dolphin
omarchy pkg add remmina freerdp
omarchy pkg add ark 7zip unzip
omarchy pkg add telegram-desktop
omarchy pkg add spotify
omarchy pkg add strawberry
omarchy install editor vscode
omarchy pkg add tauon-music-box
omarchy pkg add qbittorrent
install -d "$HOME/.local/opt"
if [ ! -x "$HOME/.local/opt/ventoy-1.1.19/VentoyGUI.x86_64" ]; then
  ventoy_archive="$(mktemp --suffix=.tar.gz)"
  curl -fL --retry 3 \
    https://github.com/ventoy/Ventoy/releases/download/v1.1.19/ventoy-1.1.19-linux.tar.gz \
    -o "$ventoy_archive"
  printf '7eaa775fc5ecaef75ee81b5f0e98c976560db8e1d4032190ea8d70144da1e4a9  %s\n' "$ventoy_archive" | sha256sum --check
  tar -xzf "$ventoy_archive" -C "$HOME/.local/opt"
  rm -f "$ventoy_archive"
fi
mkdir -p "$HOME/.local/share/applications"
install -d "$HOME/.local/bin"
printf '%s\n' \
  '#!/usr/bin/env bash' \
  'cd "$HOME/.local/opt/ventoy-1.1.19"' \
  'exec foot -e sudo ./VentoyWeb.sh' \
  > "$HOME/.local/bin/ventoy-web"
chmod 755 "$HOME/.local/bin/ventoy-web"
printf '%s\n' \
  '[Desktop Entry]' \
  'Name=Ventoy Web' \
  'Comment=Create bootable USB drives' \
  "Exec=$HOME/.local/bin/ventoy-web" \
  'Icon=drive-removable-media' \
  'Terminal=false' \
  'Type=Application' \
  'Categories=Utility;' \
  > "$HOME/.local/share/applications/ventoy.desktop"
omarchy pkg add syncthing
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

# Install Zapret Rust and enable its system service at boot.
zapret_dir="/opt/zapret-rust"
zapret_bin="$zapret_dir/zapret-rust"
zapret_asset="$(mktemp)"
trap 'rm -f "$zapret_asset"' EXIT
curl -fL --retry 2 \
  https://github.com/Sergeydigl3/zapret-discord-youtube-rust/releases/download/zapret-rust-v2.3.0/zapret-rust-linux-x86_64 \
  -o "$zapret_asset"
echo "56a20e2875d837c73023441675c81828929b009ee38d9b9747db491c7d7c1791  $zapret_asset" | sha256sum --check
sudo install -d -m 0755 "$zapret_dir"
sudo install -m 0755 "$zapret_asset" "$zapret_bin"
sudo "$zapret_bin" --download-defaults
if ! sudo test -f /var/cache/zapret/conf.env; then
  sudo "$zapret_bin" --set-interface any --set-strategy general.bat \
    --set-gamefilter-tcp off --set-gamefilter-udp off --set-backend nftables
fi
legacy_zapret_dir="/opt/zapret-discord-youtube-linux"
if [ -x "$legacy_zapret_dir/service.sh" ]; then
  (cd "$legacy_zapret_dir" && sudo ./service.sh service remove)
fi
sudo "$zapret_bin" --service-install

# Install OpenAI Codex CLI (standalone installer).
curl -fsSL https://chatgpt.com/codex/install.sh | CODEX_NON_INTERACTIVE=1 sh

# Install Google Antigravity CLI (agy). Force IPv4 for its release server.
antigravity_installer="$(mktemp)"
curl -4 -fsSL https://antigravity.google/cli/install.sh -o "$antigravity_installer"
antigravity_ipv4_bin="$(mktemp -d)"
printf '#!/usr/bin/env bash\nexec /usr/bin/curl -4 "$@"\n' > "$antigravity_ipv4_bin/curl"
chmod 755 "$antigravity_ipv4_bin/curl"
PATH="$antigravity_ipv4_bin:$PATH" bash "$antigravity_installer"
rm -rf "$antigravity_ipv4_bin" "$antigravity_installer"

# Install Claude Code CLI (native installer). Force IPv4 for its download hosts.
claude_installer="$(mktemp)"
curl -4 -fsSL https://claude.ai/install.sh -o "$claude_installer"
claude_ipv4_bin="$(mktemp -d)"
printf '#!/usr/bin/env bash\nexec /usr/bin/curl -4 "$@"\n' > "$claude_ipv4_bin/curl"
chmod 755 "$claude_ipv4_bin/curl"
PATH="$claude_ipv4_bin:$PATH" bash "$claude_installer"
rm -rf "$claude_ipv4_bin" "$claude_installer"

# Install Rust toolchain (rustup + cargo) non-interactively.
if [ ! -x "$HOME/.cargo/bin/cargo" ]; then
  curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs \
    | sh -s -- -y --default-toolchain stable
fi

# Install cargo-limit (provides cargo-lrun and cargo-lbuild).
if [ ! -x "$HOME/.cargo/bin/cargo-lrun" ]; then
  cargo install cargo-limit
fi

# Remove the HEY web app (Omarchy default) and its mailto handler, if present.
if [ -f "$HOME/.local/share/applications/HEY.desktop" ]; then
  omarchy webapp remove HEY 2>/dev/null || true
  rm -f "$HOME/.local/share/applications/HEY.desktop"
fi

# Remove the ChatGPT web app (Omarchy default), if present.
if [ -f "$HOME/.local/share/applications/ChatGPT.desktop" ]; then
  omarchy webapp remove ChatGPT 2>/dev/null || true
  rm -f "$HOME/.local/share/applications/ChatGPT.desktop"
fi

# Remove the Google Contacts web app (Omarchy default), if present.
if [ -f "$HOME/.local/share/applications/Google Contacts.desktop" ]; then
  omarchy webapp remove "Google Contacts" 2>/dev/null || true
  rm -f "$HOME/.local/share/applications/Google Contacts.desktop"
fi

# Remove the X web app (Omarchy default), if present.
if [ -f "$HOME/.local/share/applications/X.desktop" ]; then
  omarchy webapp remove X 2>/dev/null || true
  rm -f "$HOME/.local/share/applications/X.desktop"
fi

# Remove the Basecamp web app (Omarchy default), if present.
if [ -f "$HOME/.local/share/applications/Basecamp.desktop" ]; then
  omarchy webapp remove Basecamp 2>/dev/null || true
  rm -f "$HOME/.local/share/applications/Basecamp.desktop"
fi

# Remove the Google Maps web app (Omarchy default), if present.
if [ -f "$HOME/.local/share/applications/Google Maps.desktop" ]; then
  omarchy webapp remove "Google Maps" 2>/dev/null || true
  rm -f "$HOME/.local/share/applications/Google Maps.desktop"
fi

# Remove Flowtunes (installed Arch package), if present.
omarchy pkg drop flowtunes 2>/dev/null || true

# Remove Fantasi (installed Arch package), if present.
omarchy pkg drop fantasi 2>/dev/null || true

# Remove the Google Photos web app (Omarchy default), if present.
if [ -f "$HOME/.local/share/applications/Google Photos.desktop" ]; then
  omarchy webapp remove "Google Photos" 2>/dev/null || true
  rm -f "$HOME/.local/share/applications/Google Photos.desktop"
fi

# Remove the Google Messages web app (Omarchy default), if present.
if [ -f "$HOME/.local/share/applications/Google Messages.desktop" ]; then
  omarchy webapp remove "Google Messages" 2>/dev/null || true
  rm -f "$HOME/.local/share/applications/Google Messages.desktop"
fi

# Remove Pinta (installed Arch package), if present.
omarchy pkg drop pinta 2>/dev/null || true

# Remove the YouTube web app (Omarchy default), if present.
if [ -f "$HOME/.local/share/applications/YouTube.desktop" ]; then
  omarchy webapp remove YouTube 2>/dev/null || true
  rm -f "$HOME/.local/share/applications/YouTube.desktop"
fi

# Remove the Netflix web app (Omarchy default), if present.
if [ -f "$HOME/.local/share/applications/Netflix.desktop" ]; then
  omarchy webapp remove Netflix 2>/dev/null || true
  rm -f "$HOME/.local/share/applications/Netflix.desktop"
fi

# Remove cliamp (installed Arch package), if present.
omarchy pkg drop cliamp 2>/dev/null || true
