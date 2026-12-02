#!/usr/bin/env bash

# Soportar tanto argumentos directos como scripts de Nautilus/Nemo/Caja
FILES=()
if [[ -n "${NAUTILUS_SCRIPT_SELECTED_FILE_PATHS:-}" ]]; then
    while IFS= read -r line; do
        [[ -n "$line" ]] && FILES+=("$line")
    done <<< "$NAUTILUS_SCRIPT_SELECTED_FILE_PATHS"
elif [[ -n "${NEMO_SCRIPT_SELECTED_FILE_PATHS:-}" ]]; then
    while IFS= read -r line; do
        [[ -n "$line" ]] && FILES+=("$line")
    done <<< "$NEMO_SCRIPT_SELECTED_FILE_PATHS"
else
    for arg in "$@"; do
        [[ -e "$arg" ]] && FILES+=("$arg")
    done
fi

if ! command -v zenity >/dev/null 2>&1; then
    echo "Error: zenity no está instalado. Instálalo con: sudo apt install zenity"
    exit 1
fi

if [[ ${#FILES[@]} -eq 0 ]]; then
    SELECTED=$(zenity --file-selection --multiple --separator=$'\n' --title="Selecciona archivos para cambiar formato" 2>/dev/null) || exit 0
    while IFS= read -r line; do
        [[ -n "$line" ]] && FILES+=("$line")
    done <<< "$SELECTED"
fi

[[ ${#FILES[@]} -eq 0 ]] && exit 0

FIRST_FILE="${FILES[0]}"
FIRST_EXT=".${FIRST_FILE##*.}"
FIRST_EXT="${FIRST_EXT,,}"
MIME_TYPE=$(file --mime-type -b "$FIRST_FILE" 2>/dev/null || echo "")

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
            REC_MODE="Convertir formato real (FFmpeg)"
        fi
        ;;
    video/*)
        DETECT_LABEL="Video (${MIME_TYPE#video/})"
        REC_EXT=".mp4"
        REC_MODE="Convertir formato real (FFmpeg)"
        ;;
    audio/*)
        DETECT_LABEL="Audio (${MIME_TYPE#audio/})"
        REC_EXT=".mp3"
        [[ "$FIRST_EXT" == ".mp3" ]] && REC_EXT=".wav"
        REC_MODE="Convertir formato real (FFmpeg)"
        ;;
    image/heic|image/heif)
        DETECT_LABEL="Imagen HEIC (iPhone)"
        REC_EXT=".jpg"
        REC_MODE="Convertir formato real (FFmpeg)"
        ;;
    image/*)
        DETECT_LABEL="Imagen (${MIME_TYPE#image/})"
        REC_EXT=".pdf"
        [[ "$FIRST_EXT" == ".webp" ]] && REC_EXT=".png"
        REC_MODE="Convertir formato real (FFmpeg)"
        ;;
    application/pdf)
        DETECT_LABEL="Documento PDF"
        REC_EXT=".png"
        REC_MODE="Convertir formato real (FFmpeg)"
        ;;
esac

FORMAT_CHOICE=$(zenity --list \
    --title="Cambiar Formato (${#FILES[@]} archivos)" \
    --text="Detectado: ${DETECT_LABEL}\nSugerencia: ${REC_EXT} (${REC_MODE})" \
    --column="Formato destino" \
    "$REC_EXT" ".mp4" ".mov" ".webm" ".mkv" ".avi" ".gif" ".mp3" ".m4a" ".wav" ".ogg" ".opus" ".jpg" ".jpeg" ".jpe" ".png" ".webp" ".heic" ".pdf" ".srt" ".txt" "Escribir otro formato..." \
    --height=400 --width=420 2>/dev/null) || exit 0

if [[ "$FORMAT_CHOICE" == "Escribir otro formato..." ]]; then
    FORMAT_CHOICE=$(zenity --entry --title="Formato personalizado" --text="Escribe la extensión destino (ej. .mp4, .jpe, .pdf):" --entry-text="$REC_EXT" 2>/dev/null) || exit 0
fi

TARGET_EXT="${FORMAT_CHOICE,,}"
TARGET_EXT="${TARGET_EXT// /}"
[[ -z "$TARGET_EXT" ]] && exit 0
[[ "$TARGET_EXT" != .* ]] && TARGET_EXT=".${TARGET_EXT}"

MODE_CHOICE=$(zenity --list \
    --title="Modo de operación" \
    --text="¿Cómo deseas procesar los archivos?" \
    --column="Modo" \
    "$REC_MODE" \
    "Solo cambiar extensión (Instantáneo)" \
    "Convertir formato real (FFmpeg)" \
    "Convertir + Comprimir (WhatsApp/Web)" \
    "Convertir + Rotar 90° derecha" \
    "Convertir + Rotar 90° izquierda" \
    "Convertir + Rotar 180°" \
    "Convertir + Voltear horizontal" \
    "Solo cambiar extensión (Conservar original)" \
    "Convertir formato real (Conservar original)" \
    --height=360 --width=420 2>/dev/null) || exit 0

KEEP_ORIGINAL=0
USE_CONVERT=1
COMPRESS=0
ROTATE_CODE="none"

[[ "$MODE_CHOICE" == "Solo cambiar extensión"* ]] && USE_CONVERT=0
[[ "$MODE_CHOICE" == *"Conservar original"* ]] && KEEP_ORIGINAL=1
[[ "$MODE_CHOICE" == *"Comprimir"* ]] && COMPRESS=1
[[ "$MODE_CHOICE" == *"Rotar 90° derecha"* ]] && ROTATE_CODE="90d"
[[ "$MODE_CHOICE" == *"Rotar 90° izquierda"* ]] && ROTATE_CODE="90i"
[[ "$MODE_CHOICE" == *"Rotar 180°"* ]] && ROTATE_CODE="180"
[[ "$MODE_CHOICE" == *"Voltear horizontal"* ]] && ROTATE_CODE="fliph"

get_unique_target() {
    local dir="$1" base="$2" ext="$3" src="$4"
    local candidate="${dir}/${base}${ext}"
    if [[ "$candidate" == "$src" || ! -e "$candidate" ]]; then echo "$candidate"; return; fi
    local i=1
    while true; do
        candidate="${dir}/${base}_${i}${ext}"
        if [[ ! -e "$candidate" ]]; then echo "$candidate"; return; fi
        ((i++))
    done
}

OK_COUNT=0
ERR_COUNT=0

# Unir imágenes a PDF si son varias imágenes y destino .pdf (usando img2pdf o magick/convert si existen)
if [[ $USE_CONVERT -eq 1 && "$TARGET_EXT" == ".pdf" && ${#FILES[@]} -gt 1 ]]; then
    if command -v img2pdf >/dev/null 2>&1 || command -v magick >/dev/null 2>&1 || command -v convert >/dev/null 2>&1; then
        if zenity --question --title="Unir en 1 PDF" --text="Seleccionaste ${#FILES[@]} archivos hacia .pdf.\n¿Deseas unir todas las imágenes en 1 solo archivo PDF?" 2>/dev/null; then
            FIRST_DIR=$(dirname "${FILES[0]}")
            DST_MERGED=$(get_unique_target "$FIRST_DIR" "Imagenes_Unidas" ".pdf" "${FILES[0]}")
            MERGED_OK=0
            if command -v img2pdf >/dev/null 2>&1; then
                img2pdf "${FILES[@]}" -o "$DST_MERGED" >/dev/null 2>&1 && MERGED_OK=1
            elif command -v magick >/dev/null 2>&1; then
                magick "${FILES[@]}" "$DST_MERGED" >/dev/null 2>&1 && MERGED_OK=1
            elif command -v convert >/dev/null 2>&1; then
                convert "${FILES[@]}" "$DST_MERGED" >/dev/null 2>&1 && MERGED_OK=1
            fi
            if [[ $MERGED_OK -eq 1 ]]; then
                if [[ $KEEP_ORIGINAL -eq 0 ]]; then rm -f "${FILES[@]}"; fi
                zenity --info --title="Cambiar Formato" --text="Listo: se unieron ${#FILES[@]} archivo(s) en $(basename "$DST_MERGED")." 2>/dev/null
                exit 0
            fi
        fi
    fi
fi

for SRC in "${FILES[@]}"; do
    [[ -f "$SRC" ]] || continue
    DIR=$(dirname "$SRC")
    FILENAME=$(basename "$SRC")
    BASE="${FILENAME%.*}"
    [[ -z "$BASE" ]] && BASE="$FILENAME"
    SRC_EXT=".${FILENAME##*.}"
    SRC_EXT="${SRC_EXT,,}"

    DST=$(get_unique_target "$DIR" "$BASE" "$TARGET_EXT" "$SRC")

    if [[ $USE_CONVERT -eq 0 ]]; then
        if [[ "$SRC" == "$DST" ]]; then ((OK_COUNT++)); continue; fi
        if [[ $KEEP_ORIGINAL -eq 1 ]]; then
            cp -p "$SRC" "$DST" && ((OK_COUNT++)) || ((ERR_COUNT++))
        else
            mv "$SRC" "$DST" && ((OK_COUNT++)) || ((ERR_COUNT++))
        fi
        continue
    fi

    CONVERTED=0

    # 1) PDF -> PNG/JPG con pdftoppm (incluido en poppler-utils)
    if [[ "$SRC_EXT" == ".pdf" && ( "$TARGET_EXT" == ".png" || "$TARGET_EXT" == ".jpg" || "$TARGET_EXT" == ".jpeg" || "$TARGET_EXT" == ".jpe" ) ]] && command -v pdftoppm >/dev/null 2>&1; then
        PPM_FLAG="-png"
        [[ "$TARGET_EXT" != ".png" ]] && PPM_FLAG="-jpeg"
        if pdftoppm "$PPM_FLAG" "$SRC" "${DIR}/${BASE}_pag" >/dev/null 2>&1; then
            CONVERTED=1
        fi
    # 2) Imagen -> PDF con img2pdf / magick / convert
    elif [[ "$TARGET_EXT" == ".pdf" ]]; then
        if command -v img2pdf >/dev/null 2>&1; then
            img2pdf "$SRC" -o "$DST" >/dev/null 2>&1 && CONVERTED=1
        elif command -v magick >/dev/null 2>&1; then
            magick "$SRC" "$DST" >/dev/null 2>&1 && CONVERTED=1
        elif command -v convert >/dev/null 2>&1; then
            convert "$SRC" "$DST" >/dev/null 2>&1 && CONVERTED=1
        fi
    # 3) HEIC -> Imagen con heif-convert / magick
    elif [[ "$SRC_EXT" == ".heic" || "$SRC_EXT" == ".heif" ]]; then
        if command -v heif-convert >/dev/null 2>&1; then
            heif-convert "$SRC" "$DST" >/dev/null 2>&1 && CONVERTED=1
        elif command -v magick >/dev/null 2>&1; then
            magick "$SRC" "$DST" >/dev/null 2>&1 && CONVERTED=1
        fi
    fi

    # 4) FFmpeg para video, audio, miniatura (.mkv -> .jpe/.jpg), rotar y comprimir
    if [[ $CONVERTED -eq 0 ]] && command -v ffmpeg >/dev/null 2>&1; then
        VF=""
        case "$ROTATE_CODE" in
            90d) VF="transpose=1" ;;
            90i) VF="transpose=2" ;;
            180) VF="transpose=2,transpose=2" ;;
            fliph) VF="hflip" ;;
        esac

        EXTRA=()
        if [[ "$SRC_EXT" =~ ^\.(mp4|mov|mkv|webm|avi|m4v|ts|flv|wmv|3gp)$ && "$TARGET_EXT" =~ ^\.(jpg|jpeg|jpe|png|webp|bmp|tif|tiff)$ ]]; then
            EXTRA+=(-frames:v 1)
            [[ "$TARGET_EXT" == ".jpe" ]] && EXTRA+=(-f image2 -c:v mjpeg)
        elif [[ $COMPRESS -eq 1 ]]; then
            if [[ "$TARGET_EXT" =~ ^\.(mp4|mov|mkv|webm|avi|m4v)$ ]]; then
                [[ -n "$VF" ]] && VF="${VF},scale='min(1280,iw)':-2" || VF="scale='min(1280,iw)':-2"
                EXTRA+=(-c:v libx264 -crf 28 -preset veryfast -c:a aac -b:a 128k)
            elif [[ "$TARGET_EXT" =~ ^\.(jpg|jpeg|jpe|webp)$ ]]; then
                EXTRA+=(-q:v 6)
                [[ "$TARGET_EXT" == ".jpe" ]] && EXTRA+=(-f image2 -c:v mjpeg)
            fi
        elif [[ "$TARGET_EXT" == ".jpe" ]]; then
            EXTRA+=(-f image2 -c:v mjpeg)
        fi

        if [[ -n "$VF" ]]; then
            ffmpeg -y -i "$SRC" -vf "$VF" "${EXTRA[@]}" "$DST" >/dev/null 2>&1 && CONVERTED=1
        else
            ffmpeg -y -i "$SRC" "${EXTRA[@]}" "$DST" >/dev/null 2>&1 && CONVERTED=1
        fi
    fi

    if [[ $CONVERTED -eq 1 ]]; then
        [[ $KEEP_ORIGINAL -eq 0 ]] && rm -f "$SRC"
        ((OK_COUNT++))
    else
        ((ERR_COUNT++))
    fi
done

zenity --info --title="Cambiar Formato" --text="Listo: ${OK_COUNT} archivo(s) procesados a '${TARGET_EXT}'.\nErrores: ${ERR_COUNT}" 2>/dev/null
