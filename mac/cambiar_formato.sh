#!/bin/zsh

if [[ $# -eq 0 ]]; then
    osascript -e 'display dialog "No se recibieron archivos seleccionados." buttons {"OK"} default button 1 with icon caution with title "Cambiar Formato"' >/dev/null
    exit 0
fi

# Detectar formato real del primer archivo con 'file' (nativo en macOS)
FIRST_FILE="$1"
FIRST_EXT=".${FIRST_FILE##*.}"
FIRST_EXT="${FIRST_EXT:l}"
MIME_TYPE=$(file --mime-type -b "$FIRST_FILE" 2>/dev/null)

REC_EXT=".mp4"
REC_MODE="Solo cambiar extensión (Instantáneo)"
DETECT_LABEL="Archivo (${FIRST_EXT})"

case "$MIME_TYPE" in
    video/quicktime|video/mp4)
        if [[ "$FIRST_EXT" != ".mp4" && "$FIRST_EXT" != ".mov" && "$FIRST_EXT" != ".m4v" ]]; then
            DETECT_LABEL="Video MP4/QuickTime (extensión rota ${FIRST_EXT})"
            REC_EXT=".mp4"
            REC_MODE="Solo cambiar extensión (Instantáneo)"
        else
            DETECT_LABEL="Video MP4/MOV"
            REC_EXT=".mp4"
            [[ "$FIRST_EXT" == ".mp4" ]] && REC_EXT=".mp3"
            REC_MODE="Convertir formato real (Automático)"
        fi
        ;;
    video/*)
        DETECT_LABEL="Video (${MIME_TYPE#video/})"
        REC_EXT=".mp4"
        REC_MODE="Convertir formato real (Automático)"
        ;;
    audio/*)
        DETECT_LABEL="Audio (${MIME_TYPE#audio/})"
        REC_EXT=".mp3"
        [[ "$FIRST_EXT" == ".mp3" ]] && REC_EXT=".wav"
        REC_MODE="Convertir formato real (Automático)"
        ;;
    image/heic|image/heif)
        DETECT_LABEL="Imagen HEIC (iPhone)"
        REC_EXT=".jpg"
        REC_MODE="Convertir formato real (Automático)"
        ;;
    image/*)
        DETECT_LABEL="Imagen (${MIME_TYPE#image/})"
        REC_EXT=".pdf"
        [[ "$FIRST_EXT" == ".webp" ]] && REC_EXT=".png"
        REC_MODE="Convertir formato real (Automático)"
        ;;
    application/pdf)
        DETECT_LABEL="Documento PDF"
        REC_EXT=".png"
        REC_MODE="Convertir formato real (Automático)"
        ;;
esac

# Limpiar comillas/barras para no romper el bloque de AppleScript
DETECT_LABEL_SAFE="${DETECT_LABEL//\\/}"
DETECT_LABEL_SAFE="${DETECT_LABEL_SAFE//\"/}"

# 1. Elegir formato destino (con sugerencia preseleccionada, sin bloqueos)
FORMAT_CHOICE=$(osascript <<EOF
set formatos to {".mp4", ".mov", ".webm", ".mkv", ".gif", ".mp3", ".m4a", ".wav", ".ogg", ".opus", ".jpg", ".png", ".webp", ".heic", ".pdf", "Escribir otro formato..."}
set elegido to choose from list formatos with title "Cambiar Formato" with prompt "Detectado: ${DETECT_LABEL_SAFE}\nSugerencia: ${REC_EXT} (${REC_MODE})\n\nElige el nuevo formato:" default items {"${REC_EXT}"} OK button name "Siguiente" cancel button name "Cancelar"
if elegido is false then return "CANCELLED"
return item 1 of elegido
EOF
)

if [[ "$FORMAT_CHOICE" == "CANCELLED" || -z "$FORMAT_CHOICE" ]]; then
    exit 0
fi

if [[ "$FORMAT_CHOICE" == "Escribir otro formato..." ]]; then
    FORMAT_CHOICE=$(osascript <<EOF
try
    set resp to display dialog "Escribe la extensión destino (ej. .mp4, .pdf, .srt):" default answer "${REC_EXT}" with title "Cambiar Formato" buttons {"Cancelar", "Siguiente"} default button 2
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

TARGET_EXT="${FORMAT_CHOICE:l}"
TARGET_EXT="${TARGET_EXT// /}"
if [[ "$TARGET_EXT" != .* ]]; then
    TARGET_EXT=".${TARGET_EXT}"
fi

# 2. Elegir modo (con recomendación preseleccionada)
MODE_CHOICE=$(osascript <<EOF
set modos to {"Solo cambiar extensión (Instantáneo)", "Convertir formato real (Automático)", "Solo cambiar extensión (Conservar original)", "Convertir formato real (Conservar original)"}
set elegido to choose from list modos with title "Modo de operación" with prompt "¿Cómo deseas procesar los archivos?" default items {"${REC_MODE}"} OK button name "Aplicar" cancel button name "Cancelar"
if elegido is false then return "CANCELLED"
return item 1 of elegido
EOF
)

if [[ "$MODE_CHOICE" == "CANCELLED" || -z "$MODE_CHOICE" ]]; then
    exit 0
fi

KEEP_ORIGINAL=0
USE_CONVERT=0
if [[ "$MODE_CHOICE" == *"Conservar original"* ]]; then
    KEEP_ORIGINAL=1
fi
if [[ "$MODE_CHOICE" == *"Convertir formato real"* ]]; then
    USE_CONVERT=1
fi

FFMPEG_BIN=""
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
    [[ -z "$BASE" ]] && BASE="$FILENAME"
    SRC_EXT=".${FILENAME##*.}"
    SRC_EXT="${SRC_EXT:l}"

    DST=$(get_unique_target "$DIR" "$BASE" "$TARGET_EXT" "$SRC")
    if [[ "$SRC" == "$DST" ]]; then
        ((OK_COUNT++))
        continue
    fi

    if [[ $USE_CONVERT -eq 0 ]]; then
        if [[ $KEEP_ORIGINAL -eq 1 ]]; then
            cp -p "$SRC" "$DST" && ((OK_COUNT++)) || ((ERR_COUNT++))
        else
            mv "$SRC" "$DST" && ((OK_COUNT++)) || ((ERR_COUNT++))
        fi
        continue
    fi

    # Enrutamiento automático en macOS: sips nativo para imágenes/PDF, FFmpeg para video/audio
    SIPS_FMT=""
    case "$TARGET_EXT" in
        .jpg|.jpeg) SIPS_FMT="jpeg" ;;
        .png) SIPS_FMT="png" ;;
        .pdf) SIPS_FMT="pdf" ;;
        .tif|.tiff) SIPS_FMT="tiff" ;;
        .bmp) SIPS_FMT="bmp" ;;
    esac

    CONVERTED=0
    if [[ -n "$SIPS_FMT" && "$SRC_EXT" == (.jpg|.jpeg|.png|.heic|.heif|.tif|.tiff|.bmp) ]]; then
        if sips -s format "$SIPS_FMT" "$SRC" --out "$DST" >/dev/null 2>&1; then
            CONVERTED=1
        fi
    fi

    if [[ $CONVERTED -eq 0 && -n "$FFMPEG_BIN" ]]; then
        if "$FFMPEG_BIN" -y -i "$SRC" "$DST" >/dev/null 2>&1; then
            CONVERTED=1
        fi
    fi

    if [[ $CONVERTED -eq 1 ]]; then
        [[ $KEEP_ORIGINAL -eq 0 ]] && rm -f "$SRC"
        ((OK_COUNT++))
    else
        ((ERR_COUNT++))
    fi
done

osascript -e "display dialog \"Listo: ${OK_COUNT} archivo(s) procesados a '${TARGET_EXT}'.\nErrores: ${ERR_COUNT}\" buttons {\"OK\"} default button 1 with title \"Cambiar Formato\"" >/dev/null
