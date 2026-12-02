# Cambiar Formato (Windows 10/11, macOS, Linux y Windows 7 Lite)

Herramienta ligera de clic derecho para **Windows (10/11)**, **macOS**, **Linux** y **Windows 7 (Lite)** que detecta automáticamente el formato real del archivo y permite **cambiar la extensión al instante** o **convertir el formato real** en un par de clics.

---

## ¿Qué incluye?

- **Detección inteligente automática:** lee la firma real del archivo (por ejemplo `.991Z)` que por dentro es QuickTime/MP4) y sugiere el formato y modo ideal sin bloquear tus opciones.
- **Cambio de extensión instantáneo:** corrige cientos de archivos en 1 segundo sin recodificar ni perder calidad.
- **Conversión real (FFmpeg + nativo):**
  - Video y audio (`.mp4`, `.mov`, `.webm`, `.mkv`, `.avi`, `.ts`, `.gif`, `.mp3`, `.m4a`, `.wav`, `.ogg`, `.opus`, `.aac`, `.flac`, etc.).
  - **Video → Miniatura / Imagen:** convierte `.mkv`, `.mp4`, `.mov` a `.jpe`, `.jpg`, `.jpeg`, `.png`, `.webp` extrayendo un fotograma.
  - **Rotar / Voltear** (90° derecha/izquierda, 180°, espejo) y **Comprimir para WhatsApp / Web**.
  - **Imágenes ↔ PDF y `.heic`:** une varias imágenes en **1 solo PDF**, extrae páginas de `.pdf` a `.png`/`.jpg` y convierte fotos `.heic` de iPhone.
- **Actualización en 1 clic:** `actualizar.bat` (Windows), `mac/actualizar.sh` (macOS) y `linux/actualizar.sh` (Linux) actualizan los scripts desde GitHub sin volver a descargar FFmpeg.

---

## Instalación rápida

### Windows 10 / 11
1. Descarga el repositorio (**Code → Download ZIP**) y descomprímelo en una carpeta fija (ej. `C:\CambiarFormato`).
2. Haz **doble clic en `instalar.bat`**.
3. **Uso:** Selecciona archivos → **Clic derecho → Enviar a → Cambiar formato**.
4. **Actualizar:** Doble clic en **`actualizar.bat`**.

### Windows 7 (Versión Lite — solo cambio de extensión)
1. Descarga **`CambiarFormato-Win7Lite.zip`** desde **Releases** (o usa la carpeta `win7-lite/`).
2. Haz **doble clic en `instalar-win7.bat`**.
3. **Uso:** Selecciona archivos → **Clic derecho → Enviar a → Cambiar formato**.

### macOS
1. Descarga **`CambiarFormato-Mac.zip`** desde **Releases** y descomprímelo.
2. Abre la carpeta `mac` → **clic derecho en `Instalar.command` → Abrir**.
3. **Uso:** En **Finder**, selecciona archivos → **Clic derecho → Acciones rápidas** (o **Servicios**) **→ Cambiar formato**.
4. **Actualizar:** Ejecuta `./mac/actualizar.sh` en Terminal.

### Linux (Ubuntu, Mint, Debian, Fedora, Arch)
1. Descarga **`CambiarFormato-Linux.zip`** desde **Releases** (o usa la carpeta `linux/`).
2. Ejecuta en Terminal:
   ```bash
   chmod +x linux/*.sh
   ./linux/instalar.sh
   ```
3. **Uso:** Selecciona archivos en Nautilus/Nemo/Caja → **Clic derecho → Scripts → Cambiar formato**.
4. **Actualizar:** `./linux/actualizar.sh`.

---

## Licencia
MIT — Consulta [LICENSE](LICENSE).
