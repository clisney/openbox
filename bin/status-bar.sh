#!/usr/bin/env bash

USER_NAME=$(whoami)

# CPU usando /proc/stat e bc
CPU_IDLE=$(awk '/^cpu / {print $5}' /proc/stat)
CPU_TOTAL=$(awk '/^cpu / {sum=0; for(i=2;i<=NF;i++) sum+=$i; print sum}' /proc/stat)
sleep 0.3
CPU_IDLE2=$(awk '/^cpu / {print $5}' /proc/stat)
CPU_TOTAL2=$(awk '/^cpu / {sum=0; for(i=2;i<=NF;i++) sum+=$i; print sum}' /proc/stat)
CPU_PCT=$(echo "scale=0; (1 - ($CPU_IDLE2 - $CPU_IDLE) / ($CPU_TOTAL2 - $CPU_TOTAL)) * 100" | bc 2>/dev/null || echo "0")

# RAM usando free (do pacote procps)
RAM_INFO=$(free -h | awk '/^Mem:/ {gsub(/Gi/,"GB",$2); gsub(/Gi/,"GB",$3); printf "%s/%s", $3, $2}')

# HD livre na raiz (/)
HD_INFO=$(df -BG / | awk 'NR==2 {gsub(/G/,"GB",$4); gsub(/G/,"GB",$2); printf "%s/%s livre", $4, $2}')

# IP local usando iproute2
IP_ADDR=$(ip -4 -o addr show scope global | awk '{split($4,a,"/"); print a[1]; exit}')
if [ -n "$IP_ADDR" ]; then
  NET_INFO="Online ($IP_ADDR)"
else
  NET_INFO="Offline"
fi

echo "User: $USER_NAME | CPU: ${CPU_PCT}% | RAM: $RAM_INFO | HD: $HD_INFO | $NET_INFO"
