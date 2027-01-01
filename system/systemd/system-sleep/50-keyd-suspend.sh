#!/bin/sh
case "${1:-}" in
    pre)
        systemctl stop keyd.service || true
        ;;
    post)
        systemctl start keyd.service || true
        ;;
esac
exit 0
