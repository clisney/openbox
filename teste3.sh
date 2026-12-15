cat << 'EOF' > ~/corrigir_desktop.sh
#!/usr/bin/env bash
set -e

export DISPLAY="${DISPLAY:-:0}"

echo "=== 1. Garantindo tint2 e dependências ==="
sudo apt update
sudo apt install -y tint2 conky-all feh

mkdir -p ~/.config/openbox ~/.config/tint2 ~/.config/conky ~/Imagens

if [ ! -f ~/Imagens/wallpaper.png ]; then
    sudo apt install -y imagemagick
    convert -size 1920x1080 gradient:'#082a38-#144c63' ~/Imagens/wallpaper.png
fi

echo "=== 2. Configurando painel superior (top.tint2rc) ==="
cat << 'TINTEOF' > ~/.config/tint2/top.tint2rc
# Fundo 1
rounded = 0
border_width = 0
background_color = #092633 95
border_color = #174b61 100

panel_items = LLLLLSE
panel_size = 100% 34
panel_position = top center horizontal
panel_layer = normal
panel_background_id = 1
font_shadow = 0

# Lançadores
launcher_padding = 8 4 10
launcher_background_id = 1
launcher_icon_theme_override = 0
startup_notifications = 1
launcher_item_app = /usr/share/applications/xfce4-appfinder.desktop
launcher_item_app = /usr/share/applications/xfce4-terminal.desktop
launcher_item_app = /usr/share/applications/firefox-esr.desktop
launcher_item_app = /usr/share/applications/thunar.desktop
launcher_item_app = /usr/share/applications/mousepad.desktop

# Executores (CPU, RAM, IP)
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
TINTEOF

echo "=== 3. Configurando painel inferior (bottom.tint2rc) ==="
cat << 'BOTEHEOF' > ~/.config/tint2/bottom.tint2rc
# Fundo 1
rounded = 0
border_width = 0
background_color = #071e29 95
border_color = #174b61 100

panel_items = PTSC
panel_size = 100% 30
panel_position = bottom center horizontal
panel_layer = normal
panel_background_id = 1

num_desktops = 2
taskbar_mode = multi_desktop
taskbar_padding = 6 2 6
taskbar_name_active_font_color = #ffffff 100
taskbar_name_inactive_font_color = #7ea3b3 80

systray_padding = 6 2 6
systray_icon_size = 18

time1_format = %H:%M
time1_font = Sans Bold 9
time1_font_color = #e6f1f5 100
clock_padding = 12 4
BOTEHEOF

echo "=== 4. Ajustando Conky (sistema.conf) ==="
cat << 'CONKYEOF' > ~/.config/conky/sistema.conf
conky.config = {
    alignment = 'top_right',
    gap_x = 18,
    gap_y = 54,
    own_window = true,
    own_window_type = 'desktop',
    own_window_transparent = true,
    own_window_argb_visual = false,
    double_buffer = true,
    use_xft = true,
    font = 'Sans:size=9',
    default_color = '#d8eaf0',
    color1 = '#7ce0c3',
    update_interval = 2.0,
};

conky.text = [[
${color1}${font Sans:bold:size=10}SISTEMA${font}${color}
${hr 1}
Usuário: ${execi 60 whoami}
Máquina: ${nodename}

${color1}${font Sans:bold:size=9}DISCO${font}${color}
Sistema (/): ${fs_used /} / ${fs_size /}
${fs_bar 6 /}

Home (/home): ${fs_used /home} / ${fs_size /home}
${fs_bar 6 /home}
]];
CONKYEOF

echo "=== 5. Atualizando Openbox autostart ==="
cat << 'AUTOEOF' > ~/.config/openbox/autostart
#!/usr/bin/env bash
feh --bg-fill ~/Imagens/wallpaper.png &
/usr/lib/policykit-1-gnome/polkit-gnome-authentication-agent-1 &
(sleep 1 && tint2 -c ~/.config/tint2/top.tint2rc) &
(sleep 1 && tint2 -c ~/.config/tint2/bottom.tint2rc) &
(sleep 2 && conky -c ~/.config/conky/sistema.conf) &
AUTOEOF
chmod +x ~/.config/openbox/autostart

echo "=== 6. Reiniciando processos na sessão atual ==="
pkill -f tint2 || true
pkill -f conky || true

feh --bg-fill ~/Imagens/wallpaper.png &
tint2 -c ~/.config/tint2/top.tint2rc >/tmp/tint2-top.log 2>&1 &
tint2 -c ~/.config/tint2/bottom.tint2rc >/tmp/tint2-bottom.log 2>&1 &
conky -c ~/.config/conky/sistema.conf >/tmp/conky.log 2>&1 &

sleep 2
echo "Concluído. Logs em /tmp/tint2-top.log, /tmp/tint2-bottom.log e /tmp/conky.log"
EOF

chmod +x ~/corrigir_desktop.sh
~/corrigir_desktop.sh
