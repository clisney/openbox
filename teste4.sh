#!/usr/bin/env bash
set -euo pipefail

mkdir -p "$HOME/.config/openbox" \
         "$HOME/.config/tint2" \
         "$HOME/.config/conky" \
         "$HOME/.local/share/backgrounds"

WALLPAPER="$HOME/.local/share/backgrounds/openbox-petrol.png"

# 1. Gera wallpaper escuro azul-petróleo (usa Python + Pillow se disponível, ou ImageMagick, ou fallback sólido)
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

out = os.path.expanduser("~/.local/share/backgrounds/openbox-petrol.png")
img.save(out)
PY
elif command -v convert >/dev/null 2>&1; then
  convert -size 1920x1080 gradient:"#082631-#0f3c4b" "$WALLPAPER"
fi

# 2. Autostart do Openbox
cat <<'EOF' > "$HOME/.config/openbox/autostart"
# Agente de autenticação polkit
if command -v lxpolkit >/dev/null 2>&1; then
    lxpolkit &
elif [ -x /usr/lib/policykit-1-gnome/polkit-gnome-authentication-agent-1 ]; then
    /usr/lib/policykit-1-gnome/polkit-gnome-authentication-agent-1 &
fi

# Papel de parede
if [ -f "$HOME/.local/share/backgrounds/openbox-petrol.png" ]; then
    feh --no-fehbg --bg-fill "$HOME/.local/share/backgrounds/openbox-petrol.png" &
else
    xsetroot -solid "#092934" &
fi

# Painéis superior e inferior (tint2)
killall -q tint2 2>/dev/null || true
(sleep 0.5 && tint2 -c "$HOME/.config/tint2/tint2-top.tint2rc") &
(sleep 0.7 && tint2 -c "$HOME/.config/tint2/tint2-bottom.tint2rc") &

# Widget de sistema (Conky)
killall -q conky 2>/dev/null || true
(sleep 1.0 && conky -c "$HOME/.config/conky/conky.conf") &
EOF
chmod +x "$HOME/.config/openbox/autostart"

# 3. tint2 superior (atalhos + métricas CPU / RAM / Rede / IP)
cat <<'EOF' > "$HOME/.config/tint2/tint2-top.tint2rc"
rounded = 0
border_width = 0
background_color = #0b161c 88
border_color = #1f3540 60

panel_items = E:T
panel_size = 100% 30
panel_position = top center horizontal
panel_layer = bottom
panel_background_id = 1
font_shadow = 0

# Executor à esquerda (atalhos de texto estilo imagem)
execp = new
execp_command = printf "  Aplicativos   |   Terminal   |   Navegador de Web   |   Arquivo   |   Editor de texto  "
execp_interval = 0
execp_font = Sans 9
execp_font_color = #dce7ec 100
execp_background_id = 0
execp_lclick_command = rofi -show drun 2>/dev/null || xfce4-appfinder 2>/dev/null || xfce4-terminal
execp_has_icon = 0

# Executor à direita (CPU, RAM, Online, IP)
execp = new
execp_command = bash -c '
CPU=$(awk "/^cpu / {u=\$2+\$4; t=\$2+\$4+\$5; print int((u-pu)*100/(t-pt))}" /proc/stat 2>/dev/null || echo 0)
RAM_INFO=$(free -h | awk "/^Mem:/ {printf \"%s / %s\", \$3, \$2}")
RAM_PCT=$(free | awk "/^Mem:/ {printf \"%.0f%%\", \$3*100/\$2}")
IP=$(ip -4 route get 1.1.1.1 2>/dev/null | awk "/src/ {print \$7; exit}")
[ -z "$IP" ] && IP=$(hostname -I 2>/dev/null | awk "{print \$1}")
if [ -n "$IP" ]; then
  NET="Online ●"
else
  NET="Offline ○"
  IP="sem IP"
fi
printf "CPU: %s%%   |   RAM: %s (%s)   |   %s   |   IP: %s  " "$CPU" "$RAM_INFO" "$RAM_PCT" "$NET" "$IP"
'
execp_interval = 3
execp_font = Sans 9
execp_font_color = #dce7ec 100
execp_background_id = 0
execp_has_icon = 0
EOF

# 4. tint2 inferior (workspaces + relógio)
cat <<'EOF' > "$HOME/.config/tint2/tint2-bottom.tint2rc"
rounded = 0
border_width = 0
background_color = #0b161c 90
border_color = #1f3540 60

panel_items = S:T:C
panel_size = 100% 28
panel_position = bottom center horizontal
panel_layer = bottom
panel_background_id = 1
font_shadow = 0

# Áreas de trabalho (desativado por padrão; use S se preferir)
panel_items = T:C

# Tarefas / janelas abertas
taskbar_mode = single_desktop
taskbar_padding = 4 2 4
taskbar_background_id = 0
task_text = 1
task_icon = 1
task_centered = 0
task_font = Sans 9
task_font_color = #cfdbe0 100

# Relógio
time1_format = %H:%M
time1_font = Sans Bold 9
clock_font_color = #e6eff2 100
clock_padding = 10 2
clock_background_id = 0
EOF

# 5. Conky lateral direito (SISTEMA, Usuário, Máquina, HDD, / e /home)
cat <<'EOF' > "$HOME/.config/conky/conky.conf"
conky.config = {
    own_window = true,
    own_window_type = 'desktop',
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

echo "Configuração concluída em ~/.config/{openbox,tint2,conky}."
echo "Para aplicar agora, execute: openbox --reconfigure && ~/.config/openbox/autostart"
EOF
chmod +x "$HOME/setup-openbox-visual.sh"
"$HOME/setup-openbox-visual.sh"
