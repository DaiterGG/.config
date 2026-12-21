#!/usr/bin/env bash
set -euo pipefail

finish() {
  local status=$?
  trap - EXIT
  if [[ -t 0 ]]; then
    printf '\n'
    read -r -n 1 -s -p "Press any key to close..." || true
    printf '\n'
  fi
  exit "$status"
}
trap finish EXIT

git -C "$HOME/.config" push
printf 'Dotfiles pushed to GitHub.\n'
