#!/usr/bin/env bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_DIR="$HOME/.local/share/cambiar-formato"
mkdir -p "$APP_DIR"

tr -d '\r' < "$SCRIPT_DIR/cambiar_formato.sh" > "$APP_DIR/cambiar_formato.sh"
chmod +x "$APP_DIR/cambiar_formato.sh"

# Instalar en gestores de archivos comunes (Nautilus, Nemo, Caja)
for dir in \
    "$HOME/.local/share/nautilus/scripts" \
    "$HOME/.local/share/nemo/scripts" \
    "$HOME/.local/share/caja/scripts"; do
    if [[ -d "$(dirname "$dir")" ]]; then
        mkdir -p "$dir"
        ln -sf "$APP_DIR/cambiar_formato.sh" "$dir/Cambiar formato"
        echo "Integrado en: $dir/Cambiar formato"
    fi
done

# Verificar dependencias recomendadas
MISSING=()
command -v zenity >/dev/null 2>&1 || MISSING+=("zenity")
command -v ffmpeg >/dev/null 2>&1 || MISSING+=("ffmpeg")
command -v pdftoppm >/dev/null 2>&1 || MISSING+=("poppler-utils")

if [[ ${#MISSING[@]} -gt 0 ]]; then
    echo "Dependencias faltantes detectadas: ${MISSING[*]}"
    if command -v apt-get >/dev/null 2>&1; then
        echo "Instalando con apt..."
        sudo apt-get update && sudo apt-get install -y "${MISSING[@]}"
    elif command -v dnf >/dev/null 2>&1; then
        echo "Instalando con dnf..."
        sudo dnf install -y "${MISSING[@]}"
    elif command -v pacman >/dev/null 2>&1; then
        echo "Instalando con pacman..."
        sudo pacman -S --noconfirm zenity ffmpeg poppler
    else
        echo "Instala manualmente: ${MISSING[*]}"
    fi
fi

echo ""
echo "Instalación en Linux completada."
echo "Uso: selecciona archivos -> Clic derecho -> Scripts -> Cambiar formato."
