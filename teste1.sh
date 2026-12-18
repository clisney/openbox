#!/usr/bin/env bash
set -euo pipefail

mkdir -p "$HOME/.config/openbox" \
         "$HOME/.config/tint2" \
         "$HOME/.config/conky" \
         "$HOME/.config/gtk-3.0" \
         "$HOME/.config/xfce4/xfconf/xfce-perchannel-xml" \
         "$HOME/.local/share/applications" \
         "$HOME/.local/share/backgrounds"

WALLPAPER="$HOME/.local/share/backgrounds/openbox-petrol.png"

XDG_DESKTOP="$(command -v xdg-user-dir >/dev/null 2>&1 && xdg-user-dir DESKTOP || echo "$HOME/Desktop")"
DESKTOP_DIRS=("$XDG_DESKTOP")
for cand in "$HOME/Desktop" "$HOME/Área de trabalho" "$HOME/Área de Trabalho"; do
  if [ -d "$cand" ] && [[ ! " ${DESKTOP_DIRS[*]} " =~ " $cand " ]]; then
    DESKTOP_DIRS+=("$cand")
  fi
done
DESKTOP_DIR="${DESKTOP_DIRS[0]}"
mkdir -p "$DESKTOP_DIR"

MISSING_PKGS=""
for pkg in wmctrl rofi fonts-noto-color-emoji adwaita-icon-theme papirus-icon-theme pulseaudio-utils libglib2.0-bin xdg-utils thunar xfdesktop4 x11-xserver-utils; do
  if ! dpkg -s "$pkg" >/dev/null 2>&1; then
    MISSING_PKGS="$MISSING_PKGS $pkg"
  fi
done
if [ -n "$MISSING_PKGS" ]; then
  echo "A instalar pacotes:$MISSING_PKGS"
  sudo apt-get update -qq
  # shellcheck disable=SC2086
  sudo apt-get install -y -qq $MISSING_PKGS || true
fi

if command -v xdg-mime >/dev/null 2>&1 && [ -f /usr/share/applications/thunar.desktop ]; then
  xdg-mime default thunar.desktop inode/directory 2>/dev/null || true
fi

if command -v fc-cache >/dev/null 2>&1; then
  fc-cache -f >/dev/null 2>&1 || true
fi

# Helper para detectar resolução atual da tela (largura e altura)
cat <<'EOF' > "$HOME/.config/tint2/screen-geom.sh"
#!/bin/sh
W=""
H=""
if command -v xrandr >/dev/null 2>&1; then
  RES=$(xrandr --current 2>/dev/null | awk '/\*/ {print $1; exit}')
  case "$RES" in
    *x*)
      W=${RES%x*}
      H=${RES#*x}
      ;;
  esac
fi
if [ -z "$W" ] || [ -z "$H" ]; then
  if command -v xdpyinfo >/dev/null 2>&1; then
    RES=$(xdpyinfo 2>/dev/null | awk '/dimensions:/ {print $2; exit}')
    case "$RES" in
      *x*)
        W=${RES%x*}
        H=${RES#*x}
        ;;
    esac
  fi
fi
W=${W:-1366}
H=${H:-768}
printf "%s %s\n" "$W" "$H"
EOF
chmod +x "$HOME/.config/tint2/screen-geom.sh"

# Helper para abrir o gerenciador de arquivos padrão do sistema (priorizando Thunar)
cat <<'EOF' > "$HOME/.config/tint2/open-default-file-manager.sh"
#!/usr/bin/env python3
import os
import shlex
import shutil
import subprocess
import sys

target = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser("~")

def find_desktop(name: str):
    dirs = [
        os.path.expanduser("~/.local/share/applications"),
        "/usr/local/share/applications",
        "/usr/share/applications",
    ]
    for d in dirs:
        p = os.path.join(d, name)
        if os.path.isfile(p):
            return p
    return None

def parse_exec(desktop_path: str):
    try:
        with open(desktop_path, "r", encoding="utf-8", errors="ignore") as f:
            for line in f:
                if line.startswith("Exec="):
                    cmd = line[5:].strip()
                    tokens = shlex.split(cmd)
                    cleaned = []
                    replaced = False
                    for t in tokens:
                        if t in ("%f", "%F", "%u", "%U", "%d", "%D", "%n", "%N", "%i", "%c", "%k", "%v", "%m"):
                            cleaned.append(target)
                            replaced = True
                        else:
                            cleaned.append(t)
                    if not replaced and cleaned:
                        cleaned.append(target)
                    return cleaned
    except Exception:
        pass
    return None

if shutil.which("xdg-mime"):
    try:
        res = subprocess.run(
            ["xdg-mime", "query", "default", "inode/directory"],
            capture_output=True, text=True, check=False
        )
        default_desktop = res.stdout.strip()
        if default_desktop:
            path = find_desktop(default_desktop)
            if path:
                argv = parse_exec(path)
                if argv:
                    os.execvp(argv[0], argv)
    except Exception:
        pass

for fm in ("thunar", "pcmanfm", "nautilus", "dolphin", "nemo", "caja"):
    if shutil.which(fm):
        os.execvp(fm, [fm, target])

if shutil.which("xdg-open"):
    os.execvp("xdg-open", ["xdg-open", target])
EOF
chmod +x "$HOME/.config/tint2/open-default-file-manager.sh"

# 1. Papel de parede azul-petróleo escuro ajustado à resolução atual
SCREEN_GEOM="$("$HOME/.config/tint2/screen-geom.sh" 2>/dev/null || echo "1920 1080")"
SCR_W="${SCREEN_GEOM%% *}"
SCR_H="${SCREEN_GEOM##* }"

if python3 -c "import PIL" 2>/dev/null; then
  python3 - "$SCR_W" "$SCR_H" "$WALLPAPER" <<'PY'
import sys
from PIL import Image, ImageDraw

w = int(sys.argv[1]) if len(sys.argv) > 1 else 1920
h = int(sys.argv[2]) if len(sys.argv) > 2 else 1080
out = sys.argv[3]

img = Image.new("RGB", (w, h), (9, 41, 52))
draw = ImageDraw.Draw(img)

for y in range(h):
    t = y / max(h - 1, 1)
    r = int(8 + 7 * t)
    g = int(38 + 22 * t)
    b = int(49 + 26 * t)
    draw.line([(0, y), (w, y)], fill=(r, g, b))

img.save(out)
PY
elif command -v convert >/dev/null 2>&1; then
  convert -size "${SCR_W}x${SCR_H}" gradient:"#082631-#0f3c4b" "$WALLPAPER"
fi

# 2. Limpar .desktop duplicados e configurar xfdesktop para exibir apenas Início, Lixeira e CD/DVD
for d in "${DESKTOP_DIRS[@]}"; do
  [ -d "$d" ] || continue
  rm -f "$d"/01-*.desktop "$d"/02-*.desktop "$d"/03-*.desktop "$d"/04-*.desktop \
        "$d/Home.desktop" "$d/home.desktop" \
        "$d/Documentos.desktop" "$d/documentos.desktop" \
        "$d/Downloads.desktop" "$d/downloads.desktop" \
        "$d/Lixeira.desktop" "$d/lixeira.desktop"
done

cat <<'EOF' > "$HOME/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml"
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xfce4-desktop" version="1.0">
  <property name="desktop-icons" type="empty">
    <property name="style" type="int" value="2"/>
    <property name="icon-size" type="uint" value="48"/>
    <property name="show-thumbnails" type="bool" value="false"/>
    <property name="file-icons" type="empty">
      <property name="show-home" type="bool" value="true"/>
      <property name="show-trash" type="bool" value="true"/>
      <property name="show-filesystem" type="bool" value="false"/>
      <property name="show-removable" type="bool" value="true"/>
      <property name="show-network-windows" type="bool" value="false"/>
    </property>
  </property>
</channel>
EOF

# 3. Openbox rc.xml com 2 áreas de trabalho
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

# 4. Tema escuro GTK 3 e tema de ícones
cat <<'EOF' > "$HOME/.config/gtk-3.0/settings.ini"
[Settings]
gtk-application-prefer-dark-theme=1
gtk-font-name=Sans 9
gtk-icon-theme-name=Papirus-Dark
EOF

# 5. Rótulo dinâmico com efeito verde escuro (#0f4c2c) ao passar o rato
cat <<'EOF' > "$HOME/.config/tint2/top-label.sh"
#!/bin/sh
KEY="$1"
TEXT="$2"
STATE_FILE="/tmp/tint2-hover-${USER:-user}.state"
ACTIVE=""
if [ -f "$STATE_FILE" ]; then
  ACTIVE=$(cat "$STATE_FILE" 2>/dev/null | tr -d '[:space:]' || true)
fi

if [ "$ACTIVE" = "$KEY" ]; then
  printf "<span background=\"#0f4c2c\" foreground=\"#e8f8ef\"><b> %s </b></span>" "$TEXT"
else
  printf " %s " "$TEXT"
fi
EOF
chmod +x "$HOME/.config/tint2/top-label.sh"

# 6. Helper para abrir o navegador predefinido do sistema
cat <<'EOF' > "$HOME/.config/tint2/open-default-browser.sh"
#!/bin/sh
if command -v xdg-settings >/dev/null 2>&1; then
  DEF_BROWSER=$(xdg-settings get default-web-browser 2>/dev/null || true)
  if [ -n "$DEF_BROWSER" ]; then
    for d in "$HOME/.local/share/applications/$DEF_BROWSER" "/usr/share/applications/$DEF_BROWSER" "/usr/local/share/applications/$DEF_BROWSER"; do
      if [ -f "$d" ]; then
        CMD=$(awk -F= '/^Exec=/ {sub(/^[[:space:]]+|[[:space:]]+$/, "", $2); gsub(/ %[a-zA-Z]/, "", $2); print $2; exit}' "$d")
        if [ -n "$CMD" ]; then
          eval "exec $CMD"
        fi
      fi
    done
  fi
fi

if command -v x-www-browser >/dev/null 2>&1; then
  exec x-www-browser
elif command -v sensible-browser >/dev/null 2>&1; then
  exec sensible-browser
elif command -v xdg-open >/dev/null 2>&1; then
  exec xdg-open "https://www.debian.org"
fi

for b in firefox-esr firefox chromium google-chrome epiphany; do
  if command -v "$b" >/dev/null 2>&1; then
    exec "$b"
  fi
done
EOF
chmod +x "$HOME/.config/tint2/open-default-browser.sh"

# 7. Métricas compactas e responsivas (encurtam em telas estreitas para nunca cortar)
cat <<'EOF' > "$HOME/.config/tint2/top-metrics.sh"
#!/bin/sh
STATE_FILE="/tmp/tint2-cpu-${USER:-user}.state"
GEOM=$("$HOME/.config/tint2/screen-geom.sh" 2>/dev/null || echo "1366 768")
PX_W=${GEOM%% *}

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
[ -z "$IP" ] && IP=$(hostname -I 2>/dev/null | awk '{print $1}')

if [ -n "$IP" ]; then
  NET="Online <span foreground=\"#2ecc71\">●</span>"
else
  NET="Offline <span foreground=\"#e74c3c\">○</span>"
  IP="sem IP"
fi

if [ "$PX_W" -lt 1024 ]; then
  printf "CPU %s%% | RAM %s | %s " "$CPU" "$RAM_PCT" "$NET"
elif [ "$PX_W" -lt 1280 ]; then
  printf "CPU: %s%% | RAM: %s (%s) | %s " "$CPU" "$RAM_USED" "$RAM_PCT" "$NET"
else
  printf "CPU: %s%% | RAM: %s / %s GiB (%s) | %s | IP: %s " \
    "$CPU" "$RAM_USED" "$RAM_TOT" "$RAM_PCT" "$NET" "$IP"
fi
EOF
chmod +x "$HOME/.config/tint2/top-metrics.sh"

# 8. Espaçador adaptativo calculado pela largura real da tela e do texto de métricas
cat <<'EOF' > "$HOME/.config/tint2/top-spacer.sh"
#!/bin/sh
GEOM=$("$HOME/.config/tint2/screen-geom.sh" 2>/dev/null || echo "1366 768")
PX_W=${GEOM%% *}

MENU_W=468
if [ "$PX_W" -lt 1024 ]; then
  METRICS_W=175
elif [ "$PX_W" -lt 1280 ]; then
  METRICS_W=255
else
  METRICS_W=415
fi

MARGIN_R=12
AVAIL=$((PX_W - MENU_W - METRICS_W - MARGIN_R))
if [ "$AVAIL" -lt 24 ]; then
  AVAIL=24
fi

SPACES=$((AVAIL / 6))
[ "$SPACES" -lt 3 ] && SPACES=3
printf "%*s" "$SPACES" ""
EOF
chmod +x "$HOME/.config/tint2/top-spacer.sh"

# 9. Painel superior (com fallback de fonte compacta em telas pequenas)
TOP_FONT="Sans 9"
if [ "$SCR_W" -lt 1152 ]; then
  TOP_FONT="Sans 8"
fi

cat <<EOF > "$HOME/.config/tint2/tint2-top.tint2rc"
rounded = 0
border_width = 1
background_color = #0c222b 92
border_color = #1e3e4b 80

panel_items = EEEEEEEEEEE
panel_size = 100% 30
panel_position = top center horizontal
panel_layer = bottom
panel_background_id = 1
font_shadow = 0

# 1: Aplicativos
execp = new
execp_name = menu_apps
execp_command = $HOME/.config/tint2/top-label.sh apps "Aplicativos"
execp_interval = 0.06
execp_has_icon = 0
execp_cache_icon = 0
execp_continuous = 0
execp_markup = 1
execp_lclick_command = sh -c 'if command -v rofi >/dev/null 2>&1; then exec rofi -show drun -modi drun,run; elif command -v wofi >/dev/null 2>&1; then exec wofi --show drun; elif command -v xfce4-appfinder >/dev/null 2>&1; then exec xfce4-appfinder; fi'
execp_font = $TOP_FONT
execp_font_color = #dce7ec 100
execp_padding = 2 0
execp_background_id = 0
execp_centered = 0

# 2: Separador 1
execp = new
execp_name = sep1
execp_command = printf "  |  "
execp_interval = 3600
execp_has_icon = 0
execp_cache_icon = 0
execp_continuous = 0
execp_markup = 0
execp_font = $TOP_FONT
execp_font_color = #587b89 100
execp_padding = 0 0
execp_background_id = 0
execp_centered = 0

# 3: Terminal
execp = new
execp_name = menu_term
execp_command = $HOME/.config/tint2/top-label.sh term "Terminal"
execp_interval = 0.06
execp_has_icon = 0
execp_cache_icon = 0
execp_continuous = 0
execp_markup = 1
execp_lclick_command = xfce4-terminal
execp_font = $TOP_FONT
execp_font_color = #dce7ec 100
execp_padding = 2 0
execp_background_id = 0
execp_centered = 0

# 4: Separador 2
execp = new
execp_name = sep2
execp_command = printf "  |  "
execp_interval = 3600
execp_has_icon = 0
execp_cache_icon = 0
execp_continuous = 0
execp_markup = 0
execp_font = $TOP_FONT
execp_font_color = #587b89 100
execp_padding = 0 0
execp_background_id = 0
execp_centered = 0

# 5: Navegador de Web
execp = new
execp_name = menu_web
execp_command = $HOME/.config/tint2/top-label.sh web "Navegador de Web"
execp_interval = 0.06
execp_has_icon = 0
execp_cache_icon = 0
execp_continuous = 0
execp_markup = 1
execp_lclick_command = $HOME/.config/tint2/open-default-browser.sh
execp_font = $TOP_FONT
execp_font_color = #dce7ec 100
execp_padding = 2 0
execp_background_id = 0
execp_centered = 0

# 6: Separador 3
execp = new
execp_name = sep3
execp_command = printf "  |  "
execp_interval = 3600
execp_has_icon = 0
execp_cache_icon = 0
execp_continuous = 0
execp_markup = 0
execp_font = $TOP_FONT
execp_font_color = #587b89 100
execp_padding = 0 0
execp_background_id = 0
execp_centered = 0

# 7: Arquivo
execp = new
execp_name = menu_file
execp_command = $HOME/.config/tint2/top-label.sh file "Arquivo"
execp_interval = 0.06
execp_has_icon = 0
execp_cache_icon = 0
execp_continuous = 0
execp_markup = 1
execp_lclick_command = $HOME/.config/tint2/open-default-file-manager.sh "$HOME"
execp_font = $TOP_FONT
execp_font_color = #dce7ec 100
execp_padding = 2 0
execp_background_id = 0
execp_centered = 0

# 8: Separador 4
execp = new
execp_name = sep4
execp_command = printf "  |  "
execp_interval = 3600
execp_has_icon = 0
execp_cache_icon = 0
execp_continuous = 0
execp_markup = 0
execp_font = $TOP_FONT
execp_font_color = #587b89 100
execp_padding = 0 0
execp_background_id = 0
execp_centered = 0

# 9: Editor de texto
execp = new
execp_name = menu_editor
execp_command = $HOME/.config/tint2/top-label.sh editor "Editor de texto"
execp_interval = 0.06
execp_has_icon = 0
execp_cache_icon = 0
execp_continuous = 0
execp_markup = 1
execp_lclick_command = mousepad
execp_font = $TOP_FONT
execp_font_color = #dce7ec 100
execp_padding = 2 0
execp_background_id = 0
execp_centered = 0

# 10: Espaçador adaptativo
execp = new
execp_name = top_spacer
execp_command = $HOME/.config/tint2/top-spacer.sh
execp_interval = 5
execp_has_icon = 0
execp_cache_icon = 0
execp_continuous = 0
execp_markup = 0
execp_font = $TOP_FONT
execp_font_color = #dce7ec 100
execp_padding = 0 0
execp_background_id = 0
execp_centered = 0

# 11: Métricas
execp = new
execp_name = top_metrics
execp_command = $HOME/.config/tint2/top-metrics.sh
execp_interval = 1
execp_has_icon = 0
execp_cache_icon = 0
execp_continuous = 0
execp_markup = 1
execp_font = $TOP_FONT
execp_font_color = #dce7ec 100
execp_padding = 2 0
execp_background_id = 0
execp_centered = 0
EOF

# 10. Popup de rede sem fio (posicionado dinamicamente em relação à tela)
cat <<'EOF' > "$HOME/.config/tint2/net-popup.py"
#!/usr/bin/env python3
import os
import shutil
import signal
import subprocess
import tkinter as tk
from tkinter import simpledialog

PID_FILE = f"/tmp/tint2-net-popup-{os.environ.get('USER', 'user')}.pid"


def toggle_existing():
    if os.path.exists(PID_FILE):
        try:
            with open(PID_FILE, "r", encoding="utf-8") as f:
                old_pid = int(f.read().strip())
            os.kill(old_pid, signal.SIGTERM)
            os.remove(PID_FILE)
            return True
        except Exception:
            try:
                os.remove(PID_FILE)
            except Exception:
                pass
    return False


def run_cmd(args):
    try:
        return subprocess.check_output(args, text=True, stderr=subprocess.DEVNULL)
    except Exception:
        return ""


def get_wifi_state():
    wifi_enabled = True
    out = run_cmd(["nmcli", "radio", "wifi"])
    if out.strip().lower() == "disabled":
        wifi_enabled = False

    networks = []
    if shutil.which("nmcli") and wifi_enabled:
        raw = run_cmd(["nmcli", "-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY", "dev", "wifi", "list"])
        seen = {}
        for line in raw.splitlines():
            parts = line.split(":")
            if len(parts) < 3:
                continue
            in_use = parts[0].strip() == "*"
            ssid = parts[1].strip()
            if not ssid:
                continue
            sig_digits = "".join(ch for ch in parts[2] if ch.isdigit())
            sig = int(sig_digits) if sig_digits else 0
            sec = parts[3].strip() if len(parts) > 3 else ""
            if ssid not in seen or in_use or sig > seen[ssid]["signal"]:
                seen[ssid] = {"active": in_use, "ssid": ssid, "signal": sig, "sec": sec}
        networks = sorted(seen.values(), key=lambda x: (not x["active"], -x["signal"], x["ssid"].lower()))
    return wifi_enabled, networks[:6]


def set_wifi_enabled(enabled):
    if shutil.which("nmcli"):
        subprocess.run(
            ["nmcli", "radio", "wifi", "on" if enabled else "off"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
        )


def rescan_wifi():
    if shutil.which("nmcli"):
        subprocess.run(
            ["nmcli", "dev", "wifi", "rescan"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
        )


def connect_wifi(root, ssid, sec):
    if not shutil.which("nmcli"):
        return
    res = subprocess.run(
        ["nmcli", "dev", "wifi", "connect", ssid],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        check=False,
    )
    if res.returncode != 0 and sec:
        pwd = simpledialog.askstring("Senha Wi-Fi", f"Rede: {ssid}", show="*", parent=root)
        if pwd:
            subprocess.run(
                ["nmcli", "dev", "wifi", "connect", ssid, "password", pwd],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                check=False,
            )


def open_settings(cleanup_fn):
    cleanup_fn()
    if shutil.which("nm-connection-editor"):
        subprocess.Popen(["nm-connection-editor"], start_new_session=True)
    elif shutil.which("gnome-control-center"):
        subprocess.Popen(["gnome-control-center", "network"], start_new_session=True)
    elif shutil.which("xfce4-terminal") and shutil.which("nmtui"):
        subprocess.Popen(["xfce4-terminal", "-e", "nmtui"], start_new_session=True)


def open_connections(cleanup_fn):
    cleanup_fn()
    if shutil.which("xfce4-terminal") and shutil.which("nmtui"):
        subprocess.Popen(["xfce4-terminal", "-e", "nmtui"], start_new_session=True)
    elif shutil.which("nm-connection-editor"):
        subprocess.Popen(["nm-connection-editor"], start_new_session=True)


def main():
    if toggle_existing():
        return

    with open(PID_FILE, "w", encoding="utf-8") as f:
        f.write(str(os.getpid()))

    root = tk.Tk()
    root.overrideredirect(True)
    root.attributes("-topmost", True)
    bg = "#2b2b2b"
    hover_bg = "#3a3a3a"
    fg = "#e6e6e6"
    muted_fg = "#a6a6a6"
    border = "#454545"
    accent = "#4a89dc"
    root.configure(bg=border)

    inner = tk.Frame(root, bg=bg)
    inner.pack(fill="both", expand=True, padx=1, pady=1)

    content = tk.Frame(inner, bg=bg)
    content.pack(fill="both", expand=True, padx=4, pady=4)

    def cleanup():
        try:
            if os.path.exists(PID_FILE):
                os.remove(PID_FILE)
        except Exception:
            pass
        root.destroy()

    def make_row(parent, text_left, text_right="", active=False, command=None):
        row = tk.Frame(parent, bg=bg, cursor="hand2" if command else "arrow")
        row.pack(fill="x", pady=1)

        prefix = "• " if active else "  "
        lbl_l = tk.Label(
            row,
            text=f"{prefix}{text_left}",
            bg=bg,
            fg="#ffffff" if active else fg,
            font=("Sans", 9, "bold" if active else "normal"),
            anchor="w",
        )
        lbl_l.pack(side="left", padx=(4, 12), pady=3)

        if text_right:
            lbl_r = tk.Label(
                row,
                text=text_right,
                bg=bg,
                fg=muted_fg,
                font=("Sans", 8),
                anchor="e",
            )
            lbl_r.pack(side="right", padx=(4, 6), pady=3)
        else:
            lbl_r = None

        widgets = [w for w in (row, lbl_l, lbl_r) if w is not None]

        def on_enter(_e):
            for w in widgets:
                w.configure(bg=hover_bg)

        def on_leave(_e):
            for w in widgets:
                w.configure(bg=bg)

        def on_click(_e):
            if command:
                command()

        for w in widgets:
            w.bind("<Enter>", on_enter)
            w.bind("<Leave>", on_leave)
            if command:
                w.bind("<Button-1>", on_click)
        return row

    def add_sep():
        sep = tk.Frame(content, bg="#3c3c3c", height=1)
        sep.pack(fill="x", padx=4, pady=3)

    def rebuild():
        for w in content.winfo_children():
            w.destroy()

        wifi_on, nets = get_wifi_state()

        top_row = tk.Frame(content, bg=bg)
        top_row.pack(fill="x", pady=(1, 3))

        lbl_wifi = tk.Label(
            top_row,
            text="Sem fio",
            bg=bg,
            fg="#ffffff",
            font=("Sans", 9, "bold"),
        )
        lbl_wifi.pack(side="left", padx=(6, 12), pady=2)

        sw_canvas = tk.Canvas(top_row, width=36, height=18, bg=bg, highlightthickness=0, bd=0, cursor="hand2")
        sw_canvas.pack(side="right", padx=(4, 6), pady=2)
        sw_track = accent if wifi_on else "#555555"
        sw_canvas.create_oval(0, 1, 16, 17, fill=sw_track, outline="")
        sw_canvas.create_oval(20, 1, 36, 17, fill=sw_track, outline="")
        sw_canvas.create_rectangle(8, 1, 28, 17, fill=sw_track, outline="")
        kx = 27 if wifi_on else 9
        sw_canvas.create_oval(kx - 6, 3, kx + 6, 15, fill="#f2f2f2", outline="")

        def toggle_wifi(_e=None):
            set_wifi_enabled(not wifi_on)
            root.after(250, rebuild)

        sw_canvas.bind("<Button-1>", toggle_wifi)

        if wifi_on and nets:
            for item in nets:
                sig_str = f"{item['signal']}%"
                make_row(
                    content,
                    item["ssid"],
                    sig_str,
                    active=item["active"],
                    command=lambda s=item["ssid"], sc=item["sec"]: connect_wifi(root, s, sc),
                )
        elif wifi_on:
            make_row(content, "Nenhuma rede encontrada", "")
        else:
            make_row(content, "Sem fio desligado", "")

        add_sep()

        def do_rescan():
            rescan_wifi()
            root.after(500, rebuild)

        make_row(content, "Procurar novamente por redes sem fio", command=do_rescan)
        make_row(content, "Configurações de rede", command=lambda: open_settings(cleanup))
        make_row(content, "Conexões de rede", command=lambda: open_connections(cleanup))

        root.update_idletasks()
        sw = root.winfo_screenwidth()
        sh = root.winfo_screenheight()
        w = min(max(240, root.winfo_reqwidth()), max(220, sw - 16))
        h = min(max(120, root.winfo_reqheight()), max(120, sh - 72))
        offset_x = max(8, int(sw * 0.06))
        x = max(8, sw - w - offset_x)
        y = max(36, sh - h - 36)
        root.geometry(f"{w}x{h}+{x}+{y}")

    rebuild()
    root.bind("<Escape>", lambda _e: cleanup())
    root.bind("<FocusOut>", lambda _e: cleanup())
    root.focus_force()
    root.mainloop()


if __name__ == "__main__":
    main()
EOF
chmod +x "$HOME/.config/tint2/net-popup.py"

# 11. Popup de volume minimalista sem borda de janela (responsivo)
cat <<'EOF' > "$HOME/.config/tint2/vol-slider.py"
#!/usr/bin/env python3
import os
import shutil
import signal
import subprocess
import tkinter as tk

PID_FILE = f"/tmp/tint2-vol-popup-{os.environ.get('USER', 'user')}.pid"


def toggle_existing():
    if os.path.exists(PID_FILE):
        try:
            with open(PID_FILE, "r", encoding="utf-8") as f:
                old_pid = int(f.read().strip())
            os.kill(old_pid, signal.SIGTERM)
            os.remove(PID_FILE)
            return True
        except Exception:
            try:
                os.remove(PID_FILE)
            except Exception:
                pass
    return False


def get_state():
    vol = 50
    muted = False
    if shutil.which("pactl"):
        try:
            m = subprocess.check_output(
                ["pactl", "get-sink-mute", "@DEFAULT_SINK@"],
                text=True,
                stderr=subprocess.DEVNULL,
            )
            muted = "yes" in m.lower()
            out = subprocess.check_output(
                ["pactl", "get-sink-volume", "@DEFAULT_SINK@"],
                text=True,
                stderr=subprocess.DEVNULL,
            )
            for part in out.split("/"):
                if "%" in part:
                    digits = "".join(ch for ch in part if ch.isdigit())
                    if digits:
                        vol = min(100, max(0, int(digits)))
                        break
        except Exception:
            pass
    elif shutil.which("amixer"):
        try:
            out = subprocess.check_output(
                ["amixer", "get", "Master"],
                text=True,
                stderr=subprocess.DEVNULL,
            )
            muted = "[off]" in out.lower()
            for line in out.splitlines():
                if "%" in line:
                    start = line.find("[")
                    end = line.find("%", start)
                    if start != -1 and end != -1:
                        digits = "".join(ch for ch in line[start:end] if ch.isdigit())
                        if digits:
                            vol = min(100, max(0, int(digits)))
                            break
        except Exception:
            pass
    return vol, muted


def set_volume(val):
    val = min(100, max(0, int(round(val))))
    if shutil.which("pactl"):
        subprocess.run(
            ["pactl", "set-sink-mute", "@DEFAULT_SINK@", "0"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
        )
        subprocess.run(
            ["pactl", "set-sink-volume", "@DEFAULT_SINK@", f"{val}%"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
        )
    elif shutil.which("amixer"):
        subprocess.run(
            ["amixer", "-q", "set", "Master", "unmute", f"{val}%"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
        )


def toggle_mute():
    if shutil.which("pactl"):
        subprocess.run(
            ["pactl", "set-sink-mute", "@DEFAULT_SINK@", "toggle"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
        )
    elif shutil.which("amixer"):
        subprocess.run(
            ["amixer", "-q", "set", "Master", "toggle"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
        )


def main():
    if toggle_existing():
        return

    with open(PID_FILE, "w", encoding="utf-8") as f:
        f.write(str(os.getpid()))

    vol, muted = get_state()

    root = tk.Tk()
    root.overrideredirect(True)
    root.attributes("-topmost", True)
    bg = "#4b4b4b"
    border = "#636363"
    root.configure(bg=border)

    sw = root.winfo_screenwidth()
    sh = root.winfo_screenheight()
    w = min(230, max(160, sw - 24))
    h = 34
    x = max(8, sw - w - 12)
    y = max(36, sh - h - 36)
    root.geometry(f"{w}x{h}+{x}+{y}")

    inner = tk.Frame(root, bg=bg)
    inner.pack(fill="both", expand=True, padx=1, pady=1)

    canvas = tk.Canvas(inner, bg=bg, highlightthickness=0, bd=0, height=32)
    canvas.pack(fill="both", expand=True)

    pad_left = 34
    pad_right = 14
    bar_y = 16
    bar_h = 5
    knob_r = 7
    bar_w = max(40, w - 2 - pad_left - pad_right)

    state = {"vol": vol, "muted": muted, "dragging": False}

    def draw():
        canvas.delete("all")
        icon_col = "#b0b0b0" if state["muted"] or state["vol"] == 0 else "#f0f0f0"
        canvas.create_rectangle(8, 12, 13, 20, fill=icon_col, outline="")
        canvas.create_polygon(13, 12, 19, 7, 19, 25, 13, 20, fill=icon_col, outline="")
        if state["muted"] or state["vol"] == 0:
            canvas.create_line(21, 12, 27, 20, fill="#d9d9d9", width=2)
            canvas.create_line(27, 12, 21, 20, fill="#d9d9d9", width=2)
        else:
            canvas.create_arc(17, 10, 24, 22, start=-55, extent=110, style="arc", outline=icon_col, width=1.8)
            if state["vol"] >= 50:
                canvas.create_arc(18, 7, 28, 25, start=-55, extent=110, style="arc", outline=icon_col, width=1.8)

        x0 = pad_left
        x1 = x0 + bar_w
        canvas.create_line(x0, bar_y, x1, bar_y, fill="#353535", width=bar_h, capstyle="round")

        ratio = 0 if state["muted"] else state["vol"] / 100.0
        kx = x0 + ratio * bar_w
        if ratio > 0:
            canvas.create_line(x0, bar_y, kx, bar_y, fill="#dcdcdc", width=bar_h, capstyle="round")

        canvas.create_oval(
            kx - knob_r,
            bar_y - knob_r,
            kx + knob_r,
            bar_y + knob_r,
            fill="#f2f2f2",
            outline="#383838",
            width=1,
        )

    def update_from_x(mx):
        ratio = min(1.0, max(0.0, (mx - pad_left) / float(bar_w)))
        new_vol = int(round(ratio * 100))
        state["vol"] = new_vol
        state["muted"] = False
        set_volume(new_vol)
        draw()

    def on_click(event):
        if event.x < 30:
            toggle_mute()
            v, m = get_state()
            state["vol"] = v
            state["muted"] = m
            draw()
        else:
            state["dragging"] = True
            update_from_x(event.x)

    def on_drag(event):
        if state["dragging"]:
            update_from_x(event.x)

    def on_release(_event):
        state["dragging"] = False

    def cleanup():
        try:
            if os.path.exists(PID_FILE):
                os.remove(PID_FILE)
        except Exception:
            pass
        root.destroy()

    canvas.bind("<Button-1>", on_click)
    canvas.bind("<B1-Motion>", on_drag)
    canvas.bind("<ButtonRelease-1>", on_release)
    root.bind("<Escape>", lambda _e: cleanup())
    root.bind("<FocusOut>", lambda _e: cleanup())

    draw()
    root.focus_force()
    root.mainloop()


if __name__ == "__main__":
    main()
EOF
chmod +x "$HOME/.config/tint2/vol-slider.py"

# 12. Scripts da barra inferior
cat <<'EOF' > "$HOME/.config/tint2/bottom-workspaces.sh"
#!/bin/sh
CUR=0
if command -v xprop >/dev/null 2>&1; then
  CUR=$(xprop -root _NET_CURRENT_DESKTOP 2>/dev/null | awk -F'= ' '{print $2}' | tr -d ' ')
fi
[ -z "$CUR" ] && CUR=0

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
  printf "  <span foreground=\"#e6eff2\">🖥</span> Rede   |"
else
  printf "  <span foreground=\"#9aaeb6\">🖥</span> Rede   |"
fi
EOF
chmod +x "$HOME/.config/tint2/bottom-net.sh"

cat <<'EOF' > "$HOME/.config/tint2/bottom-vol.sh"
#!/bin/sh
VOL="Vol: --"
ICON="🔊"
COL="#e6eff2"
if command -v pactl >/dev/null 2>&1; then
  MUTE=$(pactl get-sink-mute @DEFAULT_SINK@ 2>/dev/null | awk '{print $2}')
  V=$(pactl get-sink-volume @DEFAULT_SINK@ 2>/dev/null | awk -F'/' 'NR==1 {gsub(/[^0-9]/,"",$2); print $2}')
  if [ "$MUTE" = "yes" ]; then
    VOL="Vol: Mudo"
    ICON="🔇"
    COL="#9aaeb6"
  elif [ -n "$V" ]; then
    [ "$V" -gt 100 ] && V=100
    VOL="Vol: ${V}%"
    if [ "$V" -eq 0 ]; then
      ICON="🔇"
      COL="#9aaeb6"
    elif [ "$V" -lt 50 ]; then
      ICON="🔉"
      COL="#e6eff2"
    else
      ICON="🔊"
      COL="#e6eff2"
    fi
  fi
elif command -v amixer >/dev/null 2>&1; then
  V=$(amixer get Master 2>/dev/null | awk -F'[][]' '/%/ {gsub(/[^0-9]/,"",$2); print $2; exit}')
  if [ -n "$V" ]; then
    [ "$V" -gt 100 ] && V=100
    VOL="Vol: ${V}%"
    if [ "$V" -eq 0 ]; then
      ICON="🔇"
      COL="#9aaeb6"
    elif [ "$V" -lt 50 ]; then
      ICON="🔉"
      COL="#e6eff2"
    else
      ICON="🔊"
      COL="#e6eff2"
    fi
  fi
fi
printf "   <span foreground=\"%s\">%s</span> %s     " "$COL" "$ICON" "$VOL"
EOF
chmod +x "$HOME/.config/tint2/bottom-vol.sh"

BOT_FONT="Sans 9"
if [ "$SCR_W" -lt 1152 ]; then
  BOT_FONT="Sans 8"
fi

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
execp_markup = 1
execp_lclick_command = python3 $HOME/.config/tint2/net-popup.py
execp_font = Sans, Noto Color Emoji 9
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
execp_markup = 1
execp_lclick_command = python3 $HOME/.config/tint2/vol-slider.py
execp_font = $BOT_FONT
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

# 13. Observador de hover via libX11 (detecta a janela tint2-top dinamicamente)
cat <<'EOF' > "$HOME/.config/tint2/top-hover-cursor.py"
#!/usr/bin/env python3
import ctypes
import os
import subprocess
import time

if not os.environ.get("DISPLAY"):
    os.environ["DISPLAY"] = ":0"

USER_NAME = os.environ.get("USER") or "user"
STATE_FILE = f"/tmp/tint2-hover-{USER_NAME}.state"
TMP_FILE = f"{STATE_FILE}.tmp"

class X11Pointer:
    def __init__(self):
        self.lib = None
        self.dpy = None
        self.root = None
        try:
            lib = ctypes.CDLL("libX11.so.6")
            lib.XOpenDisplay.argtypes = [ctypes.c_char_p]
            lib.XOpenDisplay.restype = ctypes.c_void_p
            lib.XDefaultRootWindow.argtypes = [ctypes.c_void_p]
            lib.XDefaultRootWindow.restype = ctypes.c_ulong
            lib.XQueryPointer.argtypes = [
                ctypes.c_void_p,
                ctypes.c_ulong,
                ctypes.POINTER(ctypes.c_ulong),
                ctypes.POINTER(ctypes.c_ulong),
                ctypes.POINTER(ctypes.c_int),
                ctypes.POINTER(ctypes.c_int),
                ctypes.POINTER(ctypes.c_int),
                ctypes.POINTER(ctypes.c_int),
                ctypes.POINTER(ctypes.c_uint),
            ]
            lib.XQueryPointer.restype = ctypes.c_int
            lib.XCloseDisplay.argtypes = [ctypes.c_void_p]

            dpy = lib.XOpenDisplay(os.environ["DISPLAY"].encode("utf-8"))
            if dpy:
                self.lib = lib
                self.dpy = dpy
                self.root = lib.XDefaultRootWindow(dpy)
        except Exception:
            self.lib = None
            self.dpy = None

    def query(self):
        if not self.lib or not self.dpy:
            return None
        try:
            root_ret = ctypes.c_ulong()
            child_ret = ctypes.c_ulong()
            root_x = ctypes.c_int()
            root_y = ctypes.c_int()
            win_x = ctypes.c_int()
            win_y = ctypes.c_int()
            mask = ctypes.c_uint()
            ok = self.lib.XQueryPointer(
                self.dpy,
                self.root,
                ctypes.byref(root_ret),
                ctypes.byref(child_ret),
                ctypes.byref(root_x),
                ctypes.byref(root_y),
                ctypes.byref(win_x),
                ctypes.byref(win_y),
                ctypes.byref(mask),
            )
            if ok:
                return int(root_x.value), int(root_y.value)
        except Exception:
            pass
        return None

    def close(self):
        if self.lib and self.dpy:
            try:
                self.lib.XCloseDisplay(self.dpy)
            except Exception:
                pass
            self.dpy = None

def get_panel_height():
    try:
        out = subprocess.check_output(["xwininfo", "-name", "tint2"], text=True, stderr=subprocess.DEVNULL)
        for line in out.splitlines():
            line = line.strip()
            if line.startswith("Height:"):
                h = int(line.split(":")[1].strip())
                if 16 <= h <= 64:
                    return h
    except Exception:
        pass
    return 30

def detect_item(x, y, panel_h):
    if y < 0 or y > panel_h:
        return ""
    if 0 <= x <= 88:
        return "apps"
    if 96 <= x <= 155:
        return "term"
    if 163 <= x <= 286:
        return "web"
    if 294 <= x <= 345:
        return "file"
    if 353 <= x <= 455:
        return "editor"
    return ""

def write_state(val):
    try:
        with open(TMP_FILE, "w", encoding="utf-8") as f:
            f.write(val)
        os.replace(TMP_FILE, STATE_FILE)
    except Exception:
        pass

def set_cursor(mode):
    try:
        subprocess.run(["xsetroot", "-cursor_name", mode], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
    except Exception:
        pass

write_state("")
set_cursor("left_ptr")
last_item = ""
ptr = X11Pointer()
panel_h = get_panel_height()
ticks = 0

try:
    while True:
        ticks += 1
        if ticks % 60 == 0:
            panel_h = get_panel_height()
        pos = ptr.query()
        item = detect_item(pos[0], pos[1], panel_h) if pos is not None else ""
        if item != last_item:
            write_state(item)
            set_cursor("hand2" if item else "left_ptr")
            last_item = item
        time.sleep(0.05)
finally:
    ptr.close()
EOF
chmod +x "$HOME/.config/tint2/top-hover-cursor.py"

# 14. Conky lateral direito (largura proporcional em telas menores)
CONKY_MIN_W=230
CONKY_MAX_W=250
CONKY_GAP_X=18
if [ "$SCR_W" -lt 1280 ]; then
  CONKY_MIN_W=180
  CONKY_MAX_W=210
  CONKY_GAP_X=12
fi

cat <<EOF > "$HOME/.config/conky/conky.conf"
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
    gap_x = $CONKY_GAP_X,
    gap_y = 48,
    minimum_width = $CONKY_MIN_W,
    maximum_width = $CONKY_MAX_W,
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
\${font DejaVu Sans:bold:size=10}  SISTEMA\${font}
\${hr 1}
Usuário: \${execi 3600 whoami}
Máquina: \${nodename}

\${font DejaVu Sans:bold:size=9}HDD\${font}
\${hr 1}
• Sistema (/):
  \${fs_used /} / \${fs_size /} (\${fs_used_perc /}%)
  \${fs_bar 6 /}

• Home (/home):
  \${fs_used /home} / \${fs_size /home} (\${fs_used_perc /home}%)
  \${fs_bar 6 /home}
]];
EOF

# 15. Autostart do Openbox (Thunar como padrão + xfdesktop com Início, Lixeira e CD/DVD)
cat <<'EOF' > "$HOME/.config/openbox/autostart"
export DISPLAY="${DISPLAY:-:0}"
export XDG_CURRENT_DESKTOP="${XDG_CURRENT_DESKTOP:-XFCE}"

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

xsetroot -cursor_name left_ptr 2>/dev/null || true

if command -v wmctrl >/dev/null 2>&1; then
    wmctrl -n 2 2>/dev/null || true
elif command -v xprop >/dev/null 2>&1; then
    xprop -root -f _NET_NUMBER_OF_DESKTOPS 32c -set _NET_NUMBER_OF_DESKTOPS 2 2>/dev/null || true
fi

XDG_DESKTOP="$(command -v xdg-user-dir >/dev/null 2>&1 && xdg-user-dir DESKTOP || echo "$HOME/Desktop")"
for d in "$XDG_DESKTOP" "$HOME/Desktop" "$HOME/Área de trabalho" "$HOME/Área de Trabalho"; do
  [ -d "$d" ] || continue
  rm -f "$d/Home.desktop" "$d/home.desktop" \
        "$d/Documentos.desktop" "$d/documentos.desktop" \
        "$d/Downloads.desktop" "$d/downloads.desktop" \
        "$d/Lixeira.desktop" "$d/lixeira.desktop"
done

if command -v xfconf-query >/dev/null 2>&1; then
  xfconf-query -c xfce4-desktop -p /desktop-icons/file-icons/show-home -n -t bool -s true 2>/dev/null || true
  xfconf-query -c xfce4-desktop -p /desktop-icons/file-icons/show-trash -n -t bool -s true 2>/dev/null || true
  xfconf-query -c xfce4-desktop -p /desktop-icons/file-icons/show-removable -n -t bool -s true 2>/dev/null || true
  xfconf-query -c xfce4-desktop -p /desktop-icons/file-icons/show-filesystem -n -t bool -s false 2>/dev/null || true
  xfconf-query -c xfce4-desktop -p /desktop-icons/file-icons/show-network-windows -n -t bool -s false 2>/dev/null || true
fi

xfdesktop --quit 2>/dev/null || true
pcmanfm --desktop-off 2>/dev/null || true
killall -q xfdesktop pcmanfm tint2 conky pasystray volumeicon nm-applet 2>/dev/null || true
pkill -f top-hover-cursor.py 2>/dev/null || true
rm -f "/tmp/tint2-hover-${USER:-user}.state" 2>/dev/null || true

(sleep 0.6 && env DISPLAY="$DISPLAY" XDG_CURRENT_DESKTOP="XFCE" nohup xfdesktop >/tmp/xfdesktop.log 2>&1 &)
(sleep 0.9 && tint2 -c "$HOME/.config/tint2/tint2-top.tint2rc" &)
(sleep 1.2 && tint2 -c "$HOME/.config/tint2/tint2-bottom.tint2rc" &)
(sleep 1.6 && conky -c "$HOME/.config/conky/conky.conf" &)
(sleep 1.8 && DISPLAY="$DISPLAY" python3 "$HOME/.config/tint2/top-hover-cursor.py" &)
EOF
chmod +x "$HOME/.config/openbox/autostart"

echo "Configuração completa atualizada: layout adaptativo para qualquer tamanho de tela."
