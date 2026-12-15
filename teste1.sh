#!/usr/bin/env bash
set -euo pipefail

mkdir -p "$HOME/.config/openbox" \
         "$HOME/.config/tint2" \
         "$HOME/.config/conky" \
         "$HOME/.config/pcmanfm/default" \
         "$HOME/.local/share/backgrounds"

# 1. Instala pcmanfm e xdg-user-dirs se ainda não estiverem instalados (para ícones no desktop)
if ! command -v pcmanfm >/dev/null 2>&1 || ! command -v xdg-user-dir >/dev/null 2>&1; then
  echo "Instalando pcmanfm e xdg-user-dirs para exibir os ícones da área de trabalho..."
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

# 3. Configura o pcmanfm --desktop (papel de parede + ícones da área de trabalho)
cat <<EOF > "$HOME/.config/pcmanfm/default/desktop-items-0.conf"
[*]
wallpaper_mode=stretch
wallpaper_common=1
wallpaper=$WALLPAPER
desktop_bg=#092934
desktop_fg=#dce7ec
desktop_shadow=#000000
desktop_font=Sans 9
show_wm_menu=0
sort=mtime;ascending;
show_documents=0
show_trash=0
show_mounts=0
EOF

# Cria os 4 atalhos no diretório real da área de trabalho (xdg-user-dir DESKTOP)
rm -f "$DESKTOP_DIR/home.desktop" "$DESKTOP_DIR/documentos.desktop" "$DESKTOP_DIR/downloads.desktop" "$DESKTOP_DIR/lixeira.desktop"

cat <<EOF > "$DESKTOP_DIR/01-home.desktop"
[Desktop Entry]
Type=Application
Name=Home
Exec=thunar "$HOME"
Icon=user-home
EOF

cat <<EOF > "$DESKTOP_DIR/02-documentos.desktop"
[Desktop Entry]
Type=Application
Name=Documentos
Exec=thunar "$DOCS_DIR"
Icon=folder-documents
EOF

cat <<EOF > "$DESKTOP_DIR/03-downloads.desktop"
[Desktop Entry]
Type=Application
Name=Downloads
Exec=thunar "$DOWN_DIR"
Icon=folder-download
EOF

cat <<'EOF' > "$DESKTOP_DIR/04-lixeira.desktop"
[Desktop Entry]
Type=Application
Name=Lixeira
Exec=thunar trash:///
Icon=user-trash
EOF
chmod +x "$DESKTOP_DIR/"*.desktop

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

# 5. Scripts auxiliares simples para o painel superior
cat <<'EOF' > "$HOME/.config/tint2/top-left.sh"
#!/bin/sh
printf "  Aplicativos   |   Terminal   |   Navegador de Web   |   Arquivo   |   Editor de texto"
EOF

cat <<'EOF' > "$HOME/.config/tint2/top-right.sh"
#!/bin/sh
CPU=$(awk '/^cpu / {u=$2+$4; t=$2+$4+$5; printf "%d", (t>0 ? u*100/t : 0)}' /proc/stat 2>/dev/null)
[ -z "$CPU" ] && CPU=0
RAM_INFO=$(free -h 2>/dev/null | awk '/^Mem:/ {printf "%s / %s", $3, $2}')
RAM_PCT=$(free 2>/dev/null | awk '/^Mem:/ {printf "%.0f%%", ($2>0 ? $3*100/$2 : 0)}')
IP=$(ip -4 route get 1.1.1.1 2>/dev/null | awk '/src/ {print $7; exit}')
[ -z "$IP" ] && IP=$(hostname -I 2>/dev/null | awk '{print $1}')
if [ -n "$IP" ]; then
  NET="Online ●"
else
  NET="Offline ○"
  IP="sem IP"
fi
printf "CPU: %s%%   |   RAM: %s (%s)   |   %s   |   IP: %s  " "$CPU" "$RAM_INFO" "$RAM_PCT" "$NET" "$IP"
EOF
chmod +x "$HOME/.config/tint2/top-left.sh" "$HOME/.config/tint2/top-right.sh"

# 6. Painel superior (tint2) — NOTE: panel_items = EE (sem dois-pontos!)
cat <<EOF > "$HOME/.config/tint2/tint2-top.tint2rc"
rounded = 0
border_width = 1
background_color = #0c222b 92
border_color = #1e3e4b 80

panel_items = EE
panel_size = 100% 30
panel_position = top center horizontal
panel_layer = bottom
panel_background_id = 1
font_shadow = 0

# Executor 1: Atalhos à esquerda
execp = new
execp_command = $HOME/.config/tint2/top-left.sh
execp_interval = 0
execp_has_icon = 0
execp_cache_icon = 0
execp_continuous = 0
execp_markup = 0
execp_lclick_command = xfce4-appfinder 2>/dev/null || xfce4-terminal
execp_font = Sans 9
execp_font_color = #dce7ec 100
execp_padding = 6 0
execp_background_id = 0
execp_centered = 0

# Executor 2: Status à direita
execp = new
execp_command = $HOME/.config/tint2/top-right.sh
execp_interval = 3
execp_has_icon = 0
execp_cache_icon = 0
execp_continuous = 0
execp_markup = 0
execp_font = Sans 9
execp_font_color = #dce7ec 100
execp_padding = 6 0
execp_background_id = 0
execp_centered = 0
EOF

# 7. Painel inferior (tint2) — NOTE: panel_items = STC (sem dois-pontos!)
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

# Áreas de trabalho (S)
pager_mode = multi
pager_padding = 6 2 4
pager_background_id = 0
pager_active_background_id = 0
pager_font = Sans Bold 9
pager_font_color = #9ab0b9 100
pager_active_font_color = #ffffff 100

# Janelas abertas (T)
taskbar_mode = single_desktop
taskbar_padding = 4 2 4
taskbar_background_id = 0
taskbar_text = 1
taskbar_icon = 1
taskbar_centered = 0
taskbar_font = Sans 9
taskbar_font_color = #cfdbe0 100

# Relógio (C)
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

killall -q pcmanfm 2>/dev/null || true
(sleep 0.4 && pcmanfm --desktop &)

killall -q tint2 2>/dev/null || true
(sleep 0.6 && tint2 -c "$HOME/.config/tint2/tint2-top.tint2rc") &
(sleep 0.8 && tint2 -c "$HOME/.config/tint2/tint2-bottom.tint2rc") &

killall -q conky 2>/dev/null || true
(sleep 1.0 && conky -c "$HOME/.config/conky/conky.conf") &
EOF
chmod +x "$HOME/.config/openbox/autostart"

echo "Configuração concluída. Diretório de ícones usado: $DESKTOP_DIR"
