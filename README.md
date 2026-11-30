# Cambiar Formato (Windows y macOS)

Herramienta ligera de clic derecho para **Windows (10/11)** y **macOS** que permite **cambiar la extensión al instante** o **convertir el formato real** de uno o varios archivos a la vez.

---

## ¿Qué problema resuelve?

### En Windows
Al descargar videos o audios desde ciertas plataformas web, nubes o apps (muy común con grabaciones de iPhone), los archivos suelen llegar con nombres cortados por fecha/hora como `Archivo (2026-11-26T18_02_07(14).991Z)` en lugar de `.mp4`.
- **Por dentro** el video está intacto (generalmente es un contenedor QuickTime/MP4), pero como Windows toma todo lo que va después del último punto como extensión, no sabe cómo abrirlo.
- Cambiar la extensión uno por uno con `F2` toma demasiado tiempo y Windows no permite cambiar extensiones en lote desde el clic derecho.

### En macOS
En Mac ocurre el problema inverso (y también con archivos descargados sin extensión):
- **Formatos de Windows/Web que macOS no abre de fábrica:** QuickTime y la vista previa de Finder no abren videos `.webm`, `.mkv`, `.avi`, `.wmv` ni audios `.ogg` o `.opus` (muy comunes en descargas web y notas de voz).
- **Entregas compatibles fuera de Apple:** muchas veces necesitas pasar fotos `.heic` a `.jpg` o videos `.mov` a `.mp4` para que clientes en Windows o plataformas web los abran sin errores.
- **Un solo flujo en Finder:** sin abrir Terminal ni escribir comandos, desde **Clic derecho → Acciones rápidas → Cambiar formato** puedes tanto corregir extensiones rotas en lote (como `.991Z)` → `.mp4`) como convertir formatos reales con **FFmpeg**.

---

Con esta herramienta seleccionas todos los archivos, haces **clic derecho** y cambias su extensión en **1 segundo** o los conviertes de verdad con **FFmpeg** cuando el formato interno es distinto (por ejemplo `.webm` → `.mp4` o `.opus` → `.mp3`).

---

## ¿Cómo funciona por dentro?

### En Windows
1. **Menú `Enviar a` (`SendTo`):** El instalador crea un acceso directo en la carpeta `SendTo` de Windows. Al seleccionar 1 o 100 archivos y elegir *Enviar a → Cambiar formato*, Windows pasa **todas las rutas juntas** en una sola llamada (a diferencia del menú contextual clásico, que abriría una ventana por archivo).
2. **`lanzar.vbs` (puente silencioso):** Evita que parpadee la consola negra de PowerShell y guarda la lista de rutas en un archivo temporal **UTF-8**. Esto evita errores con tildes, espacios, paréntesis `(14)` y el límite de caracteres de Windows.
3. **`CambiarFormato.ps1` (interfaz y motor):** Dibujada con `.NET Windows Forms` (nativo en Windows, sin instalar Python). Muestra una **vista previa en tiempo real** (`Archivo actual` → `Resultado`) y ofrece:
   - **Solo cambiar extensión (Instantáneo):** usa funciones nativas de archivo (`File.Move` / `File.Copy`) sin recodificar ni perder calidad.
   - **Convertir formato real (FFmpeg):** ejecuta `bin\ffmpeg.exe` de forma oculta para recodificar video, audio o imagen.
   - **Protección contra sobrescritura:** si ya existe un archivo con el nombre destino, agrega `_1`, `_2`, etc. automáticamente.

### En macOS
1. **Acción Rápida de Finder (`.workflow`):** El instalador crea `Cambiar Formato.workflow` en `~/Library/Services/`, integrando la opción en **Clic derecho → Acciones rápidas** (o **Servicios**) de Finder.
2. **`cambiar_formato.sh` (interfaz y motor):** Usa `zsh` y diálogos nativos de macOS (`osascript`) para elegir el formato destino, el modo (*Solo cambiar extensión* o *FFmpeg*) y si conservar el archivo original, aplicando la misma protección contra colisiones.

---

## Instalación paso a paso

### En Windows (10 / 11)
1. Descarga el repositorio (botón verde **Code → Download ZIP**) o clónalo:
   ```powershell
   git clone https://github.com/Samaplus/CambiarFormato.git
   ```
2. Descomprime la carpeta en una ubicación fija (por ejemplo `C:\CambiarFormato`).
3. Haz **doble clic en `instalar.bat`**.
   - Si `bin\ffmpeg.exe` no está presente, el instalador lo descarga automáticamente en `bin\`.
   - Crea el acceso directo **Cambiar formato** en tu menú **Enviar a**.
4. **Uso:** Selecciona tus archivos → **Clic derecho → Enviar a → Cambiar formato**.

### En macOS
1. Descarga **`CambiarFormato-Mac.zip`** desde la sección **Releases** (o descarga el repositorio completo).
2. Haz **doble clic** en el `.zip` para descomprimirlo.
3. Abre la carpeta `mac`, haz **clic derecho sobre `Instalar.command` → Abrir** *(si macOS muestra un aviso de seguridad la primera vez, vuelve a pulsar **Abrir**)*.
4. **Uso:** En **Finder**, selecciona tus archivos → **Clic derecho → Acciones rápidas** (o **Servicios**) **→ Cambiar formato**.

*(Opcional en macOS: si necesitas convertir formatos reales con FFmpeg y aún no lo tienes, ejecuta `brew install ffmpeg` en Terminal).*

---

## Desinstalación
- **Windows:** ejecuta `.\desinstalar.ps1` en PowerShell.
- **macOS:** ejecuta `./mac/desinstalar.sh` en Terminal.

---

## Licencia
MIT — Consulta [LICENSE](LICENSE).
