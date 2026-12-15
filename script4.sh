cat << 'EOF' > ~/.config/openbox/autostart
# Papel de parede
feh --bg-fill ~/Imagens/wallpaper.png &

# Agente de autenticação gráfico
/usr/lib/policykit-1-gnome/polkit-gnome-authentication-agent-1 &

# Painel superior (atalhos + métricas) e painel inferior (workspaces + relógio)
tint2 -c ~/.config/tint2/top.tint2rc &
tint2 -c ~/.config/tint2/bottom.tint2rc &

# Widget de sistema à direita
conky -c ~/.config/conky/sistema.conf &
EOF

chmod +x ~/.config/openbox/autostart
