#!/usr/bin/env bash
set -euo pipefail

mkdir -p "$HOME/.config/openbox" \
         "$HOME/.config/tint2" \
         "$HOME/.config/conky" \
         "$HOME/.config/pcmanfm/default" \
         "$HOME/.config/gtk-3.0" \
         "$HOME/.local/share/applications" \
         "$HOME/.local/share/backgrounds"

DOCS_DIR="$HOME/Documentos"
[ -d "$HOME/Documents" ] && DOCS_DIR="$HOME/Documents"
DOWN_DIR="$HOME/Downloads"
WALLPAPER="$HOME/.local/share/backgrounds/openbox-petrol.png"

DESKTOP_DIR="$HOME/Desktop"
if [ -d "$HOME/Área de trabalho" ]; then
  DESKTOP_DIR="$HOME/Área de trabalho"
elif [ -d "$HOME/Área de Trabalho" ]; then
  DESKTOP_DIR="$HOME/Área de Trabalho"
fi
mkdir -p "$DESKTOP_DIR" "$DOCS_DIR" "$DOWN_DIR"

# 1. Instala apenas pasystray e wmctrl se ainda não estiverem instalados (sem pacotes de rede)
MISSING_PKGS=""
for pkg in pasystray wmctrl; do
  if ! dpkg -s "$pkg" >/dev/null 2>&1; then
    MISSING_PKGS="$MISSING_PKGS $pkg"
  fi
done
if [ -n "$MISSING_PKGS" ]; then
  echo "Instalando pacotes:$MISSING_PKGS"
  sudo apt-get update -qq
  # shellcheck disable=SC2086
  sudo apt-get install -y -qq $MISSING_PKGS || true
fi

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

# 3. Cria os 5 lançadores clicáveis da barra superior
cat <<'EOF' > "$HOME/.local/share/applications/ob-aplicativos.desktop"
[Desktop Entry]
Type=Application
Name=Aplicativos
Exec=sh -c 'xfce4-appfinder 2>/dev/null || xfce4-terminal -e "sh -c '\''compgen -c | sort -u | less'\''"'
Icon=applications-other
Terminal=false
EOF

cat <<'EOF' > "$HOME/.local/share/applications/ob-terminal.desktop"
[Desktop Entry]
Type=Application
Name=Terminal
Exec=xfce4-terminal
Icon=utilities-terminal
Terminal=false
EOF

cat <<'EOF' > "$HOME/.local/share/applications/ob-navegador.desktop"
[Desktop Entry]
Type=Application
Name=Navegador de Web
Exec=sh -c 'for b in chromium google-chrome firefox epiphany x-www-browser sensible-browser; do if command -v "$b" >/dev/null 2>&1; then exec "$b"; fi; done; xfce4-terminal'
Icon=web-browser
Terminal=false
EOF

cat <<'EOF' > "$HOME/.local/share/applications/ob-arquivo.desktop"
[Desktop Entry]
Type=Application
Name=Arquivo
Exec=sh -c 'if command -v pcmanfm >/dev/null 2>&1; then exec pcmanfm; else exec thunar; fi'
Icon=system-file-manager
Terminal=false
EOF

cat <<'EOF' > "$HOME/.local/share/applications/ob-editor.desktop"
[Desktop Entry]
Type=Application
Name=Editor de texto
Exec=mousepad
Icon=accessories-text-editor
Terminal=false
EOF

chmod +x "$HOME/.local/share/applications/ob-"*.desktop

# 4. Cria os 4 atalhos na área de trabalho (Home, Documentos, Downloads, Lixeira)
rm -f "$DESKTOP_DIR"/01-*.desktop "$DESKTOP_DIR"/02-*.desktop "$DESKTOP_DIR"/03-*.desktop "$DESKTOP_DIR"/04-*.desktop \
      "$DESKTOP_DIR/home.desktop" "$DESKTOP_DIR/documentos.desktop" "$DESKTOP_DIR/downloads.desktop" "$DESKTOP_DIR/lixeira.desktop"

cat <<EOF > "$DESKTOP_DIR/Home.desktop"
[Desktop Entry]
Version=1.0
Type=Application
Name=Home
Comment=Pasta pessoal
Exec=sh -c 'if command -v pcmanfm >/dev/null 2>&1; then exec pcmanfm "$HOME"; else exec thunar "$HOME"; fi'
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
Exec=sh -c 'if command -v pcmanfm >/dev/null 2>&1; then exec pcmanfm "$DOCS_DIR"; else exec thunar "$DOCS_DIR"; fi'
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
Exec=sh -c 'if command -v pcmanfm >/dev/null 2>&1; then exec pcmanfm "$DOWN_DIR"; else exec thunar "$DOWN_DIR"; fi'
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
Exec=sh -c 'if command -v pcmanfm >/dev/null 2>&1; then exec pcmanfm trash:///; else exec thunar trash:///; fi'
Icon=user-trash
Terminal=false
Categories=System;FileManager;
EOF

chmod +x "$DESKTOP_DIR/Home.desktop" "$DESKTOP_DIR/Documentos.desktop" "$DESKTOP_DIR/Downloads.desktop" "$DESKTOP_DIR/Lixeira.desktop"

if command -v gio >/dev/null 2>&1; then
  for f in "$DESKTOP_DIR/Home.desktop" "$DESKTOP_DIR/Documentos.desktop" "$DESKTOP_DIR/Downloads.desktop" "$DESKTOP_DIR/Lixeira.desktop"; do
    gio set "$f" metadata::trusted true 2>/dev/null || true
  fi
fi

# 5. Configuração do pcmanfm
cat <<'EOF' > "$HOME/.config/pcmanfm/default/pcmanfm.conf"
[config]
bm_open_method=0
quick_exec=1
show_internal_volumes=1
EOF

cat <<EOF > "$HOME/.config/pcmanfm/default/desktop-items-0.conf"
[*]
wallpaper_mode=color
wallpaper_common=1
desktop_bg=#092934
desktop_fg=#e6eff2
desktop_shadow=#05171e
desktop_font=Sans 9
show_wm_menu=0
sort=none;ascending;
show_documents=0
show_trash=0
show_mounts=0
quick_exec=1

[Home.desktop]
x=24
y=48

[Documentos.desktop]
x=24
y=156

[Downloads.desktop]
x=24
y=264

[Lixeira.desktop]
x=24
y=372
EOF

# 6. Garante 2 áreas de trabalho nomeadas "1" e "2" no Openbox rc.xml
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
ob_ns = "{http://openbox.org/3.4/rc}"

desktops = root.find("ob:desktops", ns)
if desktops is None:
    desktops = ET.SubElement(root, f"{ob_ns}desktops")
num = desktops.find("ob:number", ns)
if num is None:
    num = ET.SubElement(desktops, f"{ob_ns}number")
num.text = "2"

names = desktops.find("ob:names", ns)
if names is None:
    names = ET.SubElement(desktops, f"{ob_ns}names")
names.clear()
for label in ["1", "2"]:
    n_el = ET.SubElement(names, f"{ob_ns}name")
    n_el.text = label

theme = root.find("ob:theme", ns)
if theme is None:
    theme = ET.SubElement(root, f"{ob_ns}theme")
for tag, val in [
    ("titleLayout", "NLIMC"),
    ("keepBorder", "yes"),
]:
    el = theme.find(f"ob:{tag}", ns)
    if el is None:
        el = ET.SubElement(theme, f"{ob_ns}{tag}")
    el.text = val

tree.write(path, encoding="utf-8", xml_declaration=True)
PY
fi

# 7. Preferência de tema escuro no GTK 3
cat <<'EOF' > "$HOME/.config/gtk-3.0/settings.ini"
[Settings]
gtk-application-prefer-dark-theme=1
gtk-font-name=Sans 9
EOF

# 8. Script de clique na barra superior
cat <<'EOF' > "$HOME/.config/tint2/top-click.sh"
#!/bin/sh
X=""
if command -v xdotool >/dev/null 2>&1; then
  eval "$(xdotool getmouselocation --shell 2>/dev/null || true)"
fi
if [ -z "$X" ]; then
  X=$(python3 - <<'PY' 2>/dev/null || echo 0
try:
    import tkinter as tk
    r = tk.Tk()
    r.withdraw()
    print(r.winfo_pointerx())
    r.destroy()
except Exception:
    print(0)
PY
)
fi
[ -z "$X" ] && X=0

if [ "$X" -lt 105 ]; then
  xfce4-appfinder 2>/dev/null || xfce4-terminal
elif [ "$X" -lt 185 ]; then
  xfce4-terminal
elif [ "$X" -lt 335 ]; then
  for b in chromium google-chrome firefox epiphany x-www-browser sensible-browser; do
    if command -v "$b" >/dev/null 2>&1; then
      exec "$b"
    fi
  done
  xfce4-terminal
elif [ "$X" -lt 405 ]; then
  if command -v pcmanfm >/dev/null 2>&1; then
    exec pcmanfm
  else
    exec thunar
  fi
else
  mousepad
fi
EOF
chmod +x "$HOME/.config/tint2/top-click.sh"

# 9. Script da barra superior com CPU em tempo real
cat <<'EOF' > "$HOME/.config/tint2/top-bar.sh"
#!/bin/sh
STATE_FILE="/tmp/tint2-cpu-${USER:-user}.state"

read -r _ u n s i io irq sirq steal _ < /proc/stat
IDLE_ALL=$((i + io))
NON_IDLE=$((u + n + s + irq + sirq + steal))
TOTAL=$((IDLE_ALL + NON_IDLE))

if [ -f "$STATE_FILE" ]; then
  read -r PREV_TOTAL PREV_IDLE < "$STATE_FILE"
  DIFF_TOTAL=$((TOTAL - PREV_TOTAL))
  DIFF_IDLE=$((IDLE_ALL - PREV_IDLE))
  if [ "$DIFF_TOTAL" -gt 0 ]; then
    CPU=$(( (DIFF_TOTAL - DIFF_IDLE) * 100 / DIFF_TOTAL ))
  else
    CPU=0
  fi
else
  CPU=0
fi

printf "%s %s\n" "$TOTAL" "$IDLE_ALL" > "$STATE_FILE"
[ "$CPU" -lt 0 ] && CPU=0
[ "$CPU" -gt 100 ] && CPU=100

RAM_USED=$(awk '/^MemTotal:/ {t=$2} /^MemAvailable:/ {a=$2} END {if (t>0) printf "%.1f", (t-a)/1048576; else print "0.0"}' /proc/meminfo 2>/dev/null)
RAM_TOT=$(awk '/^MemTotal:/ {if ($2>0) printf "%.1f", $2/1048576; else print "0.0"}' /proc/meminfo 2>/dev/null)
RAM_PCT=$(awk '/^MemTotal:/ {t=$2} /^MemAvailable:/ {a=$2} END {if (t>0) printf "%d%%", ((t-a)*100)/t; else print "0%"}' /proc/meminfo 2>/dev/null)

IP=$(ip -4 route get 1.1.1.1 2>/dev/null | awk '/src/ {print $7; exit}')
if [ -z "$IP" ]; then
  IP=$(hostname -I 2>/dev/null | awk '{print $1}')
fi

if [ -n "$IP" ]; then
  NET="Online <span foreground=\"#2ecc71\">●</span>"
  PLAIN_RIGHT="CPU: ${CPU}%   |   RAM: ${RAM_USED} GiB / ${RAM_TOT} GiB (${RAM_PCT})   |   Online ●   |   IP: ${IP}  "
else
  NET="Offline <span foreground=\"#e74c3c\">○</span>"
  IP="sem IP"
  PLAIN_RIGHT="CPU: ${CPU}%   |   RAM: ${RAM_USED} GiB / ${RAM_TOT} GiB (${RAM_PCT})   |   Offline ○   |   IP: ${IP}  "
fi

LEFT="  Aplicativos   |   Terminal   |   Navegador de Web   |   Arquivo   |   Editor de texto"
RIGHT="CPU: ${CPU}%   |   RAM: ${RAM_USED} GiB / ${RAM_TOT} GiB (${RAM_PCT})   |   ${NET}   |   IP: ${IP}  "

PX_W=$(xrandr --current 2>/dev/null | awk '/\*/ {print $1; exit}' | cut -dx -f1)
[ -z "$PX_W" ] && PX_W=1366
APPROX_COLS=$(awk -v w="$PX_W" 'BEGIN {printf "%d", w / 7.2}')
SPACES=$((APPROX_COLS - ${#LEFT} - ${#PLAIN_RIGHT}))
[ "$SPACES" -lt 4 ] && SPACES=4

PAD=$(printf "%*s" "$SPACES" "")
printf "%s%s%s" "$LEFT" "$PAD" "$RIGHT"
EOF
chmod +x "$HOME/.config/tint2/top-bar.sh"

# 10. Painel superior (tint2)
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
execp_name = top_bar
execp_command = $HOME/.config/tint2/top-bar.sh
execp_interval = 1
execp_has_icon = 0
execp_cache_icon = 0
execp_continuous = 0
execp_markup = 1
execp_lclick_command = $HOME/.config/tint2/top-click.sh
execp_font = Sans 9
execp_font_color = #dce7ec 100
execp_padding = 4 0
execp_background_id = 0
execp_centered = 0
EOF

# 11. Painel inferior (tint2): áreas 1 e 2 em relevo (S), tarefas (T), bandeja à direita (I) e relógio (C)
cat <<'EOF' > "$HOME/.config/tint2/tint2-bottom.tint2rc"
rounded = 0
border_width = 1
background_color = #0c222b 92
border_color = #1e3e4b 80

rounded = 3
border_width = 1
background_color = #2b738d 100
border_color = #9be0fa 100

rounded = 3
border_width = 1
background_color = #143947 100
border_color = #4791ad 95

panel_items = STIC
panel_size = 100% 28
panel_position = bottom center horizontal
panel_layer = bottom
panel_background_id = 1
font_shadow = 0

pager_mode = single
pager_padding = 12 2 8
pager_background_id = 3
pager_active_background_id = 2
pager_font = Sans Bold 9
pager_font_color = #d3e5ec 100
pager_active_font_color = #ffffff 100

taskbar_mode = single_desktop
taskbar_padding = 2 2 2
taskbar_background_id = 0
taskbar_name = 0
taskbar_distribute_size = 1
task_icon = 1
task_text = 0
task_centered = 1
task_maximum_width = 34
task_padding = 4 2 2
task_background_id = 0
task_font = Sans 8
task_font_color = #cfdbe0 100

systray_padding = 8 2 6
systray_background_id = 0
systray_sort = right2left
systray_icon_size = 18
systray_icon_asb = 100 0 0

time1_format = %H:%M
time1_font = Sans Bold 9
clock_font_color = #e6eff2 100
clock_padding = 10 2
clock_background_id = 0
EOF

# 12. Conky lateral direito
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

# 13. Autostart do Openbox (sem baixar pacotes de rede)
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

if command -v wmctrl >/dev/null 2>&1; then
    wmctrl -n 2 2>/dev/null || true
elif command -v xprop >/dev/null 2>&1; then
    xprop -root -f _NET_NUMBER_OF_DESKTOPS 32c -set _NET_NUMBER_OF_DESKTOPS 2 2>/dev/null || true
fi

killall -q pcmanfm 2>/dev/null || true
(sleep 0.4 && pcmanfm --desktop &)

killall -q tint2 2>/dev/null || true
(sleep 0.7 && tint2 -c "$HOME/.config/tint2/tint2-top.tint2rc") &
(sleep 0.9 && tint2 -c "$HOME/.config/tint2/tint2-bottom.tint2rc") &

killall -q conky 2>/dev/null || true
(sleep 1.2 && conky -c "$HOME/.config/conky/conky.conf") &

if command -v pasystray >/dev/null 2>&1; then
    killall -q pasystray 2>/dev/null || true
    (sleep 1.5 && pasystray &)
elif command -v volumeicon >/dev/null 2>&1; then
    killall -q volumeicon 2>/dev/null || true
    (sleep 1.5 && volumeicon &)
fi

# Inicia applet de rede apenas se já estiver instalado localmente
if command -v wicd-gtk >/dev/null 2>&1; then
    killall -q wicd-gtk 2>/dev/null || true
    (sleep 1.6 && wicd-gtk --tray &)
elif command -v connman-gtk >/dev/null 2>&1; then
    killall -q connman-gtk 2>/dev/null || true
    (sleep 1.6 && connman-gtk --tray &)
fi
EOF
chmod +x "$HOME/.config/openbox/autostart"

echo "Configuração atualizada com áreas de trabalho 1 e 2 em relevo e bandeja ajustada."
