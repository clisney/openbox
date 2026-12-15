mkdir -p ~/.config/openbox ~/.config/tint2 ~/.config/conky ~/Imagens

# Opcional: gerar papel de parede sólido/degradê parecido com o da imagem
sudo apt install -y imagemagick
convert -size 1920x1080 gradient:'#082a38-#144c63' ~/Imagens/wallpaper.png
