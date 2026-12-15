#!/usr/bin/env bash
set -u

confirmar() {
  local prompt="$1"
  local resposta
  read -r -p "$prompt [s/N] " resposta
  [[ "$resposta" =~ ^[sS]$ ]]
}

run_cmd() {
  local cmd="$1"
  echo ""
  echo "Comando: $cmd"
  if confirmar "Executar este comando?"; then
    eval "$cmd"
  else
    echo "Pulado."
  fi
}

install_pkg() {
  local pkg="$1"
  if confirmar "Instalar o pacote '$pkg'?"; then
    sudo apt install -i "$pkg"
  else
    echo "Pacote '$pkg' pulado."
  fi
}

# Atualização da lista de pacotes
run_cmd "sudo apt update"

# Servidor gráfico, Openbox, gerenciador de login e utilitários essenciais
if confirmar "Instalar pacotes do grupo: Servidor gráfico, Openbox, gerenciador de login e utilitários essenciais?"; then
  for pkg in xorg xserver-xorg-input-libinput openbox obconf obmenu lightdm lightdm-gtk-greeter; do
    install_pkg "$pkg"
  done
fi

# Painel (tint2), widget de sistema (conky), papel de parede (feh), notificações e áudio
if confirmar "Instalar pacotes do grupo: Painel, Conky, feh, notificações e áudio?"; then
  for pkg in tint2 conky-all feh policykit-1-gnome lxpolkit xfce4-notifyd pulseaudio pavucontrol; do
    install_pkg "$pkg"
  done
fi

# Gerenciador de arquivos Thunar, terminal e editor leve
if confirmar "Instalar pacotes do grupo: Gerenciador de arquivos Thunar, terminal e editor leve?"; then
  for pkg in thunar thunar-volman gvfs gvfs-backends xfce4-terminal mousepad; do
    install_pkg "$pkg"
  done
fi
