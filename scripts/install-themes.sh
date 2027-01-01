#!/usr/bin/env bash
# Install the parts of the look that are not stored in this repository: the MacTahoe
# GTK, icon and cursor themes, the default wallpaper, and the `fetch` terminal logo.
# Each one is pinned to the version this setup was built with.
#
# Usage: scripts/install-themes.sh [--force] [--dry-run]
#   --force    reinstall parts that are already there
#   --dry-run  show what would be installed, change nothing
set -uo pipefail

GTK_REPO=https://github.com/vinceliuice/MacTahoe-gtk-theme.git
GTK_COMMIT=1e45e19f510edb8cde18fa84d6cd5319f60b086b
ICON_REPO=https://github.com/vinceliuice/MacTahoe-icon-theme.git
ICON_COMMIT=839848b9a8a38a92a6936e30c4abe35cc6f2546d
FETCH_REPO=https://github.com/areofyl/fetch.git
FETCH_COMMIT=ddf360c58f4f5344c651765e05616f29013c814d
WALLPAPER_URL=https://raw.githubusercontent.com/S4NKALP/Modus/14cf1a7b3530bcc6e08c86e3c70f7d97d89a4b78/src/assets/wallpaper_example/example-1.png
WALLPAPER_SHA256=41adb7b1f687958ce128e95fe2ba15859c699e92e834b69a93f0286b5ed2129b

ICONS="$HOME/.local/share/icons"
WALLPAPER="$HOME/.local/share/wallpapers/mactahoe-default.png"

FORCE=0
DRY_RUN=0
for arg in "$@"; do
  case "$arg" in
    -f|--force) FORCE=1 ;;
    -n|--dry-run) DRY_RUN=1 ;;
    -h|--help) sed -n '2,8p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $arg" >&2; exit 1 ;;
  esac
done

if [ "$(id -u)" -eq 0 ]; then
  echo "error: run this as your normal user." >&2
  exit 1
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
failed=()

# checkout <repository> <commit> <directory>
checkout() {
  git init -q "$3" &&
    git -C "$3" fetch -q --depth=1 "$1" "$2" &&
    git -C "$3" -c advice.detachedHead=false checkout -q FETCH_HEAD
}

install_gtk() {
  local theme="$HOME/.themes/MacTahoe-Dark" gtk4="$HOME/.config/gtk-4.0"
  checkout "$GTK_REPO" "$GTK_COMMIT" "$work/gtk" &&
    mkdir -p "$HOME/.themes" &&
    rm -rf "$theme" &&
    tar -xf "$work/gtk/release/MacTahoe-Dark.tar.xz" -C "$HOME/.themes" || return 1
  # libadwaita apps ignore the theme name and only read ~/.config/gtk-4.0.
  if [ -e "$gtk4/gtk.css" ] && ! cmp -s "$gtk4/gtk.css" "$theme/gtk-4.0/gtk.css"; then
    local backup
    backup="$HOME/.dotfiles-backup/$(date +%Y%m%d-%H%M%S)/.config"
    mkdir -p "$backup" && mv "$gtk4" "$backup/" || return 1
    echo "[warn]  moved your previous GTK 4 style to $backup/gtk-4.0"
  fi
  mkdir -p "$gtk4" && cp -a "$theme/gtk-4.0/." "$gtk4/"
}

install_icons() {
  checkout "$ICON_REPO" "$ICON_COMMIT" "$work/icons" &&
    mkdir -p "$ICONS" &&
    "$work/icons/install.sh" >/dev/null &&
    "$work/icons/cursors/install.sh" >/dev/null
}

install_wallpaper() {
  mkdir -p "$(dirname "$WALLPAPER")" &&
    curl -fsSL --retry 2 -o "$work/wallpaper.png" "$WALLPAPER_URL" &&
    echo "$WALLPAPER_SHA256  $work/wallpaper.png" | sha256sum -c --quiet &&
    install -m644 "$work/wallpaper.png" "$WALLPAPER"
}

install_fetch() {
  checkout "$FETCH_REPO" "$FETCH_COMMIT" "$work/fetch" &&
    make -s -C "$work/fetch" fetch &&
    install -Dm755 "$work/fetch/fetch" "$HOME/.local/bin/fetch"
}

apply_settings() {
  local set="gsettings set org.gnome.desktop.interface"
  local run=()
  # Over SSH or on a bare console there may be no session bus to talk to.
  [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ] || run=(dbus-run-session --)
  "${run[@]}" sh -c "
    $set gtk-theme 'MacTahoe-Dark' &&
    $set icon-theme 'MacTahoe-dark' &&
    $set cursor-theme 'MacTahoe-dark-cursors' &&
    $set cursor-size 24 &&
    $set color-scheme 'prefer-dark' &&
    $set font-name 'SF Pro 11'"
}

# step <description> <path that proves it is installed, or -> <function>
step() {
  if [ "$FORCE" -eq 0 ] && [ "$2" != - ] && [ -e "$2" ]; then
    echo "[ ok ]  $1: already installed"
  elif [ "$DRY_RUN" -eq 1 ]; then
    echo "[info]  would install: $1"
  elif echo "[info]  installing: $1" && "$3"; then
    echo "[ ok ]  $1"
  else
    echo "[fail]  $1" >&2
    failed+=("$1")
  fi
}

step "MacTahoe GTK theme" "$HOME/.themes/MacTahoe-Dark/index.theme" install_gtk
step "MacTahoe icons and cursors" "$ICONS/MacTahoe-dark-cursors/index.theme" install_icons
step "default wallpaper" "$WALLPAPER" install_wallpaper
step "fetch" "$HOME/.local/bin/fetch" install_fetch
step "theme, cursor and font settings" - apply_settings

if [ "${#failed[@]}" -gt 0 ]; then
  echo "not installed: ${failed[*]} (run this script again to retry)" >&2
  exit 1
fi
