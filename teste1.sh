#!/usr/bin/env bash
set -euo pipefail

mkdir -p "$HOME/.config/openbox" \
         "$HOME/.config/tint2" \
         "$HOME/.config/conky" \
         "$HOME/.config/pcmanfm/default" \
         "$HOME/.local/share/backgrounds"

# 1. Garante pcmanfm e xdg-user-dirs instalados
if ! command -v pcmanfm >/dev/null 2>&1 || ! command -v xdg-user-dir >/dev/null 2>&1; then
  echo "Instalando pcmanfm e xdg-user-dirs..."
  sudo apt-get update -qq
  sudo apt-get install -y -qq pcmanfm xdg-user-dirs
fi

xdg-user-dirs-update 2>/dev/null || true
DESKTOP_DIR="$(xdg-user-dir DESKTOP 2>/dev/null || echo "$HOME/Desktop")"
DOCS_DIR="$(xdg-user-dir DOCUMENTS 2>/dev/null || echo "$HOME/Documentos")"
DOWN_DIR="$(xdg-user-dir DOWNLOAD 2>/dev/null || echo "$HOME/Downloads")"
mkdir -p "$DESKTOP_DIR" "$DOCS_DIR" "$DOWN_DIR"

WALLPAPER="$HOME/.local/share/backgrounds/openbox-petrol.png"

# 2. Gera papel de parede azul-petróleo escuro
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

# 3. Configura pcmanfm para mostrar apenas os ícones com cor de fundo azul-petróleo
cat <<EOF > "$HOME/.config/pcmanfm/default/desktop-items-0.conf"
[*]
wallpaper_mode=color
wallpaper_common=1
desktop_bg=#092934
desktop_fg=#e6eff2
desktop_shadow=#05171e
desktop_font=Sans 9
show_wm_menu=0
sort=mtime;ascending;
show_documents=0
show_trash=0
show_mounts=0
EOF

# Remove arquivos antigos numerados que causavam nomes truncados
rm -f "$DESKTOP_DIR"/01-*.desktop "$DESKTOP_DIR"/02-*.desktop "$DESKTOP_DIR"/03-*.desktop "$DESKTOP_DIR"/04-*.desktop \
      "$DESKTOP_DIR/home.desktop" "$DESKTOP_DIR/documentos.desktop" "$DESKTOP_DIR/downloads.desktop" "$DESKTOP_DIR/lixeira.desktop"

cat <<EOF > "$DESKTOP_DIR/Home.desktop"
[Desktop Entry]
Version=1.0
Type=Application
Name=Home
Comment=Pasta pessoal
Exec=thunar "$HOME"
Icon=folder-home
Terminal=false
Categories=System;FileManager;
EOF

cat <<EOF > "$DESKTOP_DIR/Documentos.desktop"
[Desktop Entry]
Version=1.0
Type=Application
Name=Documentos
Comment=Documentos
Exec=thunar "$DOCS_DIR"
Icon=folder-documents
Terminal=false
Categories=System;FileManager;
EOF

cat <<EOF > "$DESKTOP_DIR/Downloads.desktop"
[Desktop Entry]
Version=1.0
Type=Application
Name=Downloads
Comment=Downloads
Exec=thunar "$DOWN_DIR"
Icon=folder-downloads
Terminal=false
Categories=System;FileManager;
EOF

cat <<'EOF' > "$DESKTOP_DIR/Lixeira.desktop"
[Desktop Entry]
Version=1.0
Type=Application
Name=Lixeira
Comment=Lixeira
Exec=thunar trash:///
Icon=user-trash
Terminal=false
Categories=System;FileManager;
EOF

chmod +x "$DESKTOP_DIR/Home.desktop" "$DESKTOP_DIR/Documentos.desktop" "$DESKTOP_DIR/Downloads.desktop" "$DESKTOP_DIR/Lixeira.desktop"

if command -v gio >/dev/null 2>&1; then
  for f in "$DESKTOP_DIR/Home.desktop" "$DESKTOP_DIR/Documentos.desktop" "$DESKTOP_DIR/Downloads.desktop" "$DESKTOP_DIR/Lixeira.desktop"; do
    gio set "$f" metadata::trusted true 2>/dev/null || true
  done
fi

# 4. Garante 2 áreas de trabalho no Openbox rc.xml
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

# 5. Script leve para o texto do painel superior (compatível com sh / tint2)
cat <<'EOF' > "$HOME/.config/tint2/top-bar-text.sh"
#!/bin/sh
CPU=$(awk '/^cpu / {u=$2+$4; t=$2+$4+$5; printf "%d", (t>0 ? u*100/t : 0)}' /proc/stat 2>/dev/null)
[ -z "$CPU" ] && CPU=0

RAM_USED=$(awk '/^MemTotal:/ {t=$2} /^MemAvailable:/ {a=$2} END {if (t>0) printf "%.1f", (t-a)/1048576; else print "0.0"}' /proc/meminfo 2>/dev/null)
RAM_TOT=$(awk '/^MemTotal:/ {if ($2>0) printf "%.1f", $2/1048576; else print "0.0"}' /proc/meminfo 2>/dev/null)
RAM_PCT=$(awk '/^MemTotal:/ {t=$2} /^MemAvailable:/ {a=$2} END {if (t>0) printf "%d%%", ((t-a)*100)/t; else print "0%"}' /proc/meminfo 2>/dev/null)

IP=$(ip -4 route get 1.1.1.1 2>/dev/null | awk '/src/ {print $7; exit}')
if [ -z "$IP" ]; then
  IP=$(hostname -I 2>/dev/null | awk '{print $1}')
fi

if [ -n "$IP" ]; then
  NET="Online"
else
  NET="Offline"
  IP="sem IP"
fi

printf "  Aplicativos   |   Terminal   |   Navegador de Web   |   Arquivo   |   Editor de texto          CPU: %s%%   |   RAM: %s GiB / %s GiB (%s)   |   %s   |   IP: %s  " \
  "$CPU" "$RAM_USED" "$RAM_TOT" "$RAM_PCT" "$NET" "$IP"
EOF
chmod +x "$HOME/.config/tint2/top-bar-text.sh"

# 6. Painel superior (tint2) — único executor E para evitar bugs de múltiplos E
cat <<EOF > "$HOME/.config/tint2/tint2-top.tint2rc"
rounded = 0
border_width = 1
background_color = #0c222b 92
border_color = #1e3e4b 80

panel_items = E
panel_size = 100% 30
panel_position = top center horizontal
panel_layer = bottom
panel_background_id = 1
font_shadow = 0

execp = new
execp_name = top_status
execp_command = $HOME/.config/tint2/top-bar-text.sh
execp_interval = 3
execp_has_icon = 0
execp_cache_icon = 0
execp_continuous = 0
execp_markup = 0
execp_lclick_command = xfce4-appfinder 2>/dev/null || xfce4-terminal
execp_font = Sans 9
execp_font_color = #dce7ec 100
execp_padding = 8 0
execp_background_id = 0
execp_centered = 0
EOF

# 7. Painel inferior (tint2)
cat <<'EOF' > "$HOME/.config/tint2/tint2-bottom.tint2rc"
rounded = 0
border_width = 1
background_color = #0c222b 92
border_color = #1e3e4b 80

panel_items = STC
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

# 8. Conky lateral direito (visível acima do fundo do desktop)
cat <<'EOF' > "$HOME/.config/conky/conky.conf"
conky.config = {
    own_window = true,
    own_window_type = 'normal',
    own_window_transparent = false,
    own_window_argb_visual = true,
    own_window_argb_value = 185,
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

# 9. Autostart do Openbox (ordem correta: fundo -> pcmanfm -> painéis -> conky)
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

killall -q pcmanfm 2>/dev/null || true
(sleep 0.4 && pcmanfm --desktop &)

killall -q tint2 2>/dev/null || true
(sleep 0.7 && tint2 -c "$HOME/.config/tint2/tint2-top.tint2rc") &
(sleep 0.9 && tint2 -c "$HOME/.config/tint2/tint2-bottom.tint2rc") &

killall -q conky 2>/dev/null || true
(sleep 1.2 && conky -c "$HOME/.config/conky/conky.conf") &
EOF
chmod +x "$HOME/.config/openbox/autostart"

echo "Configuração concluída com sucesso."
