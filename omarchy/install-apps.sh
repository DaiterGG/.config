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
