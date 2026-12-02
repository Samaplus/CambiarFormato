#!/bin/zsh
set -e

SCRIPT_DIR="${0:A:h}"
APP_SUPPORT="$HOME/Library/Application Support/CambiarFormato"
BASE_URL="https://raw.githubusercontent.com/Samaplus/CambiarFormato/main/mac"

echo "Actualizando scripts de macOS desde GitHub..."
for f in cambiar_formato.sh instalar.sh desinstalar.sh actualizar.sh Instalar.command; do
    curl -fsSL "$BASE_URL/$f" -o "$SCRIPT_DIR/$f"
    chmod +x "$SCRIPT_DIR/$f"
    echo "  Actualizado: $f"
done

if [[ -d "$APP_SUPPORT" ]]; then
    cp "$SCRIPT_DIR/cambiar_formato.sh" "$APP_SUPPORT/cambiar_formato.sh"
    chmod +x "$APP_SUPPORT/cambiar_formato.sh"
fi

echo "Actualización de macOS completada."
