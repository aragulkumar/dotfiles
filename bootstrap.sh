#!/usr/bin/env bash
# Set up this whole desktop on a fresh Arch Linux install.
# Safe to run again: every step skips what is already in place.
#
# Usage: ./bootstrap.sh [--yes] [--dry-run]
#   --yes      run unattended: ask for the sudo password once, skip confirmations
#              (including yay's review of AUR build files)
#   --dry-run  show what each step would do, change nothing
set -uo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")" || exit 1

yes=()
dry=()
for arg in "$@"; do
  case "$arg" in
    -y|--yes) yes=(--yes) ;;
    -n|--dry-run) dry=(--dry-run) ;;
    -h|--help) sed -n '2,8p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $arg" >&2; exit 1 ;;
  esac
done

if [ "$(id -u)" -eq 0 ]; then
  echo "error: run this as your normal user, not root; it asks for sudo when needed." >&2
  exit 1
fi
if ! command -v pacman >/dev/null 2>&1; then
  echo "error: this setup needs Arch Linux (pacman not found)." >&2
  exit 1
fi

if [ "${#yes[@]}" -gt 0 ] && [ "${#dry[@]}" -eq 0 ]; then
  # Downloads and builds outlast sudo's timeout, so renew it until this script ends.
  sudo -v || exit 1
  while sleep 30; do sudo -n -v || exit; done >/dev/null 2>&1 &
  keepalive=$!
  trap 'kill "$keepalive" 2>/dev/null' EXIT
fi

problems=()
title() { printf '\n==> %s\n' "$1"; }

title "1/5 Packages"
scripts/install-packages.sh "${yes[@]}" "${dry[@]}"
case $? in
  0) ;;
  3) problems+=("some AUR packages: scripts/install-packages.sh") ;;
  *) echo "error: package installation failed; fix that and run ./bootstrap.sh again." >&2; exit 1 ;;
esac

title "2/5 Config files"
./install.sh "${dry[@]}" || problems+=("config files: ./install.sh")

title "3/5 Themes, wallpaper and fetch"
scripts/install-themes.sh "${dry[@]}" || problems+=("themes: scripts/install-themes.sh")

title "4/5 Sandboxed app launchers"
scripts/install-sandboxed-launchers.sh "${dry[@]}" || problems+=("launchers: scripts/install-sandboxed-launchers.sh")

title "5/5 Login screen, keyboard, power and services"
scripts/install-system.sh "${dry[@]}" || problems+=("system: scripts/install-system.sh")

echo
if [ "${#problems[@]}" -gt 0 ]; then
  echo "Finished, but these parts had problems. Run the script named here to retry one:"
  printf '  - %s\n' "${problems[@]}"
  exit 1
fi
[ "${#dry[@]}" -gt 0 ] || echo "Done. Restart the computer, then sign in to Hyprland."
