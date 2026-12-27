#!/usr/bin/env bash
set -euo pipefail

# The existing desktop already has Hyprland, Waybar, Rofi, Ghostty, Mako,
# Hypridle, awww, btop, and NetworkManager. Ensure the lock screen, dock,
# screenshot helper, detailed resource monitor, and NetworkManager tray applet
# are available.
sudo pacman -S --needed hyprlock nwg-dock-hyprland hyprshot btop network-manager-applet
