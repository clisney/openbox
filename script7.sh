cat << 'EOF' > ~/.config/conky/sistema.conf
conky.config = {
    alignment = 'top_right',
    gap_x = 18,
    gap_y = 54,
    own_window = true,
    own_window_type = 'desktop',
    own_window_transparent = true,
    own_window_argb_visual = true,
    double_buffer = true,
    use_xft = true,
    font = 'Sans:size=9',
    default_color = 'd8eaf0',
    color1 = '7ce0c3',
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
EOF
