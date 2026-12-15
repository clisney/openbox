#!/usr/bin/env bash
set -euo pipefail

INSTALL_PCMANFM=0
if [ "${1:-}" = "--with-desktop-icons" ]; then
  INSTALL_PCMANFM=1
fi

mkdir -p "$HOME/.config/openbox" \
         "$HOME/.config/tint2" \
         "$HOME/.config/conky" \
         "$HOME/.local/share/backgrounds" \
         "$HOME/Desktop"

WALLPAPER="$HOME/.local/share/backgrounds/openbox-petrol.png"

# 1. Opcional: instala pcmanfm para ícones na área de trabalho
if [ "$INSTALL_PCMANFM" -eq 1 ]; then
  if command -v apt-get >/dev/null 2>&1; then
    echo "Instalando pcmanfm para ícones na área de trabalho..."
    sudo apt-get update -qq && sudo apt-get install -y -qq pcmanfm
  fi
fi

# 2. Cria atalhos básicos na área de trabalho (Home, Documentos, Downloads, Lixeira)
cat <<EOF > "$HOME/Desktop/home.desktop"
[Desktop Entry]
Type=Application
Name=Home
Exec=thunar $HOME
Icon=user-home
EOF

cat <<EOF > "$HOME/Desktop/documentos.desktop"
[Desktop Entry]
Type=Application
Name=Documentos
Exec=thunar $HOME/Documentos
Icon=folder-documents
EOF

cat <<EOF > "$HOME/Desktop/downloads.desktop"
[Desktop Entry]
Type=Application
Name=Downloads
Exec=thunar $HOME/Downloads
Icon=folder-download
EOF

cat <<'EOF' > "$HOME/Desktop/lixeira.desktop"
[Desktop Entry]
Type=Application
Name=Lixeira
Exec=thunar trash:///
Icon=user-trash
EOF
chmod +x "$HOME/Desktop/"*.desktop

# 3. Gera papel de parede azul-petróleo escuro
if python3 -c "import PIL" 2>/dev/null; then
  python3 - <<'PY'
from PIL import Image, ImageDraw
import os

w, h = 1920, 1080
img = Image.new("RGB", (w, h), (9, 41, 52))
draw = ImageDraw.Draw(img)

for y in range(h):
    t = y / max(h - 1, 1)
    r = int(8 + 7 * t)
    g = int(38 + 22 * t)
    b = int(49 + 26 * t)
    draw.line([(0, y), (w, y)], fill=(r, g, b))

img.save(os.path.expanduser("~/.local/share/backgrounds/openbox-petrol.png"))
PY
elif command -v convert >/dev/null 2>&1; then
  convert -size 1920x1080 gradient:"#082631-#0f3c4b" "$WALLPAPER"
fi

# 4. Garante 2 áreas de trabalho no Openbox
RC_XML="$HOME/.config/openbox/rc.xml"
if [ ! -f "$RC_XML" ] && [ -f /etc/xdg/openbox/rc.xml ]; then
  cp /etc/xdg/openbox/rc.xml "$RC_XML"
fi

if [ -f "$RC_XML" ]; then
  python3 - <<'PY'
import os, xml.etree.ElementTree as ET

path = os.path.expanduser("~/.config/openbox/rc.xml")
ET.register_namespace("", "http://openbox.org/3.4/rc")
tree = ET.parse(path)
root = tree.getroot()
ns = {"ob": "http://openbox.org/3.4/rc"}

desktops = root.find("ob:desktops", ns)
if desktops is None:
    desktops = ET.SubElement(root, "{http://openbox.org/3.4/rc}desktops")
num = desktops.find("ob:number", ns)
if num is None:
    num = ET.SubElement(desktops, "{http://openbox.org/3.4/rc}number")
num.text = "2"

tree.write(path, encoding="utf-8", xml_declaration=True)
PY
fi

# 5. Script auxiliar para o texto do painel superior (sem tput nem aspas aninhadas)
cat <<'EOF' > "$HOME/.config/tint2/top-status.sh"
#!/usr/bin/env bash
CPU=$(awk '/^cpu / {u=$2+$4; t=$2+$4+$5; print int(u*100/(t>0?t:1))}' /proc/stat 2>/dev/null || echo 0)
RAM_INFO=$(free -h 2>/dev/null | awk '/^Mem:/ {printf "%s / %s", $3, $2}')
RAM_PCT=$(free 2>/dev/null | awk '/^Mem:/ {printf "%.0f%%", ($2>0?$3*100/$2:0)}')
IP=$(ip -4 route get 1.1.1.1 2>/dev/null | awk '/src/ {print $7; exit}')
[ -z "$IP" ] && IP=$(hostname -I 2>/dev/null | awk '{print $1}')
if [ -n "$IP" ]; then
  NET="Online ●"
else
  NET="Offline ○"
  IP="sem IP"
fi

printf "  Aplicativos   |   Terminal   |   Navegador de Web   |   Arquivo   |   Editor de texto          CPU: %s%%   |   RAM: %s (%s)   |   %s   |   IP: %s  " \
  "$CPU" "$RAM_INFO" "$RAM_PCT" "$NET" "$IP"
EOF
chmod +x "$HOME/.config/tint2/top-status.sh"

# 6. Painel superior (tint2)
cat <<EOF > "$HOME/.config/tint2/tint2-top.tint2rc"
rounded = 0
border_width = 1
background_color = #0c222b 85
border_color = #1e3e4b 75

panel_items = E
panel_size = 100% 30
panel_position = top center horizontal
panel_layer = bottom
panel_background_id = 1
font_shadow = 0

execp = new
execp_command = $HOME/.config/tint2/top-status.sh
execp_interval = 3
execp_font = Sans 9
execp_font_color = #dce7ec 100
execp_background_id = 0
execp_lclick_command = xfce4-appfinder 2>/dev/null || xfce4-terminal
execp_has_icon = 0
EOF

# 7. Painel inferior (tint2)
cat <<'EOF' > "$HOME/.config/tint2/tint2-bottom.tint2rc"
rounded = 0
border_width = 1
background_color = #0c222b 85
border_color = #1e3e4b 75

panel_items = S:T:C
panel_size = 100% 28
panel_position = bottom center horizontal
panel_layer = bottom
panel_background_id = 1
font_shadow = 0

pager_mode = multi
pager_padding = 6 2 4
pager_background_id = 0
pager_active_background_id = 0
pager_font = Sans Bold 9
pager_font_color = #9ab0b9 100
pager_active_font_color = #ffffff 100

taskbar_mode = single_desktop
taskbar_padding = 4 2 4
taskbar_background_id = 0
taskbar_text = 1
taskbar_icon = 1
taskbar_centered = 0
taskbar_font = Sans 9
taskbar_font_color = #cfdbe0 100

time1_format = %H:%M
time1_font = Sans Bold 9
clock_font_color = #e6eff2 100
clock_padding = 10 2
clock_background_id = 0
EOF

# 8. Conky lateral direito
cat <<'EOF' > "$HOME/.config/conky/conky.conf"
conky.config = {
    own_window = true,
    own_window_type = 'desktop',
    own_window_transparent = false,
    own_window_argb_visual = true,
    own_window_argb_value = 175,
    own_window_colour = '0c232c',
    own_window_hints = 'undecorated,below,sticky,skip_taskbar,skip_pager',
    double_buffer = true,
    update_interval = 3.0,
    alignment = 'top_right',
    gap_x = 18,
    gap_y = 48,
    minimum_width = 230,
    maximum_width = 250,
    draw_shades = false,
    draw_outline = false,
    draw_borders = true,
    border_width = 1,
    default_color = 'dce7ec',
    default_outline_color = '1d4250',
    use_xft = true,
    font = 'DejaVu Sans:size=9',
};

conky.text = [[
${font DejaVu Sans:bold:size=10}  SISTEMA${font}
${hr 1}
Usuário: ${execi 3600 whoami}
Máquina: ${nodename}

${font DejaVu Sans:bold:size=9}HDD${font}
${hr 1}
• Sistema (/):
  ${fs_used /} / ${fs_size /} (${fs_used_perc /}%)
  ${fs_bar 6 /}

• Home (/home):
  ${fs_used /home} / ${fs_size /home} (${fs_used_perc /home}%)
  ${fs_bar 6 /home}
]];
EOF

# 9. Autostart do Openbox
cat <<'EOF' > "$HOME/.config/openbox/autostart"
if command -v lxpolkit >/dev/null 2>&1; then
    lxpolkit &
elif [ -x /usr/lib/policykit-1-gnome/polkit-gnome-authentication-agent-1 ]; then
    /usr/lib/policykit-1-gnome/polkit-gnome-authentication-agent-1 &
fi

if [ -f "$HOME/.local/share/backgrounds/openbox-petrol.png" ]; then
    feh --no-fehbg --bg-fill "$HOME/.local/share/backgrounds/openbox-petrol.png" &
else
    xsetroot -solid "#092934" &
fi

if command -v pcmanfm >/dev/null 2>&1; then
    killall -q pcmanfm 2>/dev/null || true
    (sleep 0.4 && pcmanfm --desktop &)
fi

killall -q tint2 2>/dev/null || true
(sleep 0.6 && tint2 -c "$HOME/.config/tint2/tint2-top.tint2rc") &
(sleep 0.8 && tint2 -c "$HOME/.config/tint2/tint2-bottom.tint2rc") &

killall -q conky 2>/dev/null || true
(sleep 1.0 && conky -c "$HOME/.config/conky/conky.conf") &
EOF
chmod +x "$HOME/.config/openbox/autostart"

echo "Configuração salva com sucesso."
