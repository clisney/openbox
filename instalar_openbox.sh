#!/bin/bash
set -e

echo "=== 1. Atualizando sistema e instalando pacotes ==="
sudo apt update && sudo apt upgrade -y
sudo apt install -y \
  xorg xinit openbox obconf lxappearance \
  tint2 thunar thunar-archive-plugin gvfs-backends \
  pcmanfm feh conky \
  xfce4-terminal mousepad firefox-esr \
  papirus-icon-theme fonts-noto-core python3-pil

echo "=== 2. Criando diretórios e copiando configurações base do Openbox ==="
mkdir -p ~/.config/openbox ~/.config/tint2 ~/.config/conky ~/Imagens/wallpapers
cp -n /etc/xdg/openbox/* ~/.config/openbox/ 2>/dev/null || true

echo "=== 3. Gerando papel de parede azul-petróleo ==="
python3 - << 'PYEOF'
from PIL import Image, ImageDraw
import os

w, h = 1920, 1080
img = Image.new("RGB", (w, h), (18, 56, 78))
draw = ImageDraw.Draw(img)
for y in range(h):
    r = int(16 + (y / h) * 8)
    g = int(52 + (y / h) * 24)
    b = int(74 + (y / h) * 28)
    draw.line([(0, y), (w, y)], fill=(r, g, b))
img.save(os.path.expanduser("~/Imagens/wallpapers/fundo.png"))
PYEOF

echo "=== 4. Configurando painéis (tint2) superior e inferior ==="
cat << 'TINTEOF' > ~/.config/tint2/top.tint2rc
panel_items = LTS
panel_position = top center horizontal
panel_size = 100% 30
panel_background_id = 1
font_shadow = 0

rounded = 0
border_width = 0
background_color = #0f1720 85
border_color = #0f1720 85

launcher_item_app = /usr/share/applications/xfce4-terminal.desktop
launcher_item_app = /usr/share/applications/firefox-esr.desktop
launcher_item_app = /usr/share/applications/thunar.desktop
launcher_item_app = /usr/share/applications/mousepad.desktop
launcher_icon_theme = Papirus
launcher_icon_size = 18

time1_format = %H:%M
time1_font = Noto Sans 9
clock_font_color = #e2e8f0 100
TINTEOF

cat << 'TINTEOF' > ~/.config/tint2/bottom.tint2rc
panel_items = TSC
panel_position = bottom center horizontal
panel_size = 100% 28
panel_background_id = 1

rounded = 0
border_width = 0
background_color = #0b1118 90
border_color = #0b1118 90

taskbar_mode = multi_desktop
taskbar_name_font = Noto Sans Bold 9
taskbar_name_active_color = #ffffff 100
taskbar_name_inactive_color = #94a3b8 100

systray_padding = 4 2 4
systray_icon_size = 16
time1_format = %H:%M
time1_font = Noto Sans Bold 9
clock_font_color = #e2e8f0 100
TINTEOF

echo "=== 5. Configurando widget SISTEMA (conky) ==="
IFACE=$(ip -o -4 route show to default | awk '{print $5}' | head -n1)
[ -z "$IFACE" ] && IFACE="eth0"

cat << CONKYEOF > ~/.config/conky/sistema.conf
conky.config = {
    own_window = true,
    own_window_type = 'desktop',
    own_window_transparent = true,
    own_window_argb_visual = true,
    alignment = 'top_right',
    gap_x = 24,
    gap_y = 60,
    use_xft = true,
    font = 'Noto Sans:size=9',
    default_color = 'e2e8f0',
    update_interval = 2.0,
};

conky.text = [[
\${font Noto Sans:bold:size=10}\${color 7dd3fc}SISTEMA\${color}\${font}
\${hr 1}
Usuário: \${execi 60 whoami}
Máquina: \${nodename}
CPU: \${cpu}%
RAM: \${mem} / \${memmax} (\${memperc}%)
IP: \${addr $IFACE}

\${font Noto Sans:bold:size=9}\${color 7dd3fc}DISCO\${color}\${font}
\${hr 1}
Raiz (/): \${fs_used /} / \${fs_size /}
Home (/home): \${fs_used /home} / \${fs_size /home}
]];
CONKYEOF

echo "=== 6. Configurando autostart e xinitrc ==="
cat << 'AUTOEOF' > ~/.config/openbox/autostart
feh --bg-fill ~/Imagens/wallpapers/fundo.png &
pcmanfm --desktop &
tint2 -c ~/.config/tint2/top.tint2rc &
tint2 -c ~/.config/tint2/bottom.tint2rc &
conky -c ~/.config/conky/sistema.conf &
AUTOEOF
chmod +x ~/.config/openbox/autostart

echo "exec openbox-session" > ~/.xinitrc

echo "=== Concluído! Digite 'startx' para iniciar a interface gráfica. ==="
