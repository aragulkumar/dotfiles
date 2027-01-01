#!/usr/bin/env bash
# Keeps a Python telemetry panel alive if it ever exits unexpectedly.
set -u

script="${1:?usage: panel-runner.sh <panel.py>}"
# A bare name means the panel next to this script.
case "$script" in
    */*) ;;
    *) script="$(cd -- "$(dirname -- "$0")" && pwd)/$script" ;;
esac
trap 'exit 0' TERM INT HUP

while true; do
    python3 "$script"
    rc=$?
    clear
    printf '\033[31m▌ PANEL CRASHED (exit %s)\033[0m\n' "$rc"
    printf 'Restarting in 3 seconds...\n'
    sleep 3
    clear
done
