#!/usr/bin/env bash
# FETCH panel: runs the 3D Arch logo with a dashboard-specific fetch config.
set -u

DASH_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/hyprdash"
FETCH_BIN="${FETCH_BIN:-$HOME/.local/bin/fetch}"

# Use an isolated HOME so the dashboard does not change the user's normal
# ~/.config/fetch/config. The wrapper passes the logo/fields explicitly.
export HOME="$DASH_DIR/fetchhome"

trap 'exit 0' TERM INT HUP

if ! command -v "$FETCH_BIN" >/dev/null 2>&1; then
    clear
    printf '\033[31m▌ fetch not found at %s\033[0m\n' "$FETCH_BIN"
    printf 'Install it in ~/.local/bin or set FETCH_BIN.\n'
    sleep 5
    exit 1
fi

while true; do
    rows=24
    cols=90
    if read -r r c < <(stty size 2>/dev/null); then
        rows="${r:-24}"
        cols="${c:-90}"
    fi
    [ "$rows" -lt 10 ] && rows=24
    [ "$cols" -lt 20 ] && cols=90

    h=$((rows - 1))
    [ "$h" -lt 20 ] && h=20

    if [ "$cols" -ge 130 ]; then
        size=1.5
    elif [ "$cols" -ge 105 ]; then
        size=1.35
    elif [ "$cols" -ge 85 ]; then
        size=1.2
    else
        size=1.05
    fi

    nice -n 10 "$FETCH_BIN" \
        -l arch \
        --shading-mode sextants \
        --frames 0 \
        --height "$h" \
        --size "$size" \
        --speed 0.7
    sleep 2
done
