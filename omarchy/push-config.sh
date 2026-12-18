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

repo="$HOME/.config"

git -C "$repo" add -A

if git -C "$repo" diff --cached --quiet; then
  printf 'No config changes to push.\n'
  exit 0
fi

git -C "$repo" commit -m "Update dotfiles"
git -C "$repo" push
printf 'Dotfiles pushed to GitHub.\n'
