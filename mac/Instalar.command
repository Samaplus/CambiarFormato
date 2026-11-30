#!/bin/zsh
SCRIPT_DIR="${0:A:h}"
chmod +x "$SCRIPT_DIR/instalar.sh" "$SCRIPT_DIR/cambiar_formato.sh" "$SCRIPT_DIR/desinstalar.sh"
"$SCRIPT_DIR/instalar.sh"
echo ""
read "?Presiona Enter para cerrar..."
