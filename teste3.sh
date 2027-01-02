#!/usr/bin/env bash
# Esse codigo e do arquivo /home/$USER/setup-openbox-visual.sh
set -euo pipefail

mkdir -p "$HOME/.config/openbox" \
         "$HOME/.config/rofi" \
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
for pkg in wmctrl rofi librsvg2-common fonts-noto-color-emoji fonts-noto-core adwaita-icon-theme papirus-icon-theme pulseaudio-utils libglib2.0-bin xdg-utils thunar xfdesktop4 x11-xserver-utils xfce4-settings python3-tk python3-pil; do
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

# Temas novos para o Gerenciador de Temas (um por vez: se um faltar, os outros sao instalados)
for pkg in arc-theme greybird-gtk-theme numix-gtk-theme blackbird-gtk-theme gnome-themes-extra; do
  if ! dpkg -s "$pkg" >/dev/null 2>&1; then
    sudo apt-get install -y -qq "$pkg" || echo "Aviso: tema $pkg nao instalado."
  fi
done

if command -v xdg-mime >/dev/null 2>&1 && [ -f /usr/share/applications/thunar.desktop ]; then
  xdg-mime default thunar.desktop inode/directory 2>/dev/null || true
fi

if command -v fc-cache >/dev/null 2>&1; then
  fc-cache -f >/dev/null 2>&1 || true
fi

#Esse codigo e do arquivo /home/$USER/.config/tint2/rofi-system-apps.sh
cat <<'EOF' > "$HOME/.config/tint2/rofi-system-apps.sh"
#!/usr/bin/env python3
"""Lancador em grade com rofi: programas instalados, contador e recentes."""
import os
import shlex
import shutil
import subprocess
import textwrap

HOME = os.path.expanduser("~")
DATA_HOME = os.environ.get("XDG_DATA_HOME") or os.path.join(HOME, ".local/share")
STATE_HOME = os.environ.get("XDG_STATE_HOME") or os.path.join(HOME, ".local/state")
THEME = os.path.join(HOME, ".config/rofi/grid.rasi")
RECENT_FILE = os.path.join(STATE_HOME, "rofi-system-apps/recent")
MAX_RECENT = 6
WRAP = 15  # caracteres por linha no nome

# Em ordem de prioridade: o primeiro arquivo com o mesmo nome vence
SOURCES = [
    DATA_HOME,
    os.path.join(DATA_HOME, "flatpak/exports/share"),
    "/var/lib/flatpak/exports/share",
    "/usr/local/share",
    "/usr/share",
    "/var/lib/snapd/desktop",
]


def read_entry(path):
    entry, in_main = {}, False
    with open(path, "r", encoding="utf-8", errors="ignore") as f:
        for raw in f:
            line = raw.strip()
            if line.startswith("["):
                in_main = line == "[Desktop Entry]"
            elif in_main and "=" in line and not line.startswith("#"):
                key, val = line.split("=", 1)
                entry[key.strip()] = val.strip()
    return entry


def command_of(entry):
    """Exec sem os codigos de campo (%f, %U...)."""
    try:
        argv = shlex.split(entry.get("Exec", ""))
    except ValueError:
        return []
    return [a.replace("%%", "%") for a in argv if not (len(a) == 2 and a[0] == "%" and a[1] != "%")]


def localized_name(entry):
    lang = os.environ.get("LC_ALL") or os.environ.get("LC_MESSAGES") or os.environ.get("LANG", "")
    lang = lang.split(".")[0].split("@")[0]
    for key in (f"Name[{lang}]", f"Name[{lang.split('_')[0]}]", "Name"):
        if entry.get(key):
            return entry[key]
    return ""


def usable(entry):
    if entry.get("Type", "Application") != "Application":
        return False
    if "true" in (entry.get("Hidden", "").lower(), entry.get("NoDisplay", "").lower()):
        return False
    desktops = set(filter(None, os.environ.get("XDG_CURRENT_DESKTOP", "XFCE").split(":")))
    only = set(filter(None, entry.get("OnlyShowIn", "").split(";")))
    hide = set(filter(None, entry.get("NotShowIn", "").split(";")))
    if (only and not only & desktops) or hide & desktops:
        return False
    if entry.get("TryExec") and not shutil.which(entry["TryExec"]):
        return False
    argv = command_of(entry)
    return bool(argv) and shutil.which(argv[0]) is not None


def installed_apps():
    apps, seen = {}, set()
    for base in SOURCES:
        root = os.path.join(base, "applications")
        for folder, _, files in os.walk(root):
            for filename in sorted(files):
                path = os.path.join(folder, filename)
                app_id = os.path.relpath(path, root).replace(os.sep, "-")
                if not filename.endswith(".desktop") or app_id in seen:
                    continue
                seen.add(app_id)
                try:
                    entry = read_entry(path)
                except OSError:
                    continue
                name = localized_name(entry)
                if name and usable(entry):
                    apps[app_id] = {"id": app_id, "path": path, "name": name,
                                    "icon": entry.get("Icon", ""), "entry": entry}
    return apps


def two_lines(name):
    return "\n".join(textwrap.wrap(name, WRAP, max_lines=2, placeholder="…")) or name


def rasi_string(text):
    return '"' + text.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'


def load_recent():
    try:
        with open(RECENT_FILE, "r", encoding="utf-8") as f:
            return f.read().split("\n")
    except OSError:
        return []


def save_recent(app_id):
    ids = [app_id] + [i for i in load_recent() if i and i != app_id]
    os.makedirs(os.path.dirname(RECENT_FILE), exist_ok=True)
    with open(RECENT_FILE, "w", encoding="utf-8") as f:
        f.write("\n".join(ids[:MAX_RECENT]))


def recent_theme(recent):
    """Area de recentes: um botao (icone + nome) por programa. Atalhos Alt+1..6."""
    if not recent:
        return 'mainbox { children: [ topbar, listview ]; }'
    # Cada valor entre aspas precisa terminar a sua linha, senao o rofi une tudo ate a aspa seguinte
    boxes = [f"recent{i}" for i in range(len(recent))]
    css = ['mainbox { children: [ topbar, listview, recentarea ]; }',
           f'recentbar {{ children: [ {", ".join(boxes + ["dummy"] * (MAX_RECENT - len(boxes)))} ]; }}']
    for i, app in enumerate(recent):
        action = f'action: "kb-custom-{i + 1}"; cursor: pointer;'
        css.append(f'recent{i} {{ orientation: vertical; spacing: 6px; children: [ icon-r{i}, button-r{i} ]; }}')
        css.append(f'icon-r{i} {{ expand: false; size: 36px; horizontal-align: 0.5; '
                   f'filename: {rasi_string(app["icon"])};\n{action} }}')
        css.append(f'button-r{i} {{ expand: false; horizontal-align: 0.5; font: "Sans 8";\n'
                   f'content: {rasi_string(two_lines(app["name"]))};\n{action} }}')
    return "\n".join(css)


def launch(app):
    save_recent(app["id"])
    if app["entry"].get("Terminal", "").lower() == "true" and shutil.which("xfce4-terminal"):
        args = ["xfce4-terminal", "-x"] + command_of(app["entry"])
    elif shutil.which("gio"):
        args = ["gio", "launch", app["path"]]
    else:
        args = command_of(app["entry"])
    subprocess.Popen(args, cwd=app["entry"].get("Path") or HOME, start_new_session=True,
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def main():
    if not shutil.which("rofi"):
        for fallback in (["wofi", "--show", "drun"], ["xfce4-appfinder"]):
            if shutil.which(fallback[0]):
                os.execvp(fallback[0], fallback)
        return

    installed = installed_apps()
    apps = sorted(installed.values(), key=lambda a: a["name"].casefold())
    recent = [installed[i] for i in load_recent() if i in installed][:MAX_RECENT]

    # Cada linha: texto em ate 2 linhas + icone + nome completo para a busca
    rows = "\x1e".join(f"{two_lines(a['name'])}\0icon\x1f{a['icon']}\x1fmeta\x1f{a['name']}" for a in apps)

    # Onde o rofi procura os icones (nao afeta os programas abertos)
    env = dict(os.environ)
    env["XDG_DATA_DIRS"] = ":".join(SOURCES[1:])

    args = ["rofi", "-dmenu", "-i", "-p", "", "-show-icons", "-icon-theme", "hicolor",
            "-sep", "\\x1e", "-eh", "2", "-format", "i", "-no-custom"]
    if os.path.isfile(THEME):
        args += ["-theme", THEME]
    args += ["-theme-str", recent_theme(recent)]

    result = subprocess.run(args, input=rows, text=True, capture_output=True, env=env)
    code = result.returncode
    if code == 0 and result.stdout.strip().isdigit():
        launch(apps[int(result.stdout)])
    elif 10 <= code < 10 + len(recent):
        launch(recent[code - 10])


if __name__ == "__main__":
    main()
EOF
chmod +x "$HOME/.config/tint2/rofi-system-apps.sh"

#Esse codigo e do arquivo /home/$USER/.config/rofi/grid.rasi
cat <<'EOF' > "$HOME/.config/rofi/grid.rasi"
/* Rofi: grelha de aplicativos com contador e area de recentes */

* {
    bg:          #17191e;
    bg-input:    #36383d;
    bg-sel:      #2a2d35;
    border-c:    #2b2e36;
    fg:          #f1f3f5;
    fg-muted:    #9aa0a6;

    background-color: transparent;
    text-color:       @fg;
    font:             "Sans 10";
    margin:           0;
    padding:          0;
    spacing:          0;
}

window {
    location:         center;
    anchor:           center;
    width:            780px;
    background-color: @bg;
    border:           1px;
    border-color:     @border-c;
    border-radius:    20px;
    padding:          24px 28px;
}

mainbox {
    spacing:  18px;
}

/* campo de pesquisa + quantidade de programas */
topbar {
    orientation: horizontal;
    children:    [ inputbar, countbox ];
    spacing:     12px;
    expand:      false;
}

inputbar {
    expand:           true;
    background-color: @bg-input;
    border:           1px;
    border-color:     #4a4d54;
    border-radius:    999px;
    padding:          12px 18px;
    children:         [ entry ];
}

entry {
    placeholder:       "Pesquisar...";
    placeholder-color: @fg-muted;
    font:              "Sans 11";
}

countbox {
    orientation:      horizontal;
    expand:           false;
    background-color: @bg-sel;
    border-radius:    999px;
    padding:          12px 18px;
    spacing:          6px;
    children:         [ num-filtered-rows, textbox-count ];
}

num-filtered-rows {
    expand: false;
    font:   "Sans Bold 11";
}

textbox-count {
    expand:     false;
    content:    "programas";
    font:       "Sans 11";
    text-color: @fg-muted;
}

listview {
    columns:       6;
    lines:         3;
    fixed-columns: true;
    flow:          horizontal;
    cycle:         false;
    dynamic:       true;
    scrollbar:     false;
    spacing:       10px 12px;
}

element {
    orientation:   vertical;
    padding:       10px 6px;
    spacing:       8px;
    border-radius: 12px;
}

element selected.normal, element selected.active, element selected.urgent {
    background-color: @bg-sel;
}

element-icon {
    size:             52px;
    horizontal-align: 0.5;
}

element-text {
    font:             "Sans 9";
    horizontal-align: 0.5;
    vertical-align:   0.0;
    text-color:       inherit;
}

/* area de recentes (preenchida pelo lancador) */
recentarea {
    orientation:  vertical;
    expand:       false;
    spacing:      10px;
    padding:      14px 0 0 0;
    border:       1px 0 0 0;
    border-color: @border-c;
    children:     [ textbox-recent, recentbar ];
}

textbox-recent {
    expand:     false;
    content:    "Recentes";
    font:       "Sans Bold 9";
    text-color: @fg-muted;
}

recentbar {
    expand:      false;
    orientation: horizontal;
    spacing:     12px;
}
EOF

#Esse codigo e do arquivo /home/$USER/.config/tint2/screen-geom.sh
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

#Esse codigo e do arquivo /home/$USER/.config/tint2/open-default-file-manager.sh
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

if shutil.which("thunar"):
    wrapper = os.path.expanduser("~/.config/tint2/thunar-themed.sh")
    if os.access(wrapper, os.X_OK):
        os.execv(wrapper, [wrapper, target])
    os.execvp("thunar", ["thunar", target])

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

for fm in ("pcmanfm", "nautilus", "dolphin", "nemo", "caja"):
    if shutil.which(fm):
        os.execvp(fm, [fm, target])

if shutil.which("xdg-open"):
    os.execvp("xdg-open", ["xdg-open", target])
EOF
chmod +x "$HOME/.config/tint2/open-default-file-manager.sh"

#Esse codigo e do arquivo /home/$USER/.local/share/backgrounds/openbox-petrol.png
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

#Esse codigo e do arquivo /home/$USER/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml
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

#Esse codigo e do arquivo /home/$USER/.config/openbox/rc.xml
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

#Esse codigo e do arquivo /home/$USER/.config/gtk-3.0/settings.ini
cat <<'EOF' > "$HOME/.config/gtk-3.0/settings.ini"
[Settings]
gtk-application-prefer-dark-theme=1
gtk-font-name=Sans 9
gtk-icon-theme-name=Papirus-Dark
EOF

#Esse codigo e do arquivo /home/$USER/.config/tint2/top-label.sh
cat <<'EOF' > "$HOME/.config/tint2/top-label.sh"
#!/bin/sh
# Modo continuo do tint2 (execp_continuous = 1): imprime uma linha somente quando o hover muda
KEY="$1"
TEXT="$2"
STATE_FILE="/tmp/tint2-hover-${USER:-user}.state"
LAST=""

while :; do
  ACTIVE=""
  if [ -f "$STATE_FILE" ]; then
    read -r ACTIVE < "$STATE_FILE" 2>/dev/null || true
  fi

  if [ "$ACTIVE" = "$KEY" ]; then
    NOW="on"
  else
    NOW="off"
  fi

  if [ "$NOW" != "$LAST" ]; then
    if [ "$NOW" = "on" ]; then
      printf "<span background=\"#0f4c2c\" foreground=\"#e8f8ef\"><b> %s </b></span>\n" "$TEXT"
    else
      printf " %s \n" "$TEXT"
    fi
    LAST="$NOW"
  fi

  # encerra se o tint2 que iniciou este loop nao existir mais
  kill -0 "$PPID" 2>/dev/null || exit 0
  sleep 0.05
done
EOF
chmod +x "$HOME/.config/tint2/top-label.sh"

#Esse codigo e do arquivo /home/$USER/.config/tint2/open-default-browser.sh
cat <<'EOF' > "$HOME/.config/tint2/open-default-browser.sh"
#!/bin/sh
ALT="/etc/alternatives/x-www-browser"
if [ -e "$ALT" ]; then
  REAL=$(readlink -f "$ALT" 2>/dev/null)
  if [ -n "$REAL" ] && [ -x "$REAL" ]; then
    exec "$REAL"
  fi
fi

XWB=$(command -v x-www-browser 2>/dev/null)
if [ -n "$XWB" ]; then
  exec "$XWB"
fi

if [ -x /opt/firefox/firefox ]; then
  exec /opt/firefox/firefox
fi

if command -v sensible-browser >/dev/null 2>&1; then
  exec sensible-browser
fi
for b in firefox-esr firefox chromium google-chrome epiphany; do
  if command -v "$b" >/dev/null 2>&1; then
    exec "$b"
  fi
done
EOF
chmod +x "$HOME/.config/tint2/open-default-browser.sh"

#Esse codigo e do arquivo /home/$USER/.config/tint2/top-metrics.sh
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

NET_STATE="/tmp/tint2-net-${USER:-user}.state"
NET_LOCK="/tmp/tint2-net-${USER:-user}.lock"

check_internet() {
  if command -v curl >/dev/null 2>&1; then
    [ "$(curl -s -m 3 -o /dev/null -w '%{http_code}' http://connectivitycheck.gstatic.com/generate_204 2>/dev/null)" = "204" ] && return 0
    [ "$(curl -s -m 3 -o /dev/null -w '%{http_code}' http://detectportal.firefox.com/success.txt 2>/dev/null)" = "200" ] && return 0
    return 1
  elif command -v wget >/dev/null 2>&1; then
    wget -q -T 3 -t 1 -O /dev/null http://connectivitycheck.gstatic.com/generate_204 >/dev/null 2>&1
    return $?
  elif command -v ping >/dev/null 2>&1; then
    ping -c 1 -W 2 1.1.1.1 >/dev/null 2>&1 || ping -c 1 -W 2 8.8.8.8 >/dev/null 2>&1
    return $?
  fi
  return 1
}

NET_OK=""
if [ -z "$IP" ]; then
  NET_OK="fail"
else
  NOW=$(date +%s)
  LAST=0
  CACHED=""
  [ -f "$NET_STATE" ] && read -r LAST CACHED < "$NET_STATE" 2>/dev/null
  case "$LAST" in ""|*[!0-9]*) LAST=0 ;; esac
  MAXAGE=15
  [ "$CACHED" = "fail" ] && MAXAGE=5
  if [ $((NOW - LAST)) -ge "$MAXAGE" ]; then
    [ -n "$(find "$NET_LOCK" -mmin +1 2>/dev/null)" ] && rm -f "$NET_LOCK"
    if ( set -C; : > "$NET_LOCK" ) 2>/dev/null; then
      (
        if check_internet; then R=ok; else R=fail; fi
        printf '%s %s\n' "$(date +%s)" "$R" > "$NET_STATE.tmp" && mv -f "$NET_STATE.tmp" "$NET_STATE"
        rm -f "$NET_LOCK"
      ) >/dev/null 2>&1 </dev/null &
    fi
  fi
  NET_OK="$CACHED"
fi

case "$NET_OK" in
  ok)   NET="Online <span foreground=\"#2ecc71\">●</span>" ;;
  fail) NET="Offline <span foreground=\"#e74c3c\">○</span>" ;;
  *)    NET="Verificando <span foreground=\"#f1c40f\">◌</span>" ;;
esac
[ -z "$IP" ] && IP="sem IP"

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

#Esse codigo e do arquivo /home/$USER/.config/tint2/tint2-top-left.tint2rc
TOP_FONT="Sans 9"
if [ "$SCR_W" -lt 1152 ]; then
  TOP_FONT="Sans 8"
fi

cat <<EOF > "$HOME/.config/tint2/tint2-top-left.tint2rc"
rounded = 0
border_width = 1
background_color = #0c222b 92
border_color = #1e3e4b 80

panel_items = EEEEEEEEE
panel_size = 55% 30
panel_position = top left horizontal
panel_layer = bottom
panel_background_id = 1
font_shadow = 0

execp = new
execp_name = menu_apps
execp_tooltip =
execp_command = $HOME/.config/tint2/top-label.sh apps "Aplicativos"
execp_interval = 1
execp_has_icon = 0
execp_cache_icon = 0
execp_continuous = 1
execp_markup = 1
execp_lclick_command = $HOME/.config/tint2/rofi-system-apps.sh
execp_font = $TOP_FONT
execp_font_color = #dce7ec 100
execp_padding = 2 0
execp_background_id = 0
execp_centered = 0

execp = new
execp_name = sep1
execp_tooltip =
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

execp = new
execp_name = menu_term
execp_tooltip =
execp_command = $HOME/.config/tint2/top-label.sh term "Terminal"
execp_interval = 1
execp_has_icon = 0
execp_cache_icon = 0
execp_continuous = 1
execp_markup = 1
execp_lclick_command = xfce4-terminal
execp_font = $TOP_FONT
execp_font_color = #dce7ec 100
execp_padding = 2 0
execp_background_id = 0
execp_centered = 0

execp = new
execp_name = sep2
execp_tooltip =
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

execp = new
execp_name = menu_web
execp_tooltip =
execp_command = $HOME/.config/tint2/top-label.sh web "Navegador de Web"
execp_interval = 1
execp_has_icon = 0
execp_cache_icon = 0
execp_continuous = 1
execp_markup = 1
execp_lclick_command = $HOME/.config/tint2/open-default-browser.sh
execp_font = $TOP_FONT
execp_font_color = #dce7ec 100
execp_padding = 2 0
execp_background_id = 0
execp_centered = 0

execp = new
execp_name = sep3
execp_tooltip =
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

execp = new
execp_name = menu_file
execp_tooltip =
execp_command = $HOME/.config/tint2/top-label.sh file "Arquivo"
execp_interval = 1
execp_has_icon = 0
execp_cache_icon = 0
execp_continuous = 1
execp_markup = 1
execp_lclick_command = $HOME/.config/tint2/open-default-file-manager.sh "$HOME"
execp_font = $TOP_FONT
execp_font_color = #dce7ec 100
execp_padding = 2 0
execp_background_id = 0
execp_centered = 0

execp = new
execp_name = sep4
execp_tooltip =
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

execp = new
execp_name = menu_editor
execp_tooltip =
execp_command = $HOME/.config/tint2/top-label.sh editor "Editor de texto"
execp_interval = 1
execp_has_icon = 0
execp_cache_icon = 0
execp_continuous = 1
execp_markup = 1
execp_lclick_command = mousepad
execp_font = $TOP_FONT
execp_font_color = #dce7ec 100
execp_padding = 2 0
execp_background_id = 0
execp_centered = 0
EOF

#Esse codigo e do arquivo /home/$USER/.config/tint2/tint2-top-right.tint2rc
cat <<EOF > "$HOME/.config/tint2/tint2-top-right.tint2rc"
rounded = 0
border_width = 1
background_color = #0c222b 92
border_color = #1e3e4b 80

panel_items = E
panel_size = 45% 30
panel_position = top right horizontal
panel_layer = bottom
panel_background_id = 1
font_shadow = 0

execp = new
execp_name = top_metrics
execp_tooltip =
execp_command = $HOME/.config/tint2/top-metrics.sh
execp_interval = 1
execp_has_icon = 0
execp_cache_icon = 0
execp_continuous = 0
execp_markup = 1
execp_font = $TOP_FONT
execp_font_color = #dce7ec 100
execp_padding = 8 0
execp_background_id = 0
execp_centered = 0
EOF

#Esse codigo e do arquivo /home/$USER/.config/tint2/popup-auto-close.py
cat <<'EOF' > "$HOME/.config/tint2/popup-auto-close.py"
#!/usr/bin/env python3
import ctypes
import os
import threading
import time


def attach_outside_click_close(root, cleanup_fn, grace_sec=0.35):
    stop_evt = threading.Event()
    armed_at = time.monotonic() + grace_sec

    def _watcher():
        if not os.environ.get("DISPLAY"):
            return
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
            if not dpy:
                return
            root_win = lib.XDefaultRootWindow(dpy)
            prev_down = False
            try:
                while not stop_evt.is_set():
                    time.sleep(0.05)
                    if time.monotonic() < armed_at:
                        continue
                    r_ret = ctypes.c_ulong()
                    c_ret = ctypes.c_ulong()
                    rx = ctypes.c_int()
                    ry = ctypes.c_int()
                    wx = ctypes.c_int()
                    wy = ctypes.c_int()
                    mask = ctypes.c_uint()
                    ok = lib.XQueryPointer(
                        dpy,
                        root_win,
                        ctypes.byref(r_ret),
                        ctypes.byref(c_ret),
                        ctypes.byref(rx),
                        ctypes.byref(ry),
                        ctypes.byref(wx),
                        ctypes.byref(wy),
                        ctypes.byref(mask),
                    )
                    if not ok:
                        continue
                    down = bool(mask.value & (256 | 512 | 1024))
                    if down and not prev_down:
                        try:
                            px, py = int(rx.value), int(ry.value)
                            x0 = root.winfo_rootx()
                            y0 = root.winfo_rooty()
                            x1 = x0 + root.winfo_width()
                            y1 = y0 + root.winfo_height()
                            if not (x0 <= px <= x1 and y0 <= py <= y1):
                                root.after(0, cleanup_fn)
                                break
                        except Exception:
                            break
                    prev_down = down
            finally:
                lib.XCloseDisplay(dpy)
        except Exception:
            pass

    t = threading.Thread(target=_watcher, daemon=True)
    t.start()

    def _on_destroy(event):
        if event.widget is root:
            stop_evt.set()

    root.bind("<Destroy>", _on_destroy, add="+")
EOF
chmod +x "$HOME/.config/tint2/popup-auto-close.py"

#Esse codigo e do arquivo /home/$USER/.config/tint2/net-popup.py
cat <<'EOF' > "$HOME/.config/tint2/net-popup.py"
#!/usr/bin/env python3
import importlib.util
import os
import re
import shutil
import signal
import subprocess
import threading
import time
import tkinter as tk

PID_FILE = f"/tmp/tint2-net-popup-{os.environ.get('USER', 'user')}.pid"


def load_auto_close():
    p = os.path.join(os.path.dirname(os.path.abspath(__file__)), "popup-auto-close.py")
    spec = importlib.util.spec_from_file_location("popup_auto_close", p)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod.attach_outside_click_close


def pid_is_ours(pid):
    try:
        with open(f"/proc/{pid}/cmdline", "rb") as f:
            return b"net-popup.py" in f.read()
    except Exception:
        return False


def toggle_existing():
    if not os.path.exists(PID_FILE):
        return False
    old_pid = 0
    try:
        with open(PID_FILE, "r", encoding="utf-8") as f:
            old_pid = int(f.read().strip())
    except Exception:
        pass
    try:
        os.remove(PID_FILE)
    except Exception:
        pass
    if old_pid and old_pid != os.getpid() and pid_is_ours(old_pid):
        try:
            os.kill(old_pid, signal.SIGTERM)
            return True
        except Exception:
            pass
    return False


def run_cmd(args):
    try:
        return subprocess.check_output(args, text=True, stderr=subprocess.DEVNULL)
    except Exception:
        return ""


def split_nmcli(line):
    parts = re.split(r"(?<!\\):", line)
    return [p.replace("\\:", ":").replace("\\\\", "\\") for p in parts]


def is_secured(sec):
    return sec.strip() not in ("", "--")


def get_wifi_state():
    wifi_enabled = True
    out = run_cmd(["nmcli", "radio", "wifi"])
    if out.strip().lower() == "disabled":
        wifi_enabled = False

    networks = []
    if shutil.which("nmcli") and wifi_enabled:
        raw = run_cmd(["nmcli", "-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY", "dev", "wifi", "list", "--rescan", "no"])
        seen = {}
        for line in raw.splitlines():
            parts = split_nmcli(line)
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


def get_saved_wifi():
    saved = set()
    raw = run_cmd(["nmcli", "-t", "-f", "NAME,TYPE", "connection", "show"])
    for line in raw.splitlines():
        parts = split_nmcli(line)
        if len(parts) >= 2 and "wireless" in parts[1]:
            saved.add(parts[0])
    return saved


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


def delete_profile(ssid):
    subprocess.run(
        ["nmcli", "connection", "delete", "id", ssid],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        check=False,
    )


def connect_wifi(ssid, pwd=None, saved=False):
    if not shutil.which("nmcli"):
        return False
    if pwd is not None:
        delete_profile(ssid)
        args = ["nmcli", "--wait", "25", "dev", "wifi", "connect", ssid, "password", pwd]
    elif saved:
        args = ["nmcli", "--wait", "25", "connection", "up", "id", ssid]
    else:
        args = ["nmcli", "--wait", "25", "dev", "wifi", "connect", ssid]
    try:
        res = subprocess.run(
            args,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
            timeout=45,
        )
        ok = res.returncode == 0
    except Exception:
        ok = False
    if not ok and pwd is not None:
        delete_profile(ssid)
    return ok


def run_ok(args, timeout=25):
    try:
        res = subprocess.run(
            args,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
            timeout=timeout,
        )
        return res.returncode == 0
    except Exception:
        return False


def disconnect_wifi(ssid):
    if not shutil.which("nmcli"):
        return False
    if run_ok(["nmcli", "connection", "down", "id", ssid]):
        return True
    raw = run_cmd(["nmcli", "-t", "-f", "DEVICE,TYPE,STATE", "dev"])
    for line in raw.splitlines():
        parts = split_nmcli(line)
        if len(parts) >= 3 and parts[1] == "wifi" and parts[2].startswith("connected"):
            return run_ok(["nmcli", "dev", "disconnect", parts[0]])
    return False


def forget_wifi(ssid):
    if not shutil.which("nmcli"):
        return False
    return run_ok(["nmcli", "connection", "delete", "id", ssid])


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
    err_fg = "#ff6b6b"
    root.configure(bg=border)

    inner = tk.Frame(root, bg=bg)
    inner.pack(fill="both", expand=True, padx=1, pady=1)

    content = tk.Frame(inner, bg=bg)
    content.pack(fill="both", expand=True, padx=4, pady=4)

    closed = {"done": False}
    ui = {"mode": "list", "gen": 0, "rescanned": False, "data": None, "opened": time.monotonic()}

    def release_grab():
        try:
            root.grab_release()
        except Exception:
            pass

    def cleanup():
        if closed["done"]:
            return
        closed["done"] = True
        release_grab()
        try:
            if os.path.exists(PID_FILE):
                os.remove(PID_FILE)
        except Exception:
            pass
        try:
            root.destroy()
        except Exception:
            pass

    def clear():
        release_grab()
        for w in content.winfo_children():
            w.destroy()

    def reposition():
        root.update_idletasks()
        sw = root.winfo_screenwidth()
        sh = root.winfo_screenheight()
        w = min(max(240, root.winfo_reqwidth()), max(220, sw - 16))
        h = min(max(120, root.winfo_reqheight()), max(120, sh - 72))
        offset_x = max(8, int(sw * 0.06))
        x = max(8, sw - w - offset_x)
        y = max(36, sh - h - 36)
        root.geometry(f"{w}x{h}+{x}+{y}")

    def make_row(parent, text_left, text_right="", active=False, command=None, context=None):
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
            if context:
                w.bind("<Button-3>", lambda _e: context())
        return row

    def add_sep():
        sep = tk.Frame(content, bg="#3c3c3c", height=1)
        sep.pack(fill="x", padx=4, pady=3)

    def show_status(text):
        ui["mode"] = "busy"
        clear()
        tk.Label(content, text=text, bg=bg, fg=fg, font=("Sans", 9), anchor="w").pack(
            fill="x", padx=8, pady=10
        )
        reposition()

    def run_task(text, fn, *args):
        result = {}

        def work():
            result["ok"] = fn(*args)

        t = threading.Thread(target=work, daemon=True)
        t.start()
        show_status(text)

        def poll():
            if closed["done"]:
                return
            if t.is_alive():
                root.after(200, poll)
                return
            if result.get("ok"):
                root.after(700, rebuild)
            else:
                show_status("Não foi possível concluir a ação.")
                root.after(1800, rebuild)

        root.after(200, poll)

    def show_actions(item, is_saved):
        ssid = item["ssid"]
        ui["mode"] = "menu"
        clear()
        tk.Label(
            content,
            text=ssid,
            bg=bg,
            fg="#ffffff",
            font=("Sans", 9, "bold"),
            anchor="w",
        ).pack(fill="x", padx=8, pady=(4, 2))
        add_sep()
        if item["active"]:
            make_row(
                content,
                "Desconectar",
                command=lambda: run_task(f"Desconectando de {ssid}...", disconnect_wifi, ssid),
            )
        if is_saved:
            make_row(
                content,
                "Esquecer rede",
                command=lambda: run_task(f"Esquecendo {ssid}...", forget_wifi, ssid),
            )
        add_sep()
        make_row(content, "Voltar", command=lambda: rebuild())
        reposition()

    def start_connect(ssid, sec, pwd=None, saved=False):
        result = {}

        def work():
            result["ok"] = connect_wifi(ssid, pwd, saved)

        t = threading.Thread(target=work, daemon=True)
        t.start()
        show_status(f"Conectando a {ssid}...")

        def poll():
            if closed["done"]:
                return
            if t.is_alive():
                root.after(200, poll)
                return
            if result.get("ok"):
                cleanup()
            elif is_secured(sec):
                show_password(ssid, sec, "Não foi possível conectar. Verifique a senha.", saved)
            else:
                show_status("Falha ao conectar.")
                root.after(1800, rebuild)

        root.after(200, poll)

    def show_password(ssid, sec, error="", saved=False):
        ui["mode"] = "password"
        clear()

        tk.Label(
            content,
            text=f"Senha da rede “{ssid}”",
            bg=bg,
            fg="#ffffff",
            font=("Sans", 9, "bold"),
            anchor="w",
        ).pack(fill="x", padx=6, pady=(4, 2))

        entry = tk.Entry(
            content,
            show="*",
            bg="#3a3a3a",
            fg="#ffffff",
            insertbackground="#ffffff",
            relief="flat",
            highlightthickness=1,
            highlightbackground="#555555",
            highlightcolor=accent,
            font=("Sans", 10),
            width=28,
        )
        entry.pack(fill="x", padx=6, pady=4, ipady=4)

        show_var = tk.BooleanVar(value=False)

        def toggle_show():
            entry.configure(show="" if show_var.get() else "*")

        tk.Checkbutton(
            content,
            text="Mostrar senha",
            variable=show_var,
            command=toggle_show,
            bg=bg,
            fg=muted_fg,
            selectcolor=bg,
            activebackground=bg,
            activeforeground=fg,
            highlightthickness=0,
            bd=0,
            font=("Sans", 8),
            anchor="w",
        ).pack(fill="x", padx=6)

        if saved and not error:
            error = "Deixe em branco para usar a senha salva."
        msg = tk.Label(
            content,
            text=error,
            bg=bg,
            fg=err_fg,
            font=("Sans", 8),
            anchor="w",
            wraplength=240,
            justify="left",
        )
        msg.pack(fill="x", padx=6, pady=(2, 0))

        def submit(_e=None):
            pwd = entry.get()
            if not pwd:
                if saved:
                    start_connect(ssid, sec, saved=True)
                else:
                    msg.configure(text="Digite a senha.")
                return "break"
            start_connect(ssid, sec, pwd)
            return "break"

        btns = tk.Frame(content, bg=bg)
        btns.pack(fill="x", padx=6, pady=(6, 4))
        tk.Button(
            btns,
            text="Conectar",
            command=submit,
            bg=accent,
            fg="#ffffff",
            activebackground="#5b9ae8",
            activeforeground="#ffffff",
            relief="flat",
            bd=0,
            padx=12,
            pady=3,
            cursor="hand2",
            font=("Sans", 9, "bold"),
        ).pack(side="right")
        tk.Button(
            btns,
            text="Cancelar",
            command=lambda: rebuild(),
            bg="#444444",
            fg=fg,
            activebackground="#555555",
            activeforeground="#ffffff",
            relief="flat",
            bd=0,
            padx=12,
            pady=3,
            cursor="hand2",
            font=("Sans", 9),
        ).pack(side="right", padx=(0, 6))

        entry.bind("<Return>", submit)
        entry.bind("<KP_Enter>", submit)
        entry.bind("<Button-1>", lambda _e: entry.focus_force())

        reposition()

        def grab_keyboard(attempt=0):
            if closed["done"] or ui["mode"] != "password":
                return
            try:
                root.update_idletasks()
                root.grab_set_global()
                root.focus_force()
                entry.focus_force()
                entry.focus_set()
            except tk.TclError:
                if attempt < 30:
                    root.after(80, lambda: grab_keyboard(attempt + 1))
                else:
                    try:
                        root.focus_force()
                        entry.focus_force()
                    except Exception:
                        pass

        root.after(60, grab_keyboard)

    def fetch_async(callback):
        result = {}

        def work():
            wifi_on, nets = get_wifi_state()
            saved = get_saved_wifi() if wifi_on else set()
            result["data"] = (wifi_on, nets, saved)

        t = threading.Thread(target=work, daemon=True)
        t.start()

        def poll():
            if closed["done"]:
                return
            if t.is_alive():
                root.after(60, poll)
                return
            callback(result.get("data", (True, [], set())))

        root.after(60, poll)

    def render(data, loading=False):
        wifi_on, nets, saved = data
        clear()

        top_row = tk.Frame(content, bg=bg)
        top_row.pack(fill="x", pady=(1, 3))

        tk.Label(
            top_row,
            text="Sem fio",
            bg=bg,
            fg="#ffffff",
            font=("Sans", 9, "bold"),
        ).pack(side="left", padx=(6, 12), pady=2)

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
            ui["data"] = None
            root.after(250, rebuild)

        sw_canvas.bind("<Button-1>", toggle_wifi)

        def on_network_click(item):
            ssid = item["ssid"]
            sec = item["sec"]
            if item["active"]:
                return
            if not is_secured(sec):
                start_connect(ssid, sec)
            else:
                show_password(ssid, sec, saved=(ssid in saved))

        def on_network_context(item):
            is_saved = item["ssid"] in saved
            if item["active"] or is_saved:
                show_actions(item, is_saved)

        if wifi_on and nets:
            for item in nets:
                label_right = f"{item['signal']}%"
                if is_secured(item["sec"]):
                    label_right = f"🔒 {label_right}"
                make_row(
                    content,
                    item["ssid"],
                    label_right,
                    active=item["active"],
                    command=lambda it=item: on_network_click(it),
                    context=lambda it=item: on_network_context(it),
                )
        elif wifi_on and loading:
            make_row(content, "Procurando redes...", "")
        elif wifi_on:
            make_row(content, "Nenhuma rede encontrada", "")
        else:
            make_row(content, "Sem fio desligado", "")

        add_sep()

        def rescan_and_wait():
            rescan_wifi()
            time.sleep(2.0)
            return True

        def do_rescan():
            ui["rescanned"] = True
            run_task("Procurando redes...", rescan_and_wait)

        make_row(content, "Procurar novamente por redes sem fio", command=do_rescan)
        make_row(content, "Configurações de rede", command=lambda: open_settings(cleanup))
        make_row(content, "Conexões de rede", command=lambda: open_connections(cleanup))

        reposition()

    def still_listing(gen):
        return (not closed["done"]) and gen == ui["gen"] and ui["mode"] == "list"

    def background_rescan(gen):
        def work():
            rescan_wifi()

        t = threading.Thread(target=work, daemon=True)
        t.start()

        def quiet_refresh():
            if not still_listing(gen):
                return

            def on_new(data):
                if still_listing(gen) and data != ui["data"]:
                    ui["data"] = data
                    render(data)

            fetch_async(on_new)

        def poll():
            if not still_listing(gen):
                return
            if t.is_alive():
                root.after(200, poll)
                return
            root.after(1500, quiet_refresh)

        root.after(200, poll)

    def rebuild():
        ui["mode"] = "list"
        ui["gen"] += 1
        gen = ui["gen"]
        render(ui["data"] if ui["data"] else (True, [], set()), loading=True)

        def on_data(data):
            if not still_listing(gen):
                return
            ui["data"] = data
            render(data)
            if not ui["rescanned"]:
                ui["rescanned"] = True
                background_rescan(gen)

        fetch_async(on_data)

    def on_focus_out(e):
        if time.monotonic() - ui["opened"] < 0.8:
            return
        if e.widget is root and ui["mode"] in ("list", "menu"):
            cleanup()

    rebuild()
    attach_auto_close = load_auto_close()
    attach_auto_close(root, cleanup)
    root.bind("<Escape>", lambda _e: cleanup())
    root.bind("<FocusOut>", on_focus_out)
    root.focus_force()
    root.mainloop()


if __name__ == "__main__":
    main()
EOF
chmod +x "$HOME/.config/tint2/net-popup.py"

#Esse codigo e do arquivo /home/$USER/.config/tint2/vol-slider.py
cat <<'EOF' > "$HOME/.config/tint2/vol-slider.py"
#!/usr/bin/env python3
import importlib.util
import os
import shutil
import signal
import subprocess
import tkinter as tk

PID_FILE = f"/tmp/tint2-vol-popup-{os.environ.get('USER', 'user')}.pid"


def load_auto_close():
    p = os.path.join(os.path.dirname(os.path.abspath(__file__)), "popup-auto-close.py")
    spec = importlib.util.spec_from_file_location("popup_auto_close", p)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod.attach_outside_click_close


def pid_is_ours(pid):
    try:
        with open(f"/proc/{pid}/cmdline", "rb") as f:
            return b"vol-slider.py" in f.read()
    except Exception:
        return False


def toggle_existing():
    if not os.path.exists(PID_FILE):
        return False
    old_pid = 0
    try:
        with open(PID_FILE, "r", encoding="utf-8") as f:
            old_pid = int(f.read().strip())
    except Exception:
        pass
    try:
        os.remove(PID_FILE)
    except Exception:
        pass
    if old_pid and old_pid != os.getpid() and pid_is_ours(old_pid):
        try:
            os.kill(old_pid, signal.SIGTERM)
            return True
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

    closed = {"done": False}

    def cleanup():
        if closed["done"]:
            return
        closed["done"] = True
        try:
            if os.path.exists(PID_FILE):
                os.remove(PID_FILE)
        except Exception:
            pass
        try:
            root.destroy()
        except Exception:
            pass

    canvas.bind("<Button-1>", on_click)
    canvas.bind("<B1-Motion>", on_drag)
    canvas.bind("<ButtonRelease-1>", on_release)
    attach_auto_close = load_auto_close()
    attach_auto_close(root, cleanup)
    root.bind("<Escape>", lambda _e: cleanup())
    root.bind("<FocusOut>", lambda _e: cleanup())

    draw()
    root.focus_force()
    root.mainloop()


if __name__ == "__main__":
    main()
EOF
chmod +x "$HOME/.config/tint2/vol-slider.py"

#Esse codigo e do arquivo /home/$USER/.config/tint2/power-popup.py
cat <<'EOF' > "$HOME/.config/tint2/power-popup.py"
#!/usr/bin/env python3
import importlib.util
import os
import shutil
import signal
import subprocess
import tkinter as tk

PID_FILE = f"/tmp/tint2-power-popup-{os.environ.get('USER', 'user')}.pid"


def load_auto_close():
    p = os.path.join(os.path.dirname(os.path.abspath(__file__)), "popup-auto-close.py")
    spec = importlib.util.spec_from_file_location("popup_auto_close", p)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod.attach_outside_click_close


def pid_is_ours(pid):
    try:
        with open(f"/proc/{pid}/cmdline", "rb") as f:
            return b"power-popup.py" in f.read()
    except Exception:
        return False


def toggle_existing():
    if not os.path.exists(PID_FILE):
        return False
    old_pid = 0
    try:
        with open(PID_FILE, "r", encoding="utf-8") as f:
            old_pid = int(f.read().strip())
    except Exception:
        pass
    try:
        os.remove(PID_FILE)
    except Exception:
        pass
    if old_pid and old_pid != os.getpid() and pid_is_ours(old_pid):
        try:
            os.kill(old_pid, signal.SIGTERM)
            return True
        except Exception:
            pass
    return False


def run_action(action):
    if action == "poweroff":
        cmds = [
            ["systemctl", "poweroff"],
            ["loginctl", "poweroff"],
            ["xfce4-session-logout", "--halt"],
        ]
    elif action == "reboot":
        cmds = [
            ["systemctl", "reboot"],
            ["loginctl", "reboot"],
            ["xfce4-session-logout", "--reboot"],
        ]
    else:
        cmds = [
            ["openbox", "--exit"],
            ["xfce4-session-logout", "--logout"],
            ["pkill", "-TERM", "-u", str(os.getuid()), "openbox"],
        ]
    for args in cmds:
        if shutil.which(args[0]):
            subprocess.Popen(args, start_new_session=True)
            break


def main():
    if toggle_existing():
        return

    with open(PID_FILE, "w", encoding="utf-8") as f:
        f.write(str(os.getpid()))

    root = tk.Tk()
    root.overrideredirect(True)
    root.attributes("-topmost", True)
    bg = "#0c222b"
    hover_bg = "#184657"
    fg = "#e6eff2"
    border = "#529db8"
    root.configure(bg=border)

    inner = tk.Frame(root, bg=bg)
    inner.pack(fill="both", expand=True, padx=1, pady=1)

    content = tk.Frame(inner, bg=bg)
    content.pack(fill="both", expand=True, padx=4, pady=4)

    closed = {"done": False}

    def cleanup():
        if closed["done"]:
            return
        closed["done"] = True
        try:
            if os.path.exists(PID_FILE):
                os.remove(PID_FILE)
        except Exception:
            pass
        try:
            root.destroy()
        except Exception:
            pass

    def trigger(action):
        cleanup()
        run_action(action)

    options = [
        ("Desligar", "poweroff", "#ff5252"),
        ("Encerrar sessão", "logout", fg),
        ("Reiniciar", "reboot", "#4fc3f7"),
    ]

    for label, action, color in options:
        row = tk.Frame(content, bg=bg, cursor="hand2")
        row.pack(fill="x", pady=1)
        lbl = tk.Label(
            row,
            text=f"  {label}",
            bg=bg,
            fg=color,
            font=("Sans", 9, "bold"),
            anchor="w",
        )
        lbl.pack(fill="x", padx=6, pady=4)

        def on_enter(_e, r=row, l=lbl):
            r.configure(bg=hover_bg)
            l.configure(bg=hover_bg)

        def on_leave(_e, r=row, l=lbl):
            r.configure(bg=bg)
            l.configure(bg=bg)

        def on_click(_e, act=action):
            trigger(act)

        for w in (row, lbl):
            w.bind("<Enter>", on_enter)
            w.bind("<Leave>", on_leave)
            w.bind("<Button-1>", on_click)

    root.update_idletasks()
    sw = root.winfo_screenwidth()
    sh = root.winfo_screenheight()
    w = max(175, root.winfo_reqwidth())
    h = max(92, root.winfo_reqheight())
    x = 8
    y = max(36, sh - h - 34)
    root.geometry(f"{w}x{h}+{x}+{y}")

    attach_auto_close = load_auto_close()
    attach_auto_close(root, cleanup)
    root.bind("<Escape>", lambda _e: cleanup())
    root.bind("<FocusOut>", lambda _e: cleanup())
    root.focus_force()
    root.mainloop()


if __name__ == "__main__":
    main()
EOF
chmod +x "$HOME/.config/tint2/power-popup.py"

#Esse codigo e do arquivo /home/$USER/.config/tint2/cal-popup.py
cat <<'EOF' > "$HOME/.config/tint2/cal-popup.py"
#!/usr/bin/env python3
import calendar
import datetime
import importlib.util
import os
import shutil
import signal
import subprocess
import tkinter as tk

PID_FILE = f"/tmp/tint2-cal-popup-{os.environ.get('USER', 'user')}.pid"

MESES = ["janeiro", "fevereiro", "março", "abril", "maio", "junho",
         "julho", "agosto", "setembro", "outubro", "novembro", "dezembro"]
DIAS_LONGO = ["segunda", "terça", "quarta", "quinta", "sexta", "sábado", "domingo"]
DIAS_CURTO = ["Dom", "Seg", "Ter", "Qua", "Qui", "Sex", "Sáb"]


def load_auto_close():
    p = os.path.join(os.path.dirname(os.path.abspath(__file__)), "popup-auto-close.py")
    spec = importlib.util.spec_from_file_location("popup_auto_close", p)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod.attach_outside_click_close


def pid_is_ours(pid):
    try:
        with open(f"/proc/{pid}/cmdline", "rb") as f:
            return b"cal-popup.py" in f.read()
    except Exception:
        return False


def toggle_existing():
    if not os.path.exists(PID_FILE):
        return False
    old_pid = 0
    try:
        with open(PID_FILE, "r", encoding="utf-8") as f:
            old_pid = int(f.read().strip())
    except Exception:
        pass
    try:
        os.remove(PID_FILE)
    except Exception:
        pass
    if old_pid and old_pid != os.getpid() and pid_is_ours(old_pid):
        try:
            os.kill(old_pid, signal.SIGTERM)
            return True
        except Exception:
            pass
    return False


def open_datetime_settings(cleanup_fn):
    cleanup_fn()
    if shutil.which("gnome-control-center"):
        subprocess.Popen(["gnome-control-center", "datetime"], start_new_session=True)
    elif shutil.which("cinnamon-settings"):
        subprocess.Popen(["cinnamon-settings", "calendar"], start_new_session=True)
    elif shutil.which("xfce4-terminal"):
        subprocess.Popen(
            ["xfce4-terminal", "-e", "sudo dpkg-reconfigure tzdata"],
            start_new_session=True,
        )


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
    muted_fg = "#7d7d7d"
    border = "#454545"
    today_bg = "#4a4a4a"
    root.configure(bg=border)

    inner = tk.Frame(root, bg=bg)
    inner.pack(fill="both", expand=True, padx=1, pady=1)

    content = tk.Frame(inner, bg=bg)
    content.pack(fill="both", expand=True, padx=8, pady=6)

    closed = {"done": False}

    def cleanup():
        if closed["done"]:
            return
        closed["done"] = True
        try:
            if os.path.exists(PID_FILE):
                os.remove(PID_FILE)
        except Exception:
            pass
        try:
            root.destroy()
        except Exception:
            pass

    hoje = datetime.date.today()
    view = {"y": hoje.year, "m": hoje.month}
    cal = calendar.Calendar(firstweekday=6)

    def shift_month(delta):
        m = view["m"] - 1 + delta
        view["y"] = min(9999, max(1, view["y"] + m // 12))
        view["m"] = m % 12 + 1
        rebuild()

    def shift_year(delta):
        view["y"] = min(9999, max(1, view["y"] + delta))
        rebuild()

    def goto(date):
        view["y"], view["m"] = date.year, date.month
        rebuild()

    def hover_label(text, command=None, font=("Sans", 9), fg_color=fg):
        lbl = tk.Label(content, text=text, bg=bg, fg=fg_color, font=font,
                       cursor="hand2" if command else "arrow")
        if command:
            lbl.bind("<Enter>", lambda _e, w=lbl: w.configure(bg=hover_bg))
            lbl.bind("<Leave>", lambda _e, w=lbl: w.configure(bg=bg))
            lbl.bind("<Button-1>", lambda _e: command())
        return lbl

    def rebuild():
        for w in content.winfo_children():
            w.destroy()

        titulo = f"{DIAS_LONGO[hoje.weekday()]}, {hoje.day} de {MESES[hoje.month - 1]} de {hoje.year}"
        tk.Label(content, text=titulo, bg=bg, fg=muted_fg, font=("Sans", 9)).grid(
            row=0, column=0, columnspan=7, sticky="w", pady=(0, 6))

        nav = tk.Frame(content, bg=bg)
        nav.grid(row=1, column=0, columnspan=7, sticky="ew", pady=(0, 4))

        left = tk.Frame(nav, bg=bg)
        left.pack(side="left")
        for txt, cmd in (("◄", lambda: shift_month(-1)),):
            b = tk.Label(left, text=txt, bg=bg, fg=fg, font=("Sans", 9), cursor="hand2")
            b.bind("<Enter>", lambda _e, w=b: w.configure(bg=hover_bg))
            b.bind("<Leave>", lambda _e, w=b: w.configure(bg=bg))
            b.bind("<Button-1>", lambda _e, c=cmd: c())
            b.pack(side="left", padx=2)
        tk.Label(left, text=MESES[view["m"] - 1], bg=bg, fg=fg,
                 font=("Sans", 9), width=9).pack(side="left")
        b = tk.Label(left, text="►", bg=bg, fg=fg, font=("Sans", 9), cursor="hand2")
        b.bind("<Enter>", lambda _e, w=b: w.configure(bg=hover_bg))
        b.bind("<Leave>", lambda _e, w=b: w.configure(bg=bg))
        b.bind("<Button-1>", lambda _e: shift_month(1))
        b.pack(side="left", padx=2)

        right = tk.Frame(nav, bg=bg)
        right.pack(side="right")
        b = tk.Label(right, text="◄", bg=bg, fg=fg, font=("Sans", 9), cursor="hand2")
        b.bind("<Enter>", lambda _e, w=b: w.configure(bg=hover_bg))
        b.bind("<Leave>", lambda _e, w=b: w.configure(bg=bg))
        b.bind("<Button-1>", lambda _e: shift_year(-1))
        b.pack(side="left", padx=2)
        tk.Label(right, text=str(view["y"]), bg=bg, fg=fg,
                 font=("Sans", 9), width=5).pack(side="left")
        b = tk.Label(right, text="►", bg=bg, fg=fg, font=("Sans", 9), cursor="hand2")
        b.bind("<Enter>", lambda _e, w=b: w.configure(bg=hover_bg))
        b.bind("<Leave>", lambda _e, w=b: w.configure(bg=bg))
        b.bind("<Button-1>", lambda _e: shift_year(1))
        b.pack(side="left", padx=2)

        for c, nome in enumerate(DIAS_CURTO):
            tk.Label(content, text=nome, bg=bg, fg=fg, font=("Sans", 8, "bold"),
                     width=4).grid(row=2, column=c, pady=(2, 2))

        semanas = cal.monthdatescalendar(view["y"], view["m"])
        while len(semanas) < 6:
            ultimo = semanas[-1][-1]
            semanas.append([ultimo + datetime.timedelta(days=i + 1) for i in range(7)])

        for r, semana in enumerate(semanas[:6]):
            for c, d in enumerate(semana):
                outro_mes = d.month != view["m"]
                eh_hoje = d == hoje
                lbl = tk.Label(
                    content,
                    text=str(d.day),
                    width=4,
                    bg=today_bg if eh_hoje else bg,
                    fg=muted_fg if outro_mes else ("#ffffff" if eh_hoje else fg),
                    font=("Sans", 9, "bold" if eh_hoje else "normal"),
                    cursor="hand2" if outro_mes else "arrow",
                )
                lbl.grid(row=3 + r, column=c, pady=1, ipady=2)
                if outro_mes:
                    lbl.bind("<Button-1>", lambda _e, dd=d: goto(dd))

        tk.Frame(content, bg="#3c3c3c", height=1).grid(
            row=9, column=0, columnspan=7, sticky="ew", pady=(6, 4))
        rodape = hover_label("Configurações de data e hora...",
                             lambda: open_datetime_settings(cleanup))
        rodape.grid(row=10, column=0, columnspan=7, sticky="w")

        root.update_idletasks()
        sw = root.winfo_screenwidth()
        sh = root.winfo_screenheight()
        w = root.winfo_reqwidth()
        h = root.winfo_reqheight()
        x = max(8, sw - w - 8)
        y = max(36, sh - h - 34)
        root.geometry(f"{w}x{h}+{x}+{y}")

    rebuild()
    attach_auto_close = load_auto_close()
    attach_auto_close(root, cleanup)
    root.bind("<Escape>", lambda _e: cleanup())
    root.bind("<FocusOut>", lambda e: cleanup() if e.widget is root else None)
    root.focus_force()
    root.mainloop()


if __name__ == "__main__":
    main()
EOF
chmod +x "$HOME/.config/tint2/cal-popup.py"

#Esse codigo e do arquivo /home/$USER/.config/tint2/bottom-power.sh
cat <<'EOF' > "$HOME/.config/tint2/bottom-power.sh"
#!/bin/sh
FONT_FACE="Sans"
if command -v fc-list >/dev/null 2>&1; then
  FACE=$(fc-list :charset=23fb family 2>/dev/null | head -n 1 | cut -d',' -f1 | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
  if [ -n "$FACE" ]; then
    FONT_FACE="$FACE"
  fi
fi
printf "<span font_desc=\"%s Bold 12\" foreground=\"#e53935\">⏻</span>" "$FONT_FACE"
EOF
chmod +x "$HOME/.config/tint2/bottom-power.sh"

#Esse codigo e do arquivo /home/$USER/.config/tint2/bottom-net.sh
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

#Esse codigo e do arquivo /home/$USER/.config/tint2/bottom-vol.sh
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

#Esse codigo e do arquivo /home/$USER/.config/tint2/make-cal-icon.py
cat <<'EOF' > "$HOME/.config/tint2/make-cal-icon.py"
#!/usr/bin/env python3
import os
import struct
import subprocess
import sys
import zlib

DAY = str(int(sys.argv[1]))
OUT = sys.argv[2]
SIZE = 24
SS = 4

BODY = (242, 245, 247, 255)
EDGE = (144, 164, 174, 255)
HEADER = (211, 47, 47, 255)
RING = (55, 71, 79, 255)
INK = (38, 50, 56, 255)


def find_bold_font():
    cands = [
        "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
        "/usr/share/fonts/truetype/noto/NotoSans-Bold.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf",
        "/usr/share/fonts/TTF/DejaVuSans-Bold.ttf",
    ]
    try:
        f = subprocess.check_output(
            ["fc-match", "-f", "%{file}", "Sans:bold"], text=True, stderr=subprocess.DEVNULL
        ).strip()
        if f:
            cands.append(f)
    except Exception:
        pass
    for c in cands:
        if os.path.isfile(c):
            return c
    return None


def render_pil(out):
    from PIL import Image, ImageChops, ImageDraw, ImageFont

    s = SS
    w = SIZE * s
    font_path = find_bold_font()
    if not font_path:
        raise RuntimeError("sem fonte")
    px = (11 if len(DAY) > 1 else 14) * s
    font = ImageFont.truetype(font_path, px)

    img = Image.new("RGBA", (w, w), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    box = [2 * s, 3 * s, 22 * s - 1, 23 * s - 1]
    d.rounded_rectangle(box, radius=3 * s, fill=BODY, outline=EDGE, width=s)

    shape = Image.new("L", (w, w), 0)
    ImageDraw.Draw(shape).rounded_rectangle(box, radius=3 * s, fill=255)
    band = Image.new("L", (w, w), 0)
    ImageDraw.Draw(band).rectangle([0, 0, w, 9 * s - 1], fill=255)
    mask = ImageChops.multiply(shape, band)
    img.paste(Image.new("RGBA", (w, w), HEADER), (0, 0), mask)

    for x in (6, 16):
        d.rounded_rectangle([x * s, 1 * s, (x + 2) * s - 1, 5 * s], radius=s, fill=RING)

    bb = d.textbbox((0, 0), DAY, font=font)
    tx = 12 * s - (bb[0] + bb[2]) / 2
    ty = 16.2 * s - (bb[1] + bb[3]) / 2
    d.text((tx, ty), DAY, font=font, fill=INK)

    img.resize((SIZE, SIZE), Image.LANCZOS).save(out, "PNG")


GLYPHS = {
    "0": ("111", "101", "101", "101", "111"),
    "1": ("010", "110", "010", "010", "111"),
    "2": ("111", "001", "111", "100", "111"),
    "3": ("111", "001", "111", "001", "111"),
    "4": ("101", "101", "111", "001", "001"),
    "5": ("111", "100", "111", "001", "111"),
    "6": ("111", "100", "111", "101", "111"),
    "7": ("111", "001", "001", "001", "001"),
    "8": ("111", "101", "111", "101", "111"),
    "9": ("111", "101", "111", "001", "111"),
}


def in_rrect(x, y, x0, y0, x1, y1, r):
    if x < x0 or x > x1 or y < y0 or y > y1:
        return False
    cx = min(max(x, x0 + r), x1 - r)
    cy = min(max(y, y0 + r), y1 - r)
    return (x - cx) ** 2 + (y - cy) ** 2 <= r * r


def render_pure(out):
    n = len(DAY)
    cell = 2.0 if n > 1 else 2.5
    gap = 1.0
    tw = n * 3 * cell + (n - 1) * gap
    th = 5 * cell
    left = 12 - tw / 2
    top = 16.2 - th / 2

    def digit_hit(fx, fy):
        if not (top <= fy < top + th):
            return False
        for i, ch in enumerate(DAY):
            gx = left + i * (3 * cell + gap)
            if gx <= fx < gx + 3 * cell:
                col = int((fx - gx) // cell)
                row = int((fy - top) // cell)
                return GLYPHS[ch][row][col] == "1"
        return False

    def sample(fx, fy):
        for rx in (6, 16):
            if in_rrect(fx, fy, rx, 1, rx + 2, 5, 0.6):
                return RING
        if in_rrect(fx, fy, 2, 3, 22, 23, 3):
            if not in_rrect(fx, fy, 3, 4, 21, 22, 2):
                return EDGE
            if fy < 9:
                return HEADER
            if digit_hit(fx, fy):
                return INK
            return BODY
        return (0, 0, 0, 0)

    rows = []
    for y in range(SIZE):
        row = bytearray([0])
        for x in range(SIZE):
            r = g = b = a = 0
            for sy in range(SS):
                for sx in range(SS):
                    cr, cg, cb, ca = sample(x + (sx + 0.5) / SS, y + (sy + 0.5) / SS)
                    r += cr * ca
                    g += cg * ca
                    b += cb * ca
                    a += ca
            if a:
                row += bytes((int(r / a), int(g / a), int(b / a), int(a / (SS * SS))))
            else:
                row += b"\x00\x00\x00\x00"
        rows.append(bytes(row))

    def chunk(tag, data):
        body = tag + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", SIZE, SIZE, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(b"".join(rows), 9))
    png += chunk(b"IEND", b"")
    with open(out, "wb") as f:
        f.write(png)


def main():
    os.makedirs(os.path.dirname(os.path.abspath(OUT)), exist_ok=True)
    tmp = OUT + ".tmp.png"
    try:
        try:
            render_pil(tmp)
        except Exception:
            render_pure(tmp)
        os.replace(tmp, OUT)
    finally:
        if os.path.exists(tmp):
            os.remove(tmp)


if __name__ == "__main__":
    main()
EOF
chmod +x "$HOME/.config/tint2/make-cal-icon.py"

#Esse codigo e do arquivo /home/$USER/.config/tint2/bottom-cal.sh
cat <<'EOF' > "$HOME/.config/tint2/bottom-cal.sh"
#!/bin/sh
DAY=$(date +%-d 2>/dev/null || date +%d)
DIR="${XDG_CACHE_HOME:-$HOME/.cache}/tint2-cal"
ICON="$DIR/day-$DAY.png"

if [ ! -s "$ICON" ]; then
  python3 "$HOME/.config/tint2/make-cal-icon.py" "$DAY" "$ICON" >/dev/null 2>&1
fi

if [ -s "$ICON" ]; then
  printf '%s\n' "$ICON"
else
  printf '\n<span background="#e6eff2" foreground="#c62828"><b> %s </b></span>\n' "$DAY"
fi
EOF
chmod +x "$HOME/.config/tint2/bottom-cal.sh"

#Esse codigo e do arquivo /home/$USER/.config/tint2/tint2-bottom-left.tint2rc
cat <<EOF > "$HOME/.config/tint2/tint2-bottom-left.tint2rc"
rounded = 0
border_width = 1
background_color = #0c222b 92
border_color = #1e3e4b 80

rounded = 2
border_width = 1
background_color = #143947 98
border_color = #529db8 95

rounded = 2
border_width = 1
background_color = #0c222b 96
border_color = #529db8 90

tooltip_show_timeout = 0.3
tooltip_hide_timeout = 0.1
tooltip_padding = 6 3
tooltip_background_id = 3
tooltip_font_color = #e6eff2 100
tooltip_font = Sans 9

panel_items = E
panel_size = 46 28
panel_position = bottom left horizontal
panel_layer = bottom
panel_background_id = 1
font_shadow = 0

execp = new
execp_name = bottom_power
execp_tooltip = Desligar o computador
execp_command = $HOME/.config/tint2/bottom-power.sh
execp_interval = 3600
execp_has_icon = 0
execp_cache_icon = 0
execp_continuous = 0
execp_markup = 1
execp_lclick_command = python3 $HOME/.config/tint2/power-popup.py
execp_font = Sans Bold 11
execp_font_color = #e53935 100
execp_padding = 10 2
execp_background_id = 0
execp_centered = 1
EOF

#Esse codigo e do arquivo /home/$USER/.config/tint2/tint2-bottom-right.tint2rc
BOT_FONT="Sans 9"
if [ "$SCR_W" -lt 1152 ]; then
  BOT_FONT="Sans 8"
fi

cat <<EOF > "$HOME/.config/tint2/tint2-bottom-right.tint2rc"
rounded = 0
border_width = 1
background_color = #0c222b 92
border_color = #1e3e4b 80

rounded = 0
border_width = 1
background_color = #0c222b 40
border_color = #1e3e4b 90

rounded = 0
border_width = 1
background_color = #143947 90
border_color = #529db8 80

rounded = 2
border_width = 0
background_color = #143947 55
border_color = #143947 0

rounded = 2
border_width = 1
background_color = #286780 70
border_color = #529db8 80

rounded = 2
border_width = 1
background_color = #0c222b 96
border_color = #529db8 90

tooltip_show_timeout = 0.3
tooltip_hide_timeout = 0.1
tooltip_padding = 6 3
tooltip_background_id = 6
tooltip_font_color = #e6eff2 100
tooltip_font = Sans 9

panel_items = TEEEC
panel_size = $((SCR_W - 46)) 28
panel_position = bottom right horizontal
panel_layer = bottom
panel_background_id = 1
font_shadow = 0

taskbar_mode = multi_desktop
taskbar_padding = 6 2 8
taskbar_background_id = 2
taskbar_active_background_id = 3
taskbar_distribute_size = 1
taskbar_name = 1
taskbar_name_padding = 8 2
taskbar_name_background_id = 0
taskbar_name_active_background_id = 0
taskbar_name_font = Sans Bold 9
taskbar_name_font_color = #85a2ad 100
taskbar_name_active_font_color = #ffffff 100
task_icon = 1
task_text = 0
task_centered = 1
task_maximum_size = 34 24
task_padding = 4 2 2
task_background_id = 4
task_active_background_id = 5
task_font = Sans 8
task_font_color = #cfdbe0 100

execp = new
execp_name = bottom_net
execp_tooltip = Conexão de rede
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
execp_tooltip = Volume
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

execp = new
execp_name = bottom_cal
execp_command = $HOME/.config/tint2/bottom-cal.sh
execp_interval = 30
execp_has_icon = 1
execp_cache_icon = 0
execp_icon_w = 24
execp_icon_h = 24
execp_continuous = 0
execp_markup = 1
execp_tooltip = Calendário
execp_lclick_command = python3 $HOME/.config/tint2/cal-popup.py
execp_font = Sans Bold 9
execp_font_color = #dce7ec 100
execp_padding = 4 2 0
execp_background_id = 0
execp_centered = 0

time1_format = %H:%M
time1_font = Sans Bold 9
clock_font_color = #e6eff2 100
clock_padding = 12 2
clock_background_id = 0
clock_lclick_command = python3 $HOME/.config/tint2/cal-popup.py
EOF

#Esse codigo e do arquivo /home/$USER/.config/tint2/top-hover.font
printf '%s\n' "${TOP_FONT##* }" > "$HOME/.config/tint2/top-hover.font"

#Esse codigo e do arquivo /home/$USER/.config/tint2/top-hover-cursor.py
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
FONT_FILE = os.path.expanduser("~/.config/tint2/top-hover.font")

PANEL_H = 30
PANEL_BORDER = 1
ITEM_PAD_X = 2
EXPAND = 2

XC_LEFT_PTR = 68
XC_HAND2 = 60

ITEMS = [
    ("apps", "Aplicativos"),
    ("term", "Terminal"),
    ("web", "Navegador de Web"),
    ("file", "Arquivo"),
    ("editor", "Editor de texto"),
]
SEP_TEXT = "  |  "


def read_font_pt():
    try:
        with open(FONT_FILE, "r", encoding="utf-8") as f:
            return float(f.read().strip())
    except Exception:
        return 9.0


def get_dpi():
    try:
        out = subprocess.check_output(["xrdb", "-query"], text=True, stderr=subprocess.DEVNULL)
        for line in out.splitlines():
            if line.startswith("Xft.dpi"):
                return float(line.split(":", 1)[1].strip())
    except Exception:
        pass
    return 96.0


class TextMeter:
    def __init__(self, pt, dpi):
        self.px = max(6, int(round(pt * dpi / 72.0)))
        self.ok = False
        try:
            import tkinter as tk
            from tkinter import font as tkfont

            self.root = tk.Tk()
            self.root.withdraw()
            self.normal = tkfont.Font(root=self.root, family="Sans", size=-self.px)
            self.bold = tkfont.Font(root=self.root, family="Sans", size=-self.px, weight="bold")
            self.ok = True
        except Exception:
            self.ok = False

    def width(self, text, bold=False):
        if self.ok:
            try:
                return int((self.bold if bold else self.normal).measure(text))
            except Exception:
                pass
        return int(len(text) * self.px * (0.62 if bold else 0.58))


def compute_ranges(meter, active):
    x = PANEL_BORDER
    ranges = []
    for idx, (key, text) in enumerate(ITEMS):
        if idx > 0:
            x += meter.width(SEP_TEXT)
        w = meter.width(f" {text} ", bold=(key == active)) + 2 * ITEM_PAD_X
        ranges.append((key, x, x + w))
        x += w
    return ranges


def detect_item(x, y, ranges):
    if y < 0 or y > PANEL_H:
        return ""
    for key, x0, x1 in ranges:
        if x0 - EXPAND <= x <= x1 + EXPAND:
            return key
    return ""


class XClassHint(ctypes.Structure):
    _fields_ = [("res_name", ctypes.c_void_p), ("res_class", ctypes.c_void_p)]


XErrorHandler = ctypes.CFUNCTYPE(ctypes.c_int, ctypes.c_void_p, ctypes.c_void_p)


def _ignore_x_error(_display, _event):
    return 0


_x_error_handler = XErrorHandler(_ignore_x_error)


class X11:
    def __init__(self):
        self.lib = None
        self.dpy = None
        self.root = None
        self.windows = []
        self.cur_hand = None
        self.cur_arrow = None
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
            lib.XQueryTree.argtypes = [
                ctypes.c_void_p,
                ctypes.c_ulong,
                ctypes.POINTER(ctypes.c_ulong),
                ctypes.POINTER(ctypes.c_ulong),
                ctypes.POINTER(ctypes.POINTER(ctypes.c_ulong)),
                ctypes.POINTER(ctypes.c_uint),
            ]
            lib.XQueryTree.restype = ctypes.c_int
            lib.XGetClassHint.argtypes = [ctypes.c_void_p, ctypes.c_ulong, ctypes.POINTER(XClassHint)]
            lib.XGetClassHint.restype = ctypes.c_int
            lib.XFree.argtypes = [ctypes.c_void_p]
            lib.XFree.restype = ctypes.c_int
            lib.XCreateFontCursor.argtypes = [ctypes.c_void_p, ctypes.c_uint]
            lib.XCreateFontCursor.restype = ctypes.c_ulong
            lib.XDefineCursor.argtypes = [ctypes.c_void_p, ctypes.c_ulong, ctypes.c_ulong]
            lib.XDefineCursor.restype = ctypes.c_int
            lib.XFlush.argtypes = [ctypes.c_void_p]
            lib.XFlush.restype = ctypes.c_int
            lib.XCloseDisplay.argtypes = [ctypes.c_void_p]
            lib.XSetErrorHandler.argtypes = [XErrorHandler]
            lib.XSetErrorHandler.restype = ctypes.c_void_p

            dpy = lib.XOpenDisplay(os.environ["DISPLAY"].encode("utf-8"))
            if dpy:
                lib.XSetErrorHandler(_x_error_handler)
                self.lib = lib
                self.dpy = dpy
                self.root = lib.XDefaultRootWindow(dpy)
                self.cur_hand = lib.XCreateFontCursor(dpy, XC_HAND2)
                self.cur_arrow = lib.XCreateFontCursor(dpy, XC_LEFT_PTR)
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

    def refresh_windows(self):
        self.windows = []
        if not self.lib or not self.dpy:
            return
        lib = self.lib
        found = []

        def walk(win, depth):
            if depth > 4:
                return
            r_ret = ctypes.c_ulong()
            p_ret = ctypes.c_ulong()
            children = ctypes.POINTER(ctypes.c_ulong)()
            count = ctypes.c_uint()
            if not lib.XQueryTree(self.dpy, win, ctypes.byref(r_ret), ctypes.byref(p_ret),
                                  ctypes.byref(children), ctypes.byref(count)):
                return
            kids = []
            try:
                if children:
                    kids = [int(children[i]) for i in range(count.value)]
            finally:
                if children:
                    lib.XFree(ctypes.cast(children, ctypes.c_void_p))
            for kid in kids:
                hint = XClassHint()
                if lib.XGetClassHint(self.dpy, kid, ctypes.byref(hint)):
                    names = []
                    for ptr in (hint.res_name, hint.res_class):
                        if ptr:
                            try:
                                names.append(ctypes.string_at(ptr).decode("utf-8", "ignore").lower())
                            except Exception:
                                pass
                            lib.XFree(ptr)
                    if "tint2" in names:
                        found.append(kid)
                        continue
                walk(kid, depth + 1)

        try:
            walk(self.root, 0)
        except Exception:
            found = []
        self.windows = found

    def define_cursor(self, hand):
        if not self.lib or not self.dpy or not self.windows:
            return False
        cur = self.cur_hand if hand else self.cur_arrow
        try:
            for w in self.windows:
                self.lib.XDefineCursor(self.dpy, w, cur)
            self.lib.XFlush(self.dpy)
            return True
        except Exception:
            return False

    def close(self):
        if self.lib and self.dpy:
            try:
                self.lib.XCloseDisplay(self.dpy)
            except Exception:
                pass
            self.dpy = None


def write_state(val):
    try:
        with open(TMP_FILE, "w", encoding="utf-8") as f:
            f.write(val)
        os.replace(TMP_FILE, STATE_FILE)
    except Exception:
        pass


def xsetroot_cursor(name):
    try:
        subprocess.run(["xsetroot", "-cursor_name", name],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
    except Exception:
        pass


def main():
    write_state("")
    meter = TextMeter(read_font_pt(), get_dpi())
    layouts = {k: compute_ranges(meter, k) for k in [""] + [key for key, _ in ITEMS]}

    ptr = X11()
    ptr.refresh_windows()

    def apply_cursor(hand):
        if not ptr.define_cursor(hand):
            xsetroot_cursor("hand2" if hand else "left_ptr")

    apply_cursor(False)
    last_item = ""
    ticks = 0

    try:
        while True:
            ticks += 1
            if ticks % 100 == 0 or (not ptr.windows and ticks % 20 == 0):
                ptr.refresh_windows()
                apply_cursor(bool(last_item))
            pos = ptr.query()
            item = detect_item(pos[0], pos[1], layouts.get(last_item, layouts[""])) if pos is not None else ""
            if item != last_item:
                write_state(item)
                apply_cursor(bool(item))
                last_item = item
            time.sleep(0.05)
    finally:
        apply_cursor(False)
        ptr.close()


if __name__ == "__main__":
    main()
EOF
chmod +x "$HOME/.config/tint2/top-hover-cursor.py"

#Esse codigo e do arquivo /home/$USER/.config/conky/conky.conf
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
    update_interval = 1.0,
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

\${font DejaVu Sans:bold:size=9}SWAP\${font}
\${hr 1}
• Memória swap:
  \${swap} / \${swapmax} (\${swapperc}%)
  \${swapbar 6}
]];
EOF

#Esse codigo e do arquivo /home/$USER/.config/openbox/autostart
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
pkill -f top-label.sh 2>/dev/null || true
rm -f "/tmp/tint2-hover-${USER:-user}.state" 2>/dev/null || true

(sleep 0.6 && env DISPLAY="$DISPLAY" XDG_CURRENT_DESKTOP="XFCE" nohup xfdesktop >/tmp/xfdesktop.log 2>&1 &)
(sleep 0.9 && tint2 -c "$HOME/.config/tint2/tint2-top-left.tint2rc" &)
(sleep 1.0 && tint2 -c "$HOME/.config/tint2/tint2-top-right.tint2rc" &)
(sleep 1.2 && tint2 -c "$HOME/.config/tint2/tint2-bottom-left.tint2rc" &)
(sleep 1.3 && tint2 -c "$HOME/.config/tint2/tint2-bottom-right.tint2rc" &)
(sleep 1.6 && conky -c "$HOME/.config/conky/conky.conf" &)
(sleep 1.8 && DISPLAY="$DISPLAY" python3 "$HOME/.config/tint2/top-hover-cursor.py" &)
EOF
chmod +x "$HOME/.config/openbox/autostart"

#Esse codigo e do arquivo /home/$USER/.config/tint2/theme-manager.py
cat <<'EOF' > "$HOME/.config/tint2/theme-manager.py"
#!/usr/bin/env python3
"""Gerenciador de Temas: cores do desktop, tema GTK, bordas do Openbox e icones."""
import colorsys
import glob
import json
import os
import re
import shutil
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

HOME = os.path.expanduser("~")
CONFIG = os.path.join(HOME, ".config")
TINT = os.path.join(CONFIG, "tint2")
BASE = os.path.join(TINT, "theme-base")  # copias originais (tema escuro)
STATE = os.path.join(TINT, "theme.json")
WALLPAPER = os.path.join(HOME, ".local/share/backgrounds/openbox-petrol.png")
DATA_HOME = os.environ.get("XDG_DATA_HOME") or os.path.join(HOME, ".local/share")
THUNAR_THEME = os.path.join(TINT, "thunar-theme")
THUNAR_WRAPPER = os.path.join(TINT, "thunar-themed.sh")
THUNAR_MARK = "# criado pelo Gerenciador de Temas"
SAME_THEME = "Igual aos programas"
OB_NS = "http://openbox.org/3.4/rc"

FILES = [
    "tint2/tint2-top-left.tint2rc", "tint2/tint2-top-right.tint2rc",
    "tint2/tint2-bottom-left.tint2rc", "tint2/tint2-bottom-right.tint2rc",
    "tint2/top-label.sh", "tint2/bottom-net.sh", "tint2/bottom-vol.sh", "tint2/bottom-power.sh",
    "tint2/net-popup.py", "tint2/vol-slider.py", "tint2/power-popup.py", "tint2/cal-popup.py",
    "rofi/grid.rasi", "conky/conky.conf",
]

ORIGINAL = "Escuro Petróleo (original)"
# nome: (fundo, texto, destaque, papel de parede em cima, papel de parede embaixo)
PALETTES = {
    ORIGINAL: ("#0c222b", "#e6eff2", "#529db8", "#082631", "#0f3c4b"),
    "Claro": ("#f4f5f7", "#20242a", "#3f7fd9", "#dfe7f0", "#b9c9dc"),
    "Nord": ("#2e3440", "#eceff4", "#5e81ac", "#2e3440", "#434c5e"),
    "Dracula": ("#282a36", "#f8f8f2", "#7e5fc2", "#1e1f29", "#44475a"),
    "Gruvbox": ("#282828", "#ebdbb2", "#b0621a", "#1d2021", "#3c3836"),
    "Grafite": ("#1e1e1e", "#eeeeee", "#5c6f82", "#141414", "#303030"),
    "Floresta": ("#14241b", "#e4f0e7", "#3d8b5f", "#0d1a13", "#234532"),
    "Solarizado Claro": ("#fdf6e3", "#2f4a52", "#268bd2", "#eee8d5", "#d8d0b8"),
}
ACCENTS = {"529db8", "4a89dc", "5b9ae8", "4fc3f7"}


def rgb(hexa):
    hexa = hexa.lstrip("#")
    return [int(hexa[i:i + 2], 16) for i in (0, 2, 4)]


def mix(a, b, t):
    return "".join(f"{round(max(0, min(255, x + (y - x) * t))):02x}" for x, y in zip(rgb(a), rgb(b)))


def lightness(hexa):
    return colorsys.rgb_to_hls(*[v / 255 for v in rgb(hexa)])[1]


def convert(color, bg, fg, accent):
    """Traduz uma cor do tema original para a paleta escolhida."""
    color = color.lower()
    if color in ACCENTS:
        return accent.lstrip("#")
    if color == "286780":
        return mix(accent, bg, 0.35)
    if color == "0f4c2c":  # fundo do item sob o mouse na barra superior
        return mix(bg, accent, 0.45)
    if color == "e8f8ef":
        return fg.lstrip("#")
    hue, light, sat = colorsys.rgb_to_hls(*[v / 255 for v in rgb(color)])
    warm_or_green = hue < 0.17 or hue > 0.93 or 0.25 < hue < 0.45
    if sat > 0.5 and 0.3 < light < 0.75 and warm_or_green:
        return color  # vermelho, verde e amarelo de estado continuam iguais
    low, high = lightness("#0c222b"), lightness("#e6eff2")
    return mix(bg, fg, max(0.0, min(1.1, (light - low) / (high - low))))


def recolor(text, name, bg, fg, accent):
    def swap(match):
        return match.group(1) + convert(match.group(2), bg, fg, accent)

    text = re.sub(r"(#)([0-9a-fA-F]{6})\b", swap, text)
    if name.endswith("conky.conf"):  # o conky escreve as cores sem "#"
        text = re.sub(r"(colou?r = ')([0-9a-fA-F]{6})\b", swap, text)
    return text


# ---------- descoberta de temas instalados ----------
def theme_dirs(kind):
    return [os.path.join(HOME, f".{kind}"), os.path.join(HOME, ".local/share", kind),
            f"/usr/local/share/{kind}", f"/usr/share/{kind}"]


def find(kind, pattern):
    names = set()
    for base in theme_dirs(kind):
        for path in glob.glob(os.path.join(glob.escape(base), "*", pattern)):
            names.add(os.path.relpath(path, base).split(os.sep)[0])
    return names


def gtk_themes():
    return sorted(find("themes", "gtk-3.*") | {"Adwaita"}, key=str.lower)


def openbox_themes():
    return sorted(find("themes", "openbox-3/themerc"), key=str.lower)


def icon_themes():
    return sorted(find("icons", "index.theme") - {"default", "hicolor"}, key=str.lower)


# ---------- leitura e gravacao ----------
def current_openbox_theme():
    try:
        root = ET.parse(os.path.join(CONFIG, "openbox/rc.xml")).getroot()
        return root.findtext(f"{{{OB_NS}}}theme/{{{OB_NS}}}name") or ""
    except (OSError, ET.ParseError):
        return ""


def load_state():
    state = {"palette": ORIGINAL, "gtk": "Adwaita", "openbox": current_openbox_theme(), "icons": "Papirus-Dark",
             "thunar": SAME_THEME}
    try:
        with open(STATE, encoding="utf-8") as f:
            state.update(json.load(f))
    except (OSError, ValueError):
        pass
    if state["palette"] not in PALETTES:
        state["palette"] = ORIGINAL
    return state


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)


def save_base():
    for name in FILES:
        source = os.path.join(CONFIG, name)
        if os.path.isfile(source):
            target = os.path.join(BASE, name)
            os.makedirs(os.path.dirname(target), exist_ok=True)
            shutil.copy2(source, target)


def make_wallpaper(top, bottom):
    try:
        from PIL import Image, ImageDraw

        width, height = 1920, 1080
        geom = subprocess.run([os.path.join(TINT, "screen-geom.sh")], capture_output=True, text=True).stdout.split()
        if len(geom) == 2:
            width, height = int(geom[0]), int(geom[1])
        image = Image.new("RGB", (width, height))
        draw = ImageDraw.Draw(image)
        for y in range(height):
            draw.line([(0, y), (width, y)], fill="#" + mix(top, bottom, y / max(height - 1, 1)))
        image.save(WALLPAPER)
    except (ImportError, OSError, ValueError):
        if shutil.which("convert"):
            subprocess.run(["convert", "-size", "1920x1080", f"gradient:{top}-{bottom}", WALLPAPER], check=False)


def set_gtk(state, dark):
    settings = ("[Settings]\n"
                f"gtk-application-prefer-dark-theme={int(dark)}\n"
                f"gtk-theme-name={state['gtk']}\n"
                "gtk-font-name=Sans 9\n"
                f"gtk-icon-theme-name={state['icons']}\n")
    write(os.path.join(CONFIG, "gtk-3.0/settings.ini"), settings)
    write(os.path.join(HOME, ".gtkrc-2.0"),
          f'gtk-theme-name="{state["gtk"]}"\ngtk-icon-theme-name="{state["icons"]}"\n')
    if shutil.which("xfconf-query"):
        for prop, value in (("/Net/ThemeName", state["gtk"]), ("/Net/IconThemeName", state["icons"])):
            subprocess.run(["xfconf-query", "-c", "xsettings", "-p", prop, "-n", "-t", "string", "-s", value],
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)


def set_openbox(name):
    path = os.path.join(CONFIG, "openbox/rc.xml")
    if not name or not os.path.isfile(path):
        return
    ET.register_namespace("", OB_NS)
    tree = ET.parse(path)
    root = tree.getroot()
    node = root
    for tag in ("theme", "name"):
        child = node.find(f"{{{OB_NS}}}{tag}")
        node = child if child is not None else ET.SubElement(node, f"{{{OB_NS}}}{tag}")
    node.text = name
    tree.write(path, encoding="utf-8", xml_declaration=True)


def set_desktop_wallpaper():
    """O xfdesktop desenha o proprio fundo por cima do feh: aponta-o para o papel de parede do tema."""
    if not shutil.which("xfconf-query"):
        return
    query = ["xfconf-query", "-c", "xfce4-desktop"]
    listed = subprocess.run(query + ["-l"], capture_output=True, text=True, check=False).stdout.split()
    props = {p for p in listed if p.endswith("/last-image")}
    monitors = subprocess.run(["xrandr", "--listmonitors"], capture_output=True, text=True, check=False).stdout
    for line in monitors.splitlines()[1:]:
        for workspace in (0, 1):
            props.add(f"/backdrop/screen0/monitor{line.split()[-1]}/workspace{workspace}/last-image")
    for prop in props:
        style = prop.replace("last-image", "image-style")
        for name, kind, value in ((prop, "string", WALLPAPER), (style, "int", "5")):
            subprocess.run(query + ["-p", name, "-n", "-t", kind, "-s", value],
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)


def thunar_overrides():
    """Copias locais dos atalhos e servicos D-Bus do Thunar, apontando para o wrapper."""
    for folder, target in (("applications", "applications/thunar*.desktop"),
                           ("dbus-1/services", "dbus-1/services/*.service")):
        for source in glob.glob(os.path.join("/usr/share", target)):
            with open(source, encoding="utf-8", errors="ignore") as f:
                text = f.read()
            # troca so o programa "thunar"/"Thunar" no inicio de cada linha Exec
            new, count = re.subn(r"(?m)^Exec=(?:\S*/)?[Tt]hunar(?=\s|$)",
                                 lambda _m: f'Exec="{THUNAR_WRAPPER}"', text)
            if count:
                yield os.path.join(DATA_HOME, folder, os.path.basename(source)), f"{THUNAR_MARK}\n{new}"


def set_thunar(theme):
    """Tema exclusivo do Thunar, pela variavel GTK_THEME definida so para ele."""
    wanted = "" if theme == SAME_THEME else theme
    try:
        with open(THUNAR_THEME, encoding="utf-8") as f:
            previous = f.read().strip()
    except OSError:
        previous = ""
    write(THUNAR_THEME, wanted + "\n")
    write(THUNAR_WRAPPER, '#!/bin/sh\n'
          'THEME=$(cat "$HOME/.config/tint2/thunar-theme" 2>/dev/null)\n'
          '[ -n "$THEME" ] && export GTK_THEME="$THEME"\n'
          'exec thunar "$@"\n')
    os.chmod(THUNAR_WRAPPER, 0o755)
    for path, text in thunar_overrides():
        ours = False
        if os.path.exists(path):
            with open(path, encoding="utf-8", errors="ignore") as f:
                ours = f.readline().strip() == THUNAR_MARK
            if not ours:
                continue  # arquivo do proprio usuario: nao mexe
        if wanted:
            write(path, text)
        elif ours:
            os.remove(path)
    if wanted != previous and os.environ.get("DISPLAY") and shutil.which("thunar"):
        # o Thunar fica em segundo plano: precisa encerrar para ler o tema novo
        subprocess.run(["thunar", "-q"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
        if shutil.which("dbus-send"):
            subprocess.run(["dbus-send", "--session", "--dest=org.freedesktop.DBus", "/org/freedesktop/DBus",
                            "org.freedesktop.DBus.ReloadConfig"],
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)


def reload_desktop():
    if not os.environ.get("DISPLAY"):
        return
    for pattern in (["-x", "tint2"], ["-x", "conky"], ["-f", "tint2/top-label.sh"]):
        subprocess.run(["pkill"] + pattern, check=False)
    time.sleep(0.6)

    def start(args):
        if shutil.which(args[0]):
            subprocess.Popen(args, start_new_session=True,
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    for bar in ("top-left", "top-right", "bottom-left", "bottom-right"):
        start(["tint2", "-c", os.path.join(TINT, f"tint2-{bar}.tint2rc")])
    start(["conky", "-c", os.path.join(CONFIG, "conky/conky.conf")])
    start(["feh", "--no-fehbg", "--bg-fill", WALLPAPER])
    start(["openbox", "--reconfigure"])
    start(["xfdesktop", "--reload"])


def apply(state, wallpaper=True):
    bg, fg, accent, top, bottom = PALETTES[state["palette"]]
    for name in FILES:
        source = os.path.join(BASE, name)
        if not os.path.isfile(source):
            continue
        with open(source, encoding="utf-8") as f:
            text = f.read()
        if state["palette"] != ORIGINAL:
            text = recolor(text, name, bg, fg, accent)
        write(os.path.join(CONFIG, name), text)
    make_wallpaper(top, bottom)
    set_gtk(state, lightness(bg) < 0.5)
    set_openbox(state["openbox"])
    set_thunar(state["thunar"])
    write(STATE, json.dumps(state, ensure_ascii=False, indent=2))
    if os.environ.get("DISPLAY"):
        if wallpaper:
            set_desktop_wallpaper()
        reload_desktop()


def window():
    import tkinter as tk
    from tkinter import messagebox, ttk

    state = load_state()
    root = tk.Tk(className="ThemeManager")
    root.title("Gerenciador de Temas")
    root.resizable(False, False)
    frame = ttk.Frame(root, padding=16)
    frame.grid()

    fields = [
        ("palette", "Cores do desktop", lambda: list(PALETTES)),
        ("gtk", "Tema dos programas (GTK)", gtk_themes),
        ("thunar", "Tema do Thunar", lambda: [SAME_THEME] + gtk_themes()),
        ("openbox", "Bordas das janelas", openbox_themes),
        ("icons", "Ícones de pastas", icon_themes),
    ]
    boxes = {}
    for row, (key, label, _) in enumerate(fields):
        ttk.Label(frame, text=label).grid(row=row, column=0, sticky="w", pady=4, padx=(0, 12))
        boxes[key] = ttk.Combobox(frame, state="readonly", width=28)
        boxes[key].grid(row=row, column=1, pady=4)
        boxes[key].set(state[key])

    preview = tk.Canvas(frame, width=360, height=44, highlightthickness=0)
    preview.grid(row=len(fields), column=0, columnspan=2, pady=(10, 4))

    def draw_preview(_event=None):
        bg, fg, accent = PALETTES[boxes["palette"].get()][:3]
        preview.delete("all")
        preview.create_rectangle(0, 0, 360, 44, fill=bg, outline=accent)
        preview.create_text(14, 22, text="Aplicativos  |  Terminal", fill=fg, anchor="w")
        preview.create_rectangle(260, 10, 346, 34, fill=accent, outline="")
        preview.create_text(303, 22, text="destaque", fill=fg)

    def refresh():
        for key, _, options in fields:
            boxes[key]["values"] = options()

    def run(new_state):
        try:
            apply(new_state)
        except (OSError, ET.ParseError) as error:
            messagebox.showerror("Gerenciador de Temas", f"Não foi possível aplicar o tema:\n{error}")

    def restore():
        boxes["palette"].set(ORIGINAL)
        boxes["gtk"].set("Adwaita")
        boxes["icons"].set("Papirus-Dark")
        boxes["thunar"].set(SAME_THEME)
        draw_preview()
        run({key: box.get() for key, box in boxes.items()})

    boxes["palette"].bind("<<ComboboxSelected>>", draw_preview)
    ttk.Label(frame, text="Temas baixados: extraia em ~/.themes (ícones em ~/.icons) e atualize a lista.\n"
                          "Programas já abertos mudam ao serem reabertos.\n"
                          "Ao trocar o tema do Thunar, as janelas dele são fechadas.", wraplength=360).grid(
        row=len(fields) + 1, column=0, columnspan=2, sticky="w", pady=6)
    buttons = ttk.Frame(frame)
    buttons.grid(row=len(fields) + 2, column=0, columnspan=2, sticky="e")
    ttk.Button(buttons, text="Atualizar lista", command=refresh).pack(side="left", padx=4)
    ttk.Button(buttons, text="Restaurar original", command=restore).pack(side="left", padx=4)
    ttk.Button(buttons, text="Aplicar",
               command=lambda: run({key: box.get() for key, box in boxes.items()})).pack(side="left")

    refresh()
    draw_preview()
    root.mainloop()


if __name__ == "__main__":
    if "--install" in sys.argv:  # chamado pelo setup: guarda os originais e reaplica a escolha
        save_base()
        saved = load_state()  # no tema original, nao mexe no fundo escolhido no xfdesktop
        apply(saved, wallpaper=saved["palette"] != ORIGINAL)
    else:
        window()
EOF
chmod +x "$HOME/.config/tint2/theme-manager.py"

#Esse codigo e do arquivo /home/$USER/.local/share/applications/theme-manager.desktop
cat <<EOF > "$HOME/.local/share/applications/theme-manager.desktop"
[Desktop Entry]
Type=Application
Version=1.0
Name=Gerenciador de Temas
Comment=Alterar cores, tema dos programas, bordas e icones
Icon=preferences-desktop-theme
Exec=python3 "$HOME/.config/tint2/theme-manager.py"
Terminal=false
Categories=Settings;DesktopSettings;X-XFCE-SettingsDialog;X-XFCE-PersonalSettings;
EOF

# Guarda os arquivos originais recem-gerados e reaplica o tema escolhido antes
python3 "$HOME/.config/tint2/theme-manager.py" --install || echo "Aviso: nao foi possivel aplicar o tema."

echo "Configuração completa atualizada: aplicativos, power, rede, volume e calendário ativos."
