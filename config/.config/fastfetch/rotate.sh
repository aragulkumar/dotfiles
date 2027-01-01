#!/usr/bin/env bash
CONF="$HOME/.config/fastfetch"
STATE="$CONF/.rotate_state"

# Built-in logos. See all names with: fastfetch --list-logos
LOGOS=(arch ubuntu fedora debian gentoo nixos void endeavouros manjaro kali)

# Any images you drop in ~/.config/fastfetch/logos/ are added automatically
shopt -s nullglob
IMAGES=("$CONF"/logos/*.{png,jpg,jpeg,webp})
ITEMS=("${LOGOS[@]}" "${IMAGES[@]}")
N=${#ITEMS[@]}

# Lock so several terminals opened together each get a different logo
exec 9>"$STATE.lock"
flock 9
i=$(cat "$STATE" 2>/dev/null)
[[ $i =~ ^[0-9]+$ ]] || i=0
i=$(( i % N ))
echo $(( (i + 1) % N )) > "$STATE"
flock -u 9

item="${ITEMS[$i]}"
cols=$(tput cols 2>/dev/null || echo 80)

# Narrow terminal (split panes, tiled windows): hide the logo
if (( cols < 70 )); then
  exec fastfetch --logo none
fi

if [[ -f "$item" ]]; then
  if [[ -n "$KITTY_WINDOW_ID" ]]; then type=kitty-direct; else type=chafa; fi
  exec fastfetch --logo-type "$type" --logo "$item" --logo-width 28 --logo-height 14
else
  # Small logo in medium-width terminals, full logo in wide ones
  if (( cols < 100 )); then
    exec fastfetch --logo "$item" --logo-type small
  else
    exec fastfetch --logo "$item"
  fi
fi
