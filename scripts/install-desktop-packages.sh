#!/usr/bin/env bash
set -euo pipefail

# The existing desktop already has Hyprland, Waybar, Rofi, Ghostty, Mako,
# Hypridle, and awww. These are the two selected additions for lock and dock.
sudo pacman -S --needed hyprlock nwg-dock-hyprland
