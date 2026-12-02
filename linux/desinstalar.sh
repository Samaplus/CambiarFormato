#!/usr/bin/env bash

rm -rf "$HOME/.local/share/cambiar-formato"
for dir in \
    "$HOME/.local/share/nautilus/scripts" \
    "$HOME/.local/share/nemo/scripts" \
    "$HOME/.local/share/caja/scripts"; do
    rm -f "$dir/Cambiar formato"
done

echo "Cambiar Formato ha sido desinstalado de Linux."
