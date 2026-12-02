#!/usr/bin/env bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_DIR="$HOME/.local/share/cambiar-formato"
BASE_URL="https://raw.githubusercontent.com/Samaplus/CambiarFormato/main/linux"

echo "Actualizando scripts de Linux desde GitHub..."
for f in cambiar_formato.sh instalar.sh desinstalar.sh actualizar.sh; do
    curl -fsSL "$BASE_URL/$f" -o "$SCRIPT_DIR/$f"
    chmod +x "$SCRIPT_DIR/$f"
    echo "  Actualizado: $f"
done

if [[ -d "$APP_DIR" ]]; then
    cp "$SCRIPT_DIR/cambiar_formato.sh" "$APP_DIR/cambiar_formato.sh"
    chmod +x "$APP_DIR/cambiar_formato.sh"
fi

echo "Actualización de Linux completada."
