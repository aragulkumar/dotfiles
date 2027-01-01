#!/usr/bin/env bash
# Make menu and dock launchers start these apps inside a Firejail sandbox.
# Writes edited copies of the system launchers to ~/.local/share/applications.
# Run it again after app updates to pick up changes in the originals.
#
# Usage: scripts/install-sandboxed-launchers.sh [--dry-run]
set -uo pipefail

DRY_RUN=0
case "${1:-}" in
  "") ;;
  -n|--dry-run) DRY_RUN=1 ;;
  *) sed -n '2,6p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 1 ;;
esac

SYSTEM=/usr/share/applications
USER_DIR="$HOME/.local/share/applications"

# launcher file | command it runs | Firejail profile | full path of the program
APPS=(
  "brave-browser.desktop|brave|brave|/usr/bin/brave"
  "chromium.desktop|chromium|chromium|/usr/bin/chromium"
  "codium.desktop|/usr/bin/codium|vscodium|/usr/bin/codium"
  "firefox.desktop|/usr/lib/firefox/firefox|firefox|/usr/lib/firefox/firefox"
  "imv.desktop|imv|imv|/usr/bin/imv"
  "mpv.desktop|mpv|mpv|/usr/bin/mpv"
  "re.fossplant.songrec.desktop|songrec|songrec|/usr/bin/songrec"
  "spotify.desktop|spotify|spotify|/usr/bin/spotify"
  "vesktop.desktop|/usr/bin/vesktop|vesktop|/usr/bin/vesktop"
  "zen.desktop|/opt/zen-browser-bin/zen-bin|zen|/opt/zen-browser-bin/zen-bin"
)

if ! command -v firejail >/dev/null 2>&1; then
  if [ "$DRY_RUN" -eq 1 ]; then
    echo "[info]  would sandbox up to ${#APPS[@]} apps once Firejail is installed"
    exit 0
  fi
  echo "error: firejail is not installed; run scripts/install-packages.sh first." >&2
  exit 1
fi

[ "$DRY_RUN" -eq 1 ] || mkdir -p "$USER_DIR"
for app in "${APPS[@]}"; do
  IFS='|' read -r file command profile program <<< "$app"
  if [ ! -f "$SYSTEM/$file" ] || [ ! -x "$program" ] || [ ! -f "/etc/firejail/$profile.profile" ]; then
    echo "[skip]  $file: app or Firejail profile not installed"
    continue
  fi
  if ! grep -qE "^Exec=$command( |\$)" "$SYSTEM/$file"; then
    echo "[warn]  $file: its command changed, left unsandboxed" >&2
    continue
  fi
  if [ "$DRY_RUN" -eq 1 ]; then
    echo "[info]  would sandbox $file"
    continue
  fi
  sed -E "s#^Exec=$command( |\$)#Exec=firejail --profile=/etc/firejail/$profile.profile $program\\1#" \
    "$SYSTEM/$file" > "$USER_DIR/$file"
  echo "[ ok ]  $file"
done

[ "$DRY_RUN" -eq 1 ] || ! command -v update-desktop-database >/dev/null 2>&1 || update-desktop-database -q "$USER_DIR"
exit 0
