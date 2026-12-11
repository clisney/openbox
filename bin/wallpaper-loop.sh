#!/usr/bin/env bash
WALL_DIR="/home/clisney/Imagens/Wallpapers"

while true; do
  mapfile -t FILES < <(find "$WALL_DIR" -maxdepth 1 -type f \( -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.png" -o -iname "*.webp" \) | sort)
  if [ "${#FILES[@]}" -gt 0 ]; then
    for img in "${FILES[@]}"; do
      feh --bg-scale "$img"
      sleep 10
    done
  else
    sleep 10
  fi
done
