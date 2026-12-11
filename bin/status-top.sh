#!/usr/bin/env bash

usuario="$USER"

# Uso aproximado de CPU em 0.5s
cpu_idle=$(LC_ALL=C top -bn2 -d 0.5 | awk '/%Cpu\(s\):/ {print $8}' | tail -n1)
cpu_pct=$(awk -v idle="${cpu_idle:-100}" 'BEGIN { printf "%.0f%%", (100 - idle) }')

# RAM usada / total em GB
ram_info=$(LC_ALL=C free -h | awk '/^Mem:/ {
  gsub(/Gi/, "GB", $3); gsub(/Gi/, "GB", $2);
  printf "%s/%s", $3, $2
}')

# Espaço livre / total da partição raiz (/)
hd_info=$(LC_ALL=C df -h / | awk 'NR==2 {
  gsub(/G/, "GB", $4); gsub(/G/, "GB", $2);
  printf "%s/%s livre", $4, $2
}')

# IP local e estado de rede
ip_addr=$(hostname -I 2>/dev/null | awk '{print $1}')
if [ -n "$ip_addr" ]; then
  net_info="Online ($ip_addr)"
else
  net_info="Offline"
fi

echo "User: $usuario | CPU: $cpu_pct | RAM: $ram_info | HD: $hd_info | $net_info"
