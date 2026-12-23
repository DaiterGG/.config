#!/usr/bin/env bash
set -euo pipefail

if git -C "$HOME/.config" push; then
  notify-send --app-name="Omarchy" "Sync .config" "Push completed successfully."
else
  status=$?
  notify-send --urgency=critical --app-name="Omarchy" "Sync .config failed" "git push failed (exit status $status)."
  exit "$status"
fi
