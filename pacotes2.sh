#!/usr/bin/env bash
set -euo pipefail

export DEBIAN_FRONTEND=noninteractive
BASE_DIR="/home/clisney/arquivos/sistema"

baixar_pacote() {
    local pasta="$1"
    shift
    local destino="${BASE_DIR}/${pasta}"

    mkdir -p "$destino"
    # Limpa o cache antes para mover apenas os .deb referentes a este comando
    sudo rm -f /var/cache/apt/archives/*.deb
    sudo apt-get install -y --download-only "$@"
    sudo mv /var/cache/apt/archives/*.deb "$destino/" 2>/dev/null || true
    sudo chown -R "$USER:$USER" "$destino"
}

sudo apt-get update

baixar_pacote "thunar" thunar thunar-volman
baixar_pacote "htop" htop
baixar_pacote "cifs-utils" cifs-utils
baixar_pacote "gvfs" gvfs
baixar_pacote "gvfs-fuse" gvfs-fuse
baixar_pacote "smbclient" smbclient
baixar_pacote "adwaita-icon-theme" adwaita-icon-theme
baixar_pacote "papirus-icon-theme" papirus-icon-theme
baixar_pacote "librsvg2-common" librsvg2-common
baixar_pacote "shared-mime-info" shared-mime-info
baixar_pacote "xcursor-themes" xcursor-themes
baixar_pacote "libglu1-mesa" libglu1-mesa
baixar_pacote "mesa-utils" mesa-utils
baixar_pacote "glxinfo" glxinfo
baixar_pacote "gnome-keyring" gnome-keyring
baixar_pacote "libsecret-1-0" libsecret-1-0
baixar_pacote "libasound2t64" libasound2t64
baixar_pacote "libasound2-plugins" libasound2-plugins
baixar_pacote "xorg" xorg
baixar_pacote "xserver-xorg-input-libinput" xserver-xorg-input-libinput
baixar_pacote "openbox" openbox
baixar_pacote "obconf" obconf
baixar_pacote "pcmanfm" pcmanfm
baixar_pacote "rofi" rofi
baixar_pacote "wmctrl" wmctrl
baixar_pacote "fonts-noto-color-emoji" fonts-noto-color-emoji
baixar_pacote "pulseaudio-utils" pulseaudio-utils
baixar_pacote "libglib2.0-bin" libglib2.0-bin
baixar_pacote "python3-tk" python3-tk
baixar_pacote "xdg-user-dirs" xdg-user-dirs
baixar_pacote "lightdm" lightdm
baixar_pacote "lightdm-gtk-greeter" lightdm-gtk-greeter
baixar_pacote "tint2" tint2
baixar_pacote "conky-all" conky-all
baixar_pacote "feh" feh
baixar_pacote "lxpolkit" lxpolkit
baixar_pacote "xfce4-notifyd" xfce4-notifyd
baixar_pacote "pulseaudio" pulseaudio
baixar_pacote "pavucontrol" pavucontrol
baixar_pacote "xfce4-terminal" xfce4-terminal
baixar_pacote "mousepad" mousepad
baixar_pacote "wine" wine winetricks
baixar_pacote "video-mpv" mpv
baixar_pacote "video-vlc" vlc
baixar_pacote "imagem-qimgv" qimgv
baixar_pacote "imagem-gthumb" gthumb
baixar_pacote "evince" evince
baixar_pacote "okular" okular
baixar_pacote "gnome-power-manager" gnome-power-manager
baixar_pacote "vim" vim
baixar_pacote "gedit" gedit
baixar_pacote "nautilus" nautilus
baixar_pacote "samba" samba
baixar_pacote "synaptic" synaptic
baixar_pacote "ssh" ssh
baixar_pacote "flameshot" flameshot
baixar_pacote "gdm3" gdm3
baixar_pacote "xserver-xorg" xserver-xorg
baixar_pacote "kdenlive" kdenlive
baixar_pacote "openshot-qt" openshot-qt
baixar_pacote "gimp" gimp
baixar_pacote "alsa-utils" alsa-utils
baixar_pacote "driver-vmware" open-vm-tools-desktop
baixar_pacote "driver-amd" firmware-amd-graphics libgl1-mesa-dri mesa-vulkan-drivers mesa-va-drivers vainfo
baixar_pacote "driver-intel" firmware-intel-graphics firmware-misc-nonfree libgl1-mesa-dri mesa-vulkan-drivers intel-media-va-driver vainfo

mkdir -p "${BASE_DIR}/libreoffice"
sudo rm -f /var/cache/apt/archives/*.deb
sudo apt-get install -y --download-only --no-install-recommends libreoffice-writer libreoffice-calc libreoffice-impress
sudo mv /var/cache/apt/archives/*.deb "${BASE_DIR}/libreoffice/" 2>/dev/null || true
sudo chown -R "$USER:$USER" "${BASE_DIR}/libreoffice"
