cat << 'EOF' > ~/.config/tint2/top.tint2rc
panel_items = LLLLLLSE
panel_size = 100% 34
panel_position = top center horizontal
panel_layer = normal
panel_background_id = 1
font_shadow = 0

rounded = 0
border_width = 0
background_color = #092633 95
border_color = #174b61 100

# Lançadores à esquerda
launcher_padding = 8 4 10
launcher_background_id = 0
launcher_icon_theme_override = 0
startup_notifications = 1

launcher_item_app = /usr/share/applications/xfce4-appfinder.desktop
launcher_item_app = /usr/share/applications/xfce4-terminal.desktop
launcher_item_app = /usr/share/applications/firefox-esr.desktop
launcher_item_app = /usr/share/applications/thunar.desktop
launcher_item_app = /usr/share/applications/mousepad.desktop

# Executores (Executor 1 = CPU, Executor 2 = RAM, Executor 3 = Status/IP)
execp = new
execp_command = awk '/^cpu / {u=$2+$4; t=$2+$4+$5; if (NR==1){pu=u; pt=t} } END {printf "CPU: %.0f%%", (u-pu)*100/((t-pt)?(t-pt):1)}' /proc/stat
execp_interval = 2
execp_font = Sans 9
execp_font_color = #e6f1f5 100
execp_padding = 10 4

execp = new
execp_command = free -h | awk '/^Mem:/ {printf "RAM: %s / %s", $3, $2}'
execp_interval = 3
execp_font = Sans 9
execp_font_color = #e6f1f5 100
execp_padding = 10 4

execp = new
execp_command = IP=$(hostname -I | awk '{print $1}'); if [ -n "$IP" ]; then echo "Online  |  IP: $IP"; else echo "Offline"; fi
execp_interval = 5
execp_font = Sans 9
execp_font_color = #7ce0c3 100
execp_padding = 10 4
EOF
