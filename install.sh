#!/usr/bin/env bash
#
# install.sh — link this dotfiles repository into $HOME.
# On a new machine run ./bootstrap.sh instead; it installs everything and calls this.
#
# Safe to run repeatedly (idempotent). Never uses sudo.
# Existing files are moved to ~/.dotfiles-backup/<timestamp>/ before
# being replaced with symlinks; nothing is deleted.
#
# Usage:
#   ./install.sh              create/repair symlinks
#   ./install.sh --dry-run    show what would happen, change nothing
#   ./install.sh --desktop-only [--dry-run]  link desktop configs and helpers only
#   ./install.sh --help       show help

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_DIR="$SCRIPT_DIR"
HOME_DIR="${HOME:-$(getent passwd "$(id -un)" | cut -d: -f6)}"
BACKUP_ROOT="$HOME_DIR/.dotfiles-backup"
STAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP_DIR="$BACKUP_ROOT/$STAMP"

DRY_RUN=0
DESKTOP_ONLY=0
BACKED_UP=0
LINKED=0
COPIED=0
ALREADY=0
SKIPPED=0
ERRORS=0

# Linked: source path in the repo | destination in $HOME | "desktop" if --desktop-only includes it.
MAPPINGS=(
  "config/.config/hypr|.config/hypr|desktop"
  "config/.config/waybar|.config/waybar|desktop"
  "config/.config/rofi|.config/rofi|desktop"
  "config/.config/mako|.config/mako|desktop"
  "config/.config/nwg-dock-hyprland|.config/nwg-dock-hyprland|desktop"
  "config/.cache/nwg-dock-pinned|.cache/nwg-dock-pinned|desktop"
  "config/.config/gtk-3.0/settings.ini|.config/gtk-3.0/settings.ini|desktop"
  "config/.config/environment.d/appmenu.conf|.config/environment.d/appmenu.conf|desktop"
  "config/.config/ghostty/config|.config/ghostty/config|desktop"
  "config/.config/zellij|.config/zellij|desktop"
  "config/.config/hyprdash|.config/hyprdash|desktop"
  "config/.config/imv/config|.config/imv/config|desktop"
  "config/.config/kitty|.config/kitty"
  "config/.config/nvim|.config/nvim"
  "config/.config/fetch/config|.config/fetch/config"
  "config/.config/fastfetch/config.jsonc|.config/fastfetch/config.jsonc"
  "config/.config/fastfetch/rotate.sh|.config/fastfetch/rotate.sh"
  "config/.config/xdg-terminals.list|.config/xdg-terminals.list"
  "config/.local/share/applications/zen-links.desktop|.local/share/applications/zen-links.desktop"
  "shell/.bashrc|.bashrc"
  "shell/.zshrc|.zshrc"
  "git/.gitconfig|.gitconfig"
  "scripts/desktop-session-start|.local/bin/dotfiles-desktop-start|desktop"
  "scripts/waybar-brightness|.local/bin/dotfiles-waybar-brightness|desktop"
  "scripts/hyprdash|.local/bin/hyprdash|desktop"
)

# Copied once, never linked or overwritten: apps rewrite these files themselves,
# which would put machine-specific changes into the repo.
COPIES=(
  "config/.config/mimeapps.list|.config/mimeapps.list"
  "config/.config/kdeglobals|.config/kdeglobals|desktop"
  "config/.config/qt6ct/qt6ct.conf|.config/qt6ct/qt6ct.conf|desktop"
  "config/.config/qt6ct/colors/impasto.conf|.config/qt6ct/colors/impasto.conf|desktop"
)

# Added to the app's own JSON settings file, which the app rewrites too. Only settings
# that are missing are added; everything already in the file is kept.
MERGES=(
  "config/.claude/settings.json|.claude/settings.json"
)

if [ -t 1 ]; then
  RED=$'\033[31m'; GREEN=$'\033[32m'; YELLOW=$'\033[33m'; BLUE=$'\033[34m'; RESET=$'\033[0m'
else
  RED=''; GREEN=''; YELLOW=''; BLUE=''; RESET=''
fi

info()  { printf '%s[info]%s  %s\n'  "$BLUE"   "$RESET" "$*"; }
ok()    { printf '%s[ ok ]%s  %s\n'  "$GREEN"  "$RESET" "$*"; }
warn()  { printf '%s[warn]%s  %s\n'  "$YELLOW" "$RESET" "$*"; }
err()   { printf '%s[error]%s %s\n'  "$RED"    "$RESET" "$*" >&2; }

usage() {
  sed -n '2,14p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
}

for arg in "$@"; do
  case "$arg" in
    -n|--dry-run) DRY_RUN=1 ;;
    --desktop-only) DESKTOP_ONLY=1 ;;
    -h|--help)    usage; exit 0 ;;
    *)            err "unknown option: $arg"; usage; exit 2 ;;
  esac
done

# ---- preflight -------------------------------------------------------------
if [ -z "${HOME_DIR:-}" ] || [ ! -d "$HOME_DIR" ]; then
  err "cannot determine a valid home directory"
  exit 1
fi
if [ ! -f "$REPO_DIR/install.sh" ]; then
  err "repository not found at $REPO_DIR"
  exit 1
fi

info "repository: $REPO_DIR"
info "home:       $HOME_DIR"
[ "$DRY_RUN" -eq 1 ] && warn "dry-run mode: no changes will be made"
echo

# ---- helpers ---------------------------------------------------------------
same_target() {
  # true when $1 is a symlink that already resolves to $2
  [ -L "$1" ] && [ -e "$1" ] && [ "$(readlink -f "$1")" = "$(readlink -f "$2")" ]
}

# Moves $1 to the backup folder, or copies it there if $2 is "copy".
backup_dest() {
  local dest="$1" rel="${1#"$HOME_DIR"/}" target
  if [ "$DRY_RUN" -eq 1 ]; then
    warn "would back up $dest -> $BACKUP_DIR/$rel"
    return
  fi
  mkdir -p "$BACKUP_DIR/$(dirname "$rel")"
  target="$BACKUP_DIR/$rel"
  # If a backup of the same name already exists, make it unique.
  if [ -e "$target" ] || [ -L "$target" ]; then
    target="$target.$RANDOM"
  fi
  if [ "${2:-}" = copy ]; then cp -pL "$dest" "$target"; else mv "$dest" "$target"; fi
  BACKED_UP=$((BACKED_UP + 1))
  warn "backed up $dest -> $target"
}

# Sets src and dest from a mapping; fails if --desktop-only leaves it out.
read_mapping() {
  local src_part dest_part scope
  IFS='|' read -r src_part dest_part scope <<< "$1"
  [ "$DESKTOP_ONLY" -eq 0 ] || [ "$scope" = desktop ] || return 1
  src_rel="$src_part"
  src="$REPO_DIR/$src_part"
  dest="$HOME_DIR/$dest_part"
}

# ---- main loop -------------------------------------------------------------
for mapping in "${MAPPINGS[@]}"; do
  read_mapping "$mapping" || continue

  if [ ! -e "$src" ] && [ ! -L "$src" ]; then
    warn "source missing, skipping: $src_rel"
    SKIPPED=$((SKIPPED + 1))
    continue
  fi

  if same_target "$dest" "$src"; then
    ok "already linked: $dest"
    ALREADY=$((ALREADY + 1))
    continue
  fi

  if [ -e "$dest" ] || [ -L "$dest" ]; then
    backup_dest "$dest"
  fi

  if [ "$DRY_RUN" -eq 1 ]; then
    info "would link: $dest -> $src"
    LINKED=$((LINKED + 1))
    continue
  fi

  if ! mkdir -p "$(dirname "$dest")"; then
    err "cannot create parent directory for $dest"
    ERRORS=$((ERRORS + 1))
    continue
  fi
  if ln -s "$src" "$dest"; then
    ok "linked: $dest -> $src"
    LINKED=$((LINKED + 1))
  else
    err "failed to link $dest"
    ERRORS=$((ERRORS + 1))
  fi
done

# ---- copies ----------------------------------------------------------------
for mapping in "${COPIES[@]}"; do
  read_mapping "$mapping" || continue

  # Earlier versions of this script linked some of these files.
  if same_target "$dest" "$src"; then
    [ "$DRY_RUN" -eq 1 ] || rm "$dest"
  elif [ -e "$dest" ] || [ -L "$dest" ]; then
    ok "keeping your own: $dest"
    ALREADY=$((ALREADY + 1))
    continue
  fi

  if [ "$DRY_RUN" -eq 1 ]; then
    info "would copy: $src_rel -> $dest"
    COPIED=$((COPIED + 1))
  elif mkdir -p "$(dirname "$dest")" && cp "$src" "$dest"; then
    ok "copied: $dest"
    COPIED=$((COPIED + 1))
  else
    err "failed to copy $dest"
    ERRORS=$((ERRORS + 1))
  fi
done

# ---- merges ----------------------------------------------------------------
for mapping in "${MERGES[@]}"; do
  read_mapping "$mapping" || continue

  if [ ! -s "$dest" ]; then
    merged="$(<"$src")"
  elif ! merged="$(jq -s '.[0] * .[1] * .[0]' "$dest" "$src")"; then
    err "cannot add $src_rel to $dest: this needs jq and a valid JSON file"
    ERRORS=$((ERRORS + 1))
    continue
  elif [ "$merged" = "$(jq . "$dest")" ]; then
    ok "already set: $dest"
    ALREADY=$((ALREADY + 1))
    continue
  else
    backup_dest "$dest" copy
  fi

  if [ "$DRY_RUN" -eq 1 ]; then
    info "would add settings: $src_rel -> $dest"
    COPIED=$((COPIED + 1))
  elif mkdir -p "$(dirname "$dest")" && printf '%s\n' "$merged" > "$dest"; then
    ok "added settings: $dest"
    COPIED=$((COPIED + 1))
  else
    err "failed to write $dest"
    ERRORS=$((ERRORS + 1))
  fi
done

# ---- verify ----------------------------------------------------------------
if [ "$DRY_RUN" -eq 0 ]; then
  echo
  info "verifying links..."
  for mapping in "${MAPPINGS[@]}"; do
    read_mapping "$mapping" || continue
    [ ! -e "$src" ] && [ ! -L "$src" ] && continue
    if [ -L "$dest" ] && [ ! -e "$dest" ]; then
      err "broken symlink: $dest"
      ERRORS=$((ERRORS + 1))
    elif ! same_target "$dest" "$src"; then
      err "not correctly linked: $dest"
      ERRORS=$((ERRORS + 1))
    fi
  done
fi

# ---- summary ---------------------------------------------------------------
echo
printf '%sSummary%s\n' "$BLUE" "$RESET"
printf '  linked:      %d\n' "$LINKED"
printf '  copied:      %d\n' "$COPIED"
printf '  already ok:  %d\n' "$ALREADY"
printf '  skipped:     %d\n' "$SKIPPED"
printf '  backed up:   %d\n' "$BACKED_UP"
printf '  errors:      %d\n' "$ERRORS"
if [ "$BACKED_UP" -gt 0 ] && [ "$DRY_RUN" -eq 0 ]; then
  printf '  backup dir:  %s\n' "$BACKUP_DIR"
fi

if [ "$ERRORS" -gt 0 ]; then
  err "finished with $ERRORS error(s)"
  exit 1
fi
ok "done"
