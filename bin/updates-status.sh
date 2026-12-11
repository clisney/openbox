#!/usr/bin/env bash
CACHE_FILE="/tmp/apt_updates_count"

if [ ! -f "$CACHE_FILE" ] || [ $(( $(date +%s) - $(stat -c %Y "$CACHE_FILE" 2>/dev/null || echo 0) )) -gt 900 ]; then
  (apt-get -s upgrade 2>/dev/null | grep -c '^Inst ' > "$CACHE_FILE") &
fi

COUNT=$(cat "$CACHE_FILE" 2>/dev/null || echo "0")
printf "%s UPDATES //  |  |  " "$COUNT"
