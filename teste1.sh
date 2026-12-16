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
if [ -d "$HOME/Documents" ]; then
  DOCS_DIR="$HOME/Documents"
fi
DOWN_DIR="$HOME/Downloads"
WALLPAPER="$HOME/.local/share/backgrounds/openbox-petrol.png"

DESKTOP_DIR="$HOME/Desktop"
if [ -d "$HOME/Área de trabalho" ]; then
  DESKTOP_DIR="$HOME/Área de trabalho"
elif [ -d "$HOME/Área de Trabalho" ]; then
  DESKTOP_DIR="$HOME/Área de Trabalho"
fi
mkdir -p "$DESKTOP_DIR" "$DOCS_DIR" "$DOWN_DIR"

if ! dpkg -s wmctrl >/dev/null 2>&1; then
  echo "Instalando wmctrl..."
  sudo apt-get update -qq
  sudo apt-get install -y -qq wmctrl || true
fi

# 1. Papel de parede azul-petróleo escuro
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

# 2. Atalhos na área de trabalho (Home, Documentos, Downloads, Lixeira)
rm -f "$DESKTOP_DIR"/01-*.desktop "$DESKTOP_DIR"/02-*.desktop "$DESKTOP_DIR"/03-*.desktop "$DESKTOP_DIR"/04-*.desktop \
      "$DESKTOP_DIR/home.desktop" "$DESKTOP_DIR/documentos.desktop" "$DESKTOP_DIR/downloads.desktop" "$DESKTOP_DIR/lixeira.desktop"

cat <<EOF > "$DESKTOP_DIR/Home.desktop"
[Desktop Entry]
Version=1.0
Type=Application
Name=Home
GenericName=Home
Comment=Pasta pessoal
Exec=pcmanfm "$HOME"
Icon=user-home
Terminal=false
Categories=System;FileManager;
EOF

cat <<EOF > "$DESKTOP_DIR/Documentos.desktop"
[Desktop Entry]
Version=1.0
Type=Application
Name=Documentos
GenericName=Documentos
Comment=Documentos
Exec=pcmanfm "$DOCS_DIR"
Icon=folder-documents
Terminal=false
Categories=System;FileManager;
EOF

cat <<EOF > "$DESKTOP_DIR/Downloads.desktop"
[Desktop Entry]
Version=1.0
Type=Application
Name=Downloads
GenericName=Downloads
Comment=Downloads
Exec=pcmanfm "$DOWN_DIR"
Icon=folder-downloads
Terminal=false
Categories=System;FileManager;
EOF

cat <<'EOF' > "$DESKTOP_DIR/Lixeira.desktop"
[Desktop Entry]
Version=1.0
Type=Application
Name=Lixeira
GenericName=Lixeira
Comment=Lixeira
Exec=pcmanfm trash:///
Icon=user-trash-full
Terminal=false
Categories=System;FileManager;
EOF

chmod +x "$DESKTOP_DIR/Home.desktop" "$DESKTOP_DIR/Documentos.desktop" "$DESKTOP_DIR/Downloads.desktop" "$DESKTOP_DIR/Lixeira.desktop"

if command -v gio >/dev/null 2>&1; then
  for f in "$DESKTOP_DIR/Home.desktop" "$DESKTOP_DIR/Documentos.desktop" "$DESKTOP_DIR/Downloads.desktop" "$DESKTOP_DIR/Lixeira.desktop"; do
    gio set "$f" metadata::trusted true 2>/dev/null || true
  done
fi

# 3. Configuração do pcmanfm para executar sem perguntar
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

# 4. Openbox rc.xml com 2 áreas de trabalho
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

apps = root.find("ob:applications", ns)
if apps is not None:
    for app in list(apps.findall("ob:application", ns)):
        if app.attrib.get("class") == "*":
            apps.remove(app)

tree.write(path, encoding="utf-8", xml_declaration=True)
PY
fi

# 5. Tema escuro GTK 3
cat <<'EOF' > "$HOME/.config/gtk-3.0/settings.ini"
[Settings]
gtk-application-prefer-dark-theme=1
gtk-font-name=Sans 9
EOF

# 6. Seletor centralizado de aplicativos de /usr/share/applications
cat <<'EOF' > "$HOME/.config/tint2/app-launcher-center.sh"
#!/bin/sh
if command -v xfce4-appfinder >/dev/null 2>&1; then
  exec xfce4-appfinder
fi

python3 - <<'PY' 2>/dev/null || exec xfce4-terminal
import glob, os, subprocess, tkinter as tk

apps = {}
for d in ["/usr/share/applications", os.path.expanduser("~/.local/share/applications")]:
    for path in glob.glob(os.path.join(d, "*.desktop")):
        name = None
        exec_cmd = None
        no_display = False
        try:
            with open(path, "r", encoding="utf-8", errors="ignore") as f:
                in_main = False
                for line in f:
                    line = line.strip()
                    if line.startswith("[") and line.endswith("]"):
                        in_main = (line == "[Desktop Entry]")
                        continue
                    if not in_main or "=" not in line:
                        continue
                    k, v = line.split("=", 1)
                    if k == "NoDisplay" and v.strip().lower() == "true":
                        no_display = True
                    elif k == "Name" and name is None:
                        name = v.strip()
                    elif k == "Exec" and exec_cmd is None:
                        cleaned = " ".join(tok for tok in v.strip().split() if not tok.startswith("%"))
                        exec_cmd = cleaned
        except Exception:
            continue
        if not no_display and name and exec_cmd:
            apps[name] = exec_cmd

sorted_names = sorted(apps.keys(), key=str.lower)

root = tk.Tk()
root.title("Aplicativos")
root.configure(bg="#0c222b")
w, h = 440, 480
sw = root.winfo_screenwidth()
sh = root.winfo_screenheight()
x = max(0, (sw - w) // 2)
y = max(0, (sh - h) // 2)
root.geometry(f"{w}x{h}+{x}+{y}")

lbl = tk.Label(root, text="Aplicativos", bg="#0c222b", fg="#ffffff", font=("Sans", 11, "bold"))
lbl.pack(pady=(10, 6))

var = tk.StringVar()
ent = tk.Entry(root, textvariable=var, bg="#102b36", fg="#ffffff", insertbackground="#ffffff", font=("Sans", 10), relief="solid", borderwidth=1)
ent.pack(fill="x", padx=12, pady=(0, 8))
ent.focus_set()

lb = tk.Listbox(root, bg="#102b36", fg="#dce7ec", selectbackground="#235b70", selectforeground="#ffffff", font=("Sans", 10), borderwidth=1, relief="solid")
lb.pack(fill="both", expand=True, padx=12, pady=(0, 10))

def refresh_list(*args):
    q = var.get().strip().lower()
    lb.delete(0, tk.END)
    for k in sorted_names:
        if not q or q in k.lower():
            lb.insert(tk.END, k)
    if lb.size() > 0:
        lb.selection_set(0)

var.trace_add("write", refresh_list)
refresh_list()

def launch_selected(event=None):
    sel = lb.curselection()
    if not sel:
        return
    cmd = apps.get(lb.get(sel[0]))
    if cmd:
        subprocess.Popen(["sh", "-c", cmd], start_new_session=True)
        root.destroy()

lb.bind("<Double-Button-1>", launch_selected)
lb.bind("<Return>", launch_selected)
ent.bind("<Return>", launch_selected)
root.bind("<Escape>", lambda e: root.destroy())
root.mainloop()
PY
EOF
chmod +x "$HOME/.config/tint2/app-launcher-center.sh"

# 7. Métricas à direita da barra superior
cat <<'EOF' > "$HOME/.config/tint2/top-metrics.sh"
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
if [ "$CPU" -lt 0 ]; then
  CPU=0
fi
if [ "$CPU" -gt 100 ]; then
  CPU=100
fi

RAM_USED=$(awk '/^MemTotal:/ {t=$2} /^MemAvailable:/ {a=$2} END {if (t>0) printf "%.1f", (t-a)/1048576; else print "0.0"}' /proc/meminfo 2>/dev/null)
RAM_TOT=$(awk '/^MemTotal:/ {if ($2>0) printf "%.1f", $2/1048576; else print "0.0"}' /proc/meminfo 2>/dev/null)
RAM_PCT=$(awk '/^MemTotal:/ {t=$2} /^MemAvailable:/ {a=$2} END {if (t>0) printf "%d%%", ((t-a)*100)/t; else print "0%"}' /proc/meminfo 2>/dev/null)

IP=$(ip -4 route get 1.1.1.1 2>/dev/null | awk '/src/ {print $7; exit}')
if [ -z "$IP" ]; then
  IP=$(hostname -I 2>/dev/null | awk '{print $1}')
fi

if [ -n "$IP" ]; then
  NET="Online <span foreground=\"#2ecc71\">●</span>"
else
  NET="Offline <span foreground=\"#e74c3c\">○</span>"
  IP="sem IP"
fi

printf "     CPU: %s%%   |   RAM: %s GiB / %s GiB (%s)   |   %s   |   IP: %s  " \
  "$CPU" "$RAM_USED" "$RAM_TOT" "$RAM_PCT" "$NET" "$IP"
EOF
chmod +x "$HOME/.config/tint2/top-metrics.sh"

# 8. Painel superior: cada item tem seu próprio comando independente
cat <<EOF > "$HOME/.config/tint2/tint2-top.tint2rc"
rounded = 0
border_width = 1
background_color = #0c222b 92
border_color = #1e3e4b 80

panel_items = EEEEEEEEEE
panel_size = 100% 30
panel_position = top center horizontal
panel_layer = bottom
panel_background_id = 1
font_shadow = 0

# 1: Aplicativos
execp = new
execp_name = menu_apps
execp_command = printf "  Aplicativos"
execp_interval = 3600
execp_has_icon = 0
execp_cache_icon = 0
execp_continuous = 0
execp_markup = 0
execp_lclick_command = $HOME/.config/tint2/app-launcher-center.sh
execp_font = Sans 9
execp_font_color = #dce7ec 100
execp_padding = 4 0
execp_background_id = 0
execp_centered = 0

# 2: Separador 1
execp = new
execp_name = sep1
execp_command = printf "   |   "
execp_interval = 3600
execp_has_icon = 0
execp_cache_icon = 0
execp_continuous = 0
execp_markup = 0
execp_font = Sans 9
execp_font_color = #587b89 100
execp_padding = 0 0
execp_background_id = 0
execp_centered = 0

# 3: Terminal
execp = new
execp_name = menu_term
execp_command = printf "Terminal"
execp_interval = 3600
execp_has_icon = 0
execp_cache_icon = 0
execp_continuous = 0
execp_markup = 0
execp_lclick_command = xfce4-terminal
execp_font = Sans 9
execp_font_color = #dce7ec 100
execp_padding = 2 0
execp_background_id = 0
execp_centered = 0

# 4: Separador 2
execp = new
execp_name = sep2
execp_command = printf "   |   "
execp_interval = 3600
execp_has_icon = 0
execp_cache_icon = 0
execp_continuous = 0
execp_markup = 0
execp_font = Sans 9
execp_font_color = #587b89 100
execp_padding = 0 0
execp_background_id = 0
execp_centered = 0

# 5: Navegador de Web (Firefox)
execp = new
execp_name = menu_web
execp_command = printf "Navegador de Web"
execp_interval = 3600
execp_has_icon = 0
execp_cache_icon = 0
execp_continuous = 0
execp_markup = 0
execp_lclick_command = sh -c 'if command -v firefox >/dev/null 2>&1; then exec firefox; elif command -v firefox-esr >/dev/null 2>&1; then exec firefox-esr; else exec xfce4-terminal; fi'
execp_font = Sans 9
execp_font_color = #dce7ec 100
execp_padding = 2 0
execp_background_id = 0
execp_centered = 0

# 6: Separador 3
execp = new
execp_name = sep3
execp_command = printf "   |   "
execp_interval = 3600
execp_has_icon = 0
execp_cache_icon = 0
execp_continuous = 0
execp_markup = 0
execp_font = Sans 9
execp_font_color = #587b89 100
execp_padding = 0 0
execp_background_id = 0
execp_centered = 0

# 7: Arquivo (pcmanfm)
execp = new
execp_name = menu_file
execp_command = printf "Arquivo"
execp_interval = 3600
execp_has_icon = 0
execp_cache_icon = 0
execp_continuous = 0
execp_markup = 0
execp_lclick_command = pcmanfm
execp_font = Sans 9
execp_font_color = #dce7ec 100
execp_padding = 2 0
execp_background_id = 0
execp_centered = 0

# 8: Separador 4
execp = new
execp_name = sep4
execp_command = printf "   |   "
execp_interval = 3600
execp_has_icon = 0
execp_cache_icon = 0
execp_continuous = 0
execp_markup = 0
execp_font = Sans 9
execp_font_color = #587b89 100
execp_padding = 0 0
execp_background_id = 0
execp_centered = 0

# 9: Editor de texto (mousepad)
execp = new
execp_name = menu_editor
execp_command = printf "Editor de texto"
execp_interval = 3600
execp_has_icon = 0
execp_cache_icon = 0
execp_continuous = 0
execp_markup = 0
execp_lclick_command = mousepad
execp_font = Sans 9
execp_font_color = #dce7ec 100
execp_padding = 2 0
execp_background_id = 0
execp_centered = 0

# 10: Métricas
execp = new
execp_name = top_metrics
execp_command = $HOME/.config/tint2/top-metrics.sh
execp_interval = 1
execp_has_icon = 0
execp_cache_icon = 0
execp_continuous = 0
execp_markup = 1
execp_font = Sans 9
execp_font_color = #dce7ec 100
execp_padding = 4 0
execp_background_id = 0
execp_centered = 0
EOF

# 9. Scripts da barra inferior
cat <<'EOF' > "$HOME/.config/tint2/bottom-workspaces.sh"
#!/bin/sh
CUR=0
if command -v xprop >/dev/null 2>&1; then
  CUR=$(xprop -root _NET_CURRENT_DESKTOP 2>/dev/null | awk -F'= ' '{print $2}' | tr -d ' ')
fi
if [ -z "$CUR" ]; then
  CUR=0
fi

if [ "$CUR" = "1" ]; then
  D1="<span background=\"#0d252f\" foreground=\"#85a2ad\">  1  </span>"
  D2="<span background=\"#286780\" foreground=\"#ffffff\"><b>  2  </b></span>"
else
  D1="<span background=\"#286780\" foreground=\"#ffffff\"><b>  1  </b></span>"
  D2="<span background=\"#0d252f\" foreground=\"#85a2ad\">  2  </span>"
fi

printf "%s   %s" "$D1" "$D2"
EOF
chmod +x "$HOME/.config/tint2/bottom-workspaces.sh"

cat <<'EOF' > "$HOME/.config/tint2/bottom-net.sh"
#!/bin/sh
IFACE=$(ip -4 route show default 2>/dev/null | awk '/dev/ {print $5; exit}')
if [ -n "$IFACE" ]; then
  printf "Rede: %s   |" "$IFACE"
else
  printf "Rede: off   |"
fi
EOF
chmod +x "$HOME/.config/tint2/bottom-net.sh"

cat <<'EOF' > "$HOME/.config/tint2/bottom-vol.sh"
#!/bin/sh
VOL="Vol: --"
if command -v pactl >/dev/null 2>&1; then
  MUTE=$(pactl get-sink-mute @DEFAULT_SINK@ 2>/dev/null | awk '{print $2}')
  V=$(pactl get-sink-volume @DEFAULT_SINK@ 2>/dev/null | awk -F'/' 'NR==1 {gsub(/ /,"",$2); print $2}')
  if [ "$MUTE" = "yes" ]; then
    VOL="Vol: Mudo"
  elif [ -n "$V" ]; then
    VOL="Vol: ${V}"
  fi
elif command -v amixer >/dev/null 2>&1; then
  V=$(amixer get Master 2>/dev/null | awk -F'[][]' '/%/ {print $2; exit}')
  if [ -n "$V" ]; then
    VOL="Vol: ${V}"
  fi
fi
printf "   %s     " "$VOL"
EOF
chmod +x "$HOME/.config/tint2/bottom-vol.sh"

cat <<EOF > "$HOME/.config/tint2/tint2-bottom.tint2rc"
rounded = 0
border_width = 1
background_color = #0c222b 92
border_color = #1e3e4b 80

rounded = 2
border_width = 1
background_color = #143947 98
border_color = #529db8 95

panel_items = ETEEC
panel_size = 100% 28
panel_position = bottom center horizontal
panel_layer = bottom
panel_background_id = 1
font_shadow = 0

execp = new
execp_name = bottom_workspaces
execp_command = $HOME/.config/tint2/bottom-workspaces.sh
execp_interval = 1
execp_has_icon = 0
execp_cache_icon = 0
execp_continuous = 0
execp_markup = 1
execp_lclick_command = sh -c 'CUR=\$(xprop -root _NET_CURRENT_DESKTOP 2>/dev/null | awk -F"= " "{print \$2}" | tr -d " "); if [ "\$CUR" = "0" ]; then wmctrl -s 1 2>/dev/null || true; else wmctrl -s 0 2>/dev/null || true; fi'
execp_font = Sans Bold 9
execp_font_color = #e6eff2 100
execp_padding = 5 2
execp_background_id = 2
execp_centered = 1

taskbar_mode = single_desktop
taskbar_padding = 2 2 2
taskbar_background_id = 0
taskbar_name = 0
taskbar_distribute_size = 0
task_icon = 1
task_text = 0
task_centered = 1
task_maximum_width = 34
task_padding = 4 2 2
task_background_id = 0
task_font = Sans 8
task_font_color = #cfdbe0 100

execp = new
execp_name = bottom_net
execp_command = $HOME/.config/tint2/bottom-net.sh
execp_interval = 3
execp_has_icon = 0
execp_cache_icon = 0
execp_continuous = 0
execp_markup = 0
execp_lclick_command = sh -c 'if command -v nm-connection-editor >/dev/null 2>&1; then exec nm-connection-editor; elif command -v nmtui >/dev/null 2>&1 && command -v xfce4-terminal >/dev/null 2>&1; then exec xfce4-terminal -e nmtui; elif command -v xfce4-terminal >/dev/null 2>&1; then exec xfce4-terminal -e "sh -c '\''ip -br addr; echo ---; ip route; read -r _'\''"; fi'
execp_font = Sans 9
execp_font_color = #dce7ec 100
execp_padding = 4 2
execp_background_id = 0
execp_centered = 0

execp = new
execp_name = bottom_vol
execp_command = $HOME/.config/tint2/bottom-vol.sh
execp_interval = 3
execp_has_icon = 0
execp_cache_icon = 0
execp_continuous = 0
execp_markup = 0
execp_lclick_command = sh -c 'if command -v pavucontrol >/dev/null 2>&1; then exec pavucontrol; elif command -v xfce4-terminal >/dev/null 2>&1; then exec xfce4-terminal -e alsamixer; fi'
execp_font = Sans 9
execp_font_color = #dce7ec 100
execp_padding = 4 2
execp_background_id = 0
execp_centered = 0

time1_format = %H:%M
time1_font = Sans Bold 9
clock_font_color = #e6eff2 100
clock_padding = 12 2
clock_background_id = 0
EOF

# 10. Conky lateral direito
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

# 11. Autostart do Openbox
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

killall -q pasystray volumeicon nm-applet 2>/dev/null || true
killall -q pcmanfm 2>/dev/null || true
killall -q tint2 2>/dev/null || true
killall -q conky 2>/dev/null || true

(sleep 0.4 && pcmanfm --desktop &)
(sleep 0.8 && tint2 -c "$HOME/.config/tint2/tint2-top.tint2rc" &)
(sleep 1.2 && tint2 -c "$HOME/.config/tint2/tint2-bottom.tint2rc" &)
(sleep 1.6 && conky -c "$HOME/.config/conky/conky.conf" &)
EOF
chmod +x "$HOME/.config/openbox/autostart"

echo "Configuração atualizada: cada item do menu superior tem seu próprio comando independente."
