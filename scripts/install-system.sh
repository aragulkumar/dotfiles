#!/usr/bin/env bash
# Install the system-wide parts of this setup. Run it as your normal user; it asks
# for sudo. Files it replaces are kept in /var/backups/dotfiles/<timestamp>/.
#
#   Caps Lock as Super           /etc/keyd/default.conf
#   keyd restart around suspend  /usr/lib/systemd/system-sleep/50-keyd-suspend.sh
#   wake on keyboard, touchpad   /etc/udev/rules.d/90-wakeup-sources.rules
#   never suspend                /etc/systemd/{logind,sleep}.conf.d/99-never-suspend.conf
#   MacTahoe login screen        /usr/share/sddm/themes/MacTahoe, /etc/sddm.conf.d/10-mactahoe.conf
#   network printer discovery    /etc/nsswitch.conf
#   services to start at boot, and Docker without sudo
#
# Usage: scripts/install-system.sh [--dry-run]
set -euo pipefail
REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
BACKUP="/var/backups/dotfiles/$(date +%Y%m%d-%H%M%S)"
WALLPAPER="$HOME/.local/share/wallpapers/mactahoe-default.png"
CURSORS=MacTahoe-dark-cursors

DRY_RUN=0
case "${1:-}" in
  "") ;;
  -n|--dry-run) DRY_RUN=1 ;;
  *) sed -n '2,14p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 1 ;;
esac

if [ "$(id -u)" -eq 0 ]; then
  echo "error: run this as your normal user; it asks for sudo when needed." >&2
  exit 1
fi
[ "$DRY_RUN" -eq 1 ] || sudo -v || exit 1

ok()   { echo "[ ok ]  $*"; }
info() { echo "[info]  $*"; }
warn() { echo "[warn]  $*" >&2; }

# change <description> <command...>: run a command as root, or only describe it.
# A failure is reported and remembered, but does not stop the other parts.
changed=0
failed=0
change() {
  local what="$1"
  shift
  if [ "$DRY_RUN" -eq 1 ]; then info "would $what"; return; fi
  changed=1
  if sudo "$@"; then ok "$what"; else warn "could not $what"; failed=1; fi
}

backup() {
  [ "$DRY_RUN" -eq 0 ] && [ -e "$1" ] || return 0
  sudo mkdir -p "$BACKUP$(dirname "$1")"
  sudo cp -a "$1" "$BACKUP$1"
  info "kept the previous $1 in $BACKUP"
}

# put <file under system/> <destination> [mode]
put() {
  if cmp -s "$REPO_DIR/system/$1" "$2"; then ok "already installed: $2"; return; fi
  backup "$2"
  change "install $2" install -Dm"${3:-644}" "$REPO_DIR/system/$1" "$2"
}

put keyd/default.conf /etc/keyd/default.conf
put systemd/system-sleep/50-keyd-suspend.sh /usr/lib/systemd/system-sleep/50-keyd-suspend.sh 755
put udev/90-wakeup-sources.rules /etc/udev/rules.d/90-wakeup-sources.rules
put systemd/logind.conf.d/99-never-suspend.conf /etc/systemd/logind.conf.d/99-never-suspend.conf
put systemd/sleep.conf.d/99-never-suspend.conf /etc/systemd/sleep.conf.d/99-never-suspend.conf

# ---- login screen ------------------------------------------------------------
theme=/usr/share/sddm/themes/MacTahoe
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
cp "$REPO_DIR"/system/sddm/themes/MacTahoe/* "$stage/"
if [ -f "$WALLPAPER" ] && command -v magick >/dev/null 2>&1 &&
  magick "$WALLPAPER" -resize '1920x1080^' -gravity center -extent 1920x1080 -quality 90 "$stage/Background.jpeg"; then
  cp "$stage/Background.jpeg" "$stage/Preview.jpeg"
else
  warn "no wallpaper for the login screen (run scripts/install-themes.sh first); it will be plain dark"
fi
if diff -rq "$stage" "$theme" >/dev/null 2>&1; then
  ok "already installed: $theme"
else
  backup "$theme"
  change "install $theme" sh -c 'install -d "$2" && install -m644 "$1"/* "$2"/' sh "$stage" "$theme"
fi

# The login screen runs as its own user and cannot read cursors from your home directory.
if [ ! -d "$HOME/.local/share/icons/$CURSORS" ]; then
  warn "$CURSORS not found (run scripts/install-themes.sh first); the login screen keeps the default cursor"
elif diff -rq "$HOME/.local/share/icons/$CURSORS" "/usr/share/icons/$CURSORS" >/dev/null 2>&1; then
  ok "already installed: /usr/share/icons/$CURSORS"
else
  change "install /usr/share/icons/$CURSORS" sh -c \
    'rm -rf "$2" && cp -r "$1" "$2" && chmod -R a+rX "$2"' sh "$HOME/.local/share/icons/$CURSORS" "/usr/share/icons/$CURSORS"
fi
put sddm/10-mactahoe.conf /etc/sddm.conf.d/10-mactahoe.conf

# ---- network printers ----------------------------------------------------------
if grep -qE '^hosts:.*mdns' /etc/nsswitch.conf; then
  ok "network printer discovery already enabled"
elif pacman -Qq nss-mdns >/dev/null 2>&1; then
  backup /etc/nsswitch.conf
  change "enable network printer discovery" \
    sed -i -E '/^hosts:/ s/(resolve|dns)/mdns_minimal [NOTFOUND=return] \1/' /etc/nsswitch.conf
fi

# ---- services --------------------------------------------------------------------
services=(NetworkManager bluetooth keyd avahi-daemon docker systemd-timesyncd
  nvidia-suspend nvidia-hibernate nvidia-resume)
for unit in "${services[@]/%/.service}" cups.socket; do
  [ -e "/usr/lib/systemd/system/$unit" ] || continue
  if systemctl is-enabled --quiet "$unit" 2>/dev/null; then ok "already enabled: $unit"; continue; fi
  change "enable $unit" systemctl enable --quiet "$unit"
done

if [ -e /usr/lib/systemd/system/sddm.service ]; then
  login="$(readlink /etc/systemd/system/display-manager.service 2>/dev/null || true)"
  login="${login##*/}"
  if [ "$login" = sddm.service ]; then
    ok "already enabled: sddm.service"
  else
    [ -z "$login" ] || change "disable the other login screen, $login" systemctl disable --quiet "$login"
    change "enable sddm.service" systemctl enable --quiet sddm.service
  fi
else
  warn "sddm is not installed; run scripts/install-packages.sh first"
fi

# Members of the docker group can become root, so this is as powerful as sudo.
user="$(id -un)"
if getent group docker >/dev/null; then
  if [[ ",$(getent group docker | cut -d: -f4)," == *",$user,"* ]]; then
    ok "already in the docker group: $user"
  else
    change "add $user to the docker group" usermod -aG docker "$user"
  fi
fi

if [ "$changed" -eq 1 ] && [ -d /run/systemd/system ]; then
  for reload in "systemctl daemon-reload" "systemctl reload systemd-logind" \
    "udevadm control --reload-rules" "systemctl try-restart keyd"; do
    # shellcheck disable=SC2086
    sudo $reload || info "'$reload' did not work; restarting the computer does the same"
  done
fi
exit "$failed"
