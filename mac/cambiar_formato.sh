#!/bin/zsh

if [[ $# -eq 0 ]]; then
    osascript -e 'display dialog "No se recibieron archivos seleccionados." buttons {"OK"} default button 1 with icon caution with title "Cambiar Formato"' >/dev/null
    exit 0
fi

# 1. Elegir formato destino mediante lista nativa de macOS
FORMAT_CHOICE=$(osascript <<'EOF'
set formatos to {".mp4", ".mov", ".webm", ".mkv", ".gif", ".mp3", ".m4a", ".wav", ".ogg", ".opus", ".jpg", ".png", ".webp", ".heic", "Escribir otro formato..."}
set elegido to choose from list formatos with title "Cambiar Formato" with prompt "Selecciona el nuevo formato para los archivos:" default items {".mp4"} OK button name "Siguiente" cancel button name "Cancelar"
if elegido is false then return "CANCELLED"
return item 1 of elegido
EOF
)

if [[ "$FORMAT_CHOICE" == "CANCELLED" || -z "$FORMAT_CHOICE" ]]; then
    exit 0
fi

if [[ "$FORMAT_CHOICE" == "Escribir otro formato..." ]]; then
    FORMAT_CHOICE=$(osascript <<'EOF'
try
    set resp to display dialog "Escribe la extensión destino (ej. .mp4, .avi, .srt):" default answer ".mp4" with title "Cambiar Formato" buttons {"Cancelar", "Siguiente"} default button 2
    return text returned of resp
on error
    return "CANCELLED"
end try
EOF
)
    if [[ "$FORMAT_CHOICE" == "CANCELLED" || -z "$FORMAT_CHOICE" ]]; then
        exit 0
    fi
fi

# Normalizar extensión (minúsculas y con punto inicial)
TARGET_EXT="${FORMAT_CHOICE:l}"
TARGET_EXT="${TARGET_EXT// /}"
if [[ "$TARGET_EXT" != .* ]]; then
    TARGET_EXT=".${TARGET_EXT}"
fi

# 2. Elegir modo (Solo cambiar extensión vs Convertir con FFmpeg)
MODE_CHOICE=$(osascript <<'EOF'
set modos to {"Solo cambiar extensión (Instantáneo)", "Convertir formato real (FFmpeg)", "Solo cambiar extensión (Conservar original)", "Convertir formato real (Conservar original)"}
set elegido to choose from list modos with title "Modo de operación" with prompt "¿Cómo deseas procesar los archivos?" default items {"Solo cambiar extensión (Instantáneo)"} OK button name "Aplicar" cancel button name "Cancelar"
if elegido is false then return "CANCELLED"
return item 1 of elegido
EOF
)

if [[ "$MODE_CHOICE" == "CANCELLED" || -z "$MODE_CHOICE" ]]; then
    exit 0
fi

KEEP_ORIGINAL=0
USE_FFMPEG=0
if [[ "$MODE_CHOICE" == *"Conservar original"* ]]; then
    KEEP_ORIGINAL=1
fi
if [[ "$MODE_CHOICE" == *"FFmpeg"* ]]; then
    USE_FFMPEG=1
fi

# Buscar FFmpeg si se eligió conversión real
FFMPEG_BIN=""
if [[ $USE_FFMPEG -eq 1 ]]; then
    for candidate in \
        "$HOME/Library/Application Support/CambiarFormato/ffmpeg" \
        "/opt/homebrew/bin/ffmpeg" \
        "/usr/local/bin/ffmpeg" \
        "$(command -v ffmpeg 2>/dev/null)"; do
        if [[ -n "$candidate" && -x "$candidate" ]]; then
            FFMPEG_BIN="$candidate"
            break
        fi
    done

    if [[ -z "$FFMPEG_BIN" ]]; then
        osascript -e 'display dialog "No se encontró FFmpeg en este Mac.\n\nInstálalo con Homebrew ejecutando en Terminal:\nbrew install ffmpeg\n\nO usa la opción \"Solo cambiar extensión\"." buttons {"OK"} default button 1 with icon caution with title "FFmpeg requerido"' >/dev/null
        exit 1
    fi
fi

get_unique_target() {
    local dir="$1"
    local base="$2"
    local ext="$3"
    local src="$4"
    local candidate="${dir}/${base}${ext}"

    if [[ "$candidate" == "$src" ]]; then
        echo "$candidate"
        return
    fi
    if [[ ! -e "$candidate" ]]; then
        echo "$candidate"
        return
    fi
    local i=1
    while true; do
        candidate="${dir}/${base}_${i}${ext}"
        if [[ ! -e "$candidate" ]]; then
            echo "$candidate"
            return
        fi
        ((i++))
    done
}

OK_COUNT=0
ERR_COUNT=0

for SRC in "$@"; do
    [[ -f "$SRC" ]] || continue
    DIR="${SRC:h}"
    FILENAME="${SRC:t}"
    BASE="${FILENAME%.*}"
    if [[ -z "$BASE" ]]; then
        BASE="$FILENAME"
    fi

    DST=$(get_unique_target "$DIR" "$BASE" "$TARGET_EXT" "$SRC")
    if [[ "$SRC" == "$DST" ]]; then
        ((OK_COUNT++))
        continue
    fi

    if [[ $USE_FFMPEG -eq 0 ]]; then
        if [[ $KEEP_ORIGINAL -eq 1 ]]; then
            cp -p "$SRC" "$DST" && ((OK_COUNT++)) || ((ERR_COUNT++))
        else
            mv "$SRC" "$DST" && ((OK_COUNT++)) || ((ERR_COUNT++))
        fi
    else
        if "$FFMPEG_BIN" -y -i "$SRC" "$DST" >/dev/null 2>&1; then
            if [[ $KEEP_ORIGINAL -eq 0 ]]; then
                rm -f "$SRC"
            fi
            ((OK_COUNT++))
        else
            ((ERR_COUNT++))
        fi
    fi
done

osascript -e "display dialog \"Listo: ${OK_COUNT} archivo(s) procesados a '${TARGET_EXT}'.\nErrores: ${ERR_COUNT}\" buttons {\"OK\"} default button 1 with title \"Cambiar Formato\"" >/dev/null
