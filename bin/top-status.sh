#!/usr/bin/env bash
USER_NAME=$(whoami)

CPU_IDLE=$(awk '/^cpu / {print $5}' /proc/stat)
CPU_TOTAL=$(awk '/^cpu / {sum=0; for(i=2;i<=NF;i++) sum+=$i; print sum}' /proc/stat)
sleep 0.3
CPU_IDLE2=$(awk '/^cpu / {print $5}' /proc/stat)
CPU_TOTAL2=$(awk '/^cpu / {sum=0; for(i=2;i<=NF;i++) sum+=$i; print sum}' /proc/stat)
CPU_PCT=$(echo "scale=0; (1 - ($CPU_IDLE2 - $CPU_IDLE) / ($CPU_TOTAL2 - $CPU_TOTAL)) * 100" | bc 2>/dev/null || echo "0")

RAM_INFO=$(free -m | awk '/^Mem:/ { used=$3; total=$2; if (used=="") used=$2-$4; printf "%.1f/%.1fGB", used/1024, total/1024 }')
HD_INFO=$(df -BG / | awk 'NR==2 {gsub(/G/,"GB",$4); gsub(/G/,"GB",$2); printf "%s/%s livre", $4, $2}')
IP_ADDR=$(ip -4 -o addr show scope global | awk '{split($4,a,"/"); print a[1]; exit}')
[ -n "$IP_ADDR" ] && NET_INFO="Online ($IP_ADDR)" || NET_INFO="Offline"

echo "User: $USER_NAME | CPU: ${CPU_PCT}% | RAM: $RAM_INFO | HD: $HD_INFO | $NET_INFO"
