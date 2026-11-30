$ErrorActionPreference = "Stop"
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$vbsPath = Join-Path $scriptDir "lanzar.vbs"
$binDir = Join-Path $scriptDir "bin"
$ffmpegExe = Join-Path $binDir "ffmpeg.exe"

if (-not (Test-Path -LiteralPath $vbsPath)) {
    Write-Error "No se encontró lanzar.vbs en $scriptDir"
    exit 1
}

# Si bin\ffmpeg.exe no está incluido (por ejemplo si se clonó desde GitHub sin binarios), descargarlo automáticamente
if (-not (Test-Path -LiteralPath $ffmpegExe)) {
    Write-Host "FFmpeg no encontrado en bin\ffmpeg.exe. Descargando versión portátil oficial..." -ForegroundColor Yellow
    New-Item -ItemType Directory -Force -Path $binDir | Out-Null
    $zipPath = Join-Path $env:TEMP "ffmpeg-win64.zip"
    $extractDir = Join-Path $env:TEMP "ffmpeg-extract"
    if (Test-Path $extractDir) { Remove-Item -Recurse -Force $extractDir }
    New-Item -ItemType Directory -Force -Path $extractDir | Out-Null

    if (Get-Command curl.exe -ErrorAction SilentlyContinue) {
        & curl.exe -L -sS "https://github.com/vot/ffbinaries-prebuilt/releases/download/v6.1/ffmpeg-6.1-win-64.zip" -o $zipPath
    } else {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $ProgressPreference = 'SilentlyContinue'
        Invoke-WebRequest -Uri "https://github.com/vot/ffbinaries-prebuilt/releases/download/v6.1/ffmpeg-6.1-win-64.zip" -OutFile $zipPath -UseBasicParsing
    }
    Expand-Archive -Path $zipPath -DestinationPath $extractDir -Force
    $exe = Get-ChildItem -Path $extractDir -Recurse -Filter "ffmpeg.exe" | Select-Object -First 1
    if ($exe) {
        Copy-Item -LiteralPath $exe.FullName -Destination $ffmpegExe -Force
        Write-Host "FFmpeg portátil instalado en $ffmpegExe" -ForegroundColor Green
    }
    Remove-Item -Force $zipPath -ErrorAction SilentlyContinue
    Remove-Item -Recurse -Force $extractDir -ErrorAction SilentlyContinue
} else {
    Write-Host "FFmpeg portátil detectado en bin\ffmpeg.exe." -ForegroundColor Green
}

# Crear acceso directo en Enviar a (SendTo)
$sendTo = [Environment]::GetFolderPath('SendTo')
$lnkPath = Join-Path $sendTo "Cambiar formato.lnk"
$wsh = New-Object -ComObject WScript.Shell
$sc = $wsh.CreateShortcut($lnkPath)
$sc.TargetPath = "$env:SystemRoot\System32\wscript.exe"
$sc.Arguments = ('"{0}"' -f $vbsPath)
$sc.WorkingDirectory = $scriptDir
$sc.Description = "Cambiar formato o extensión de los archivos seleccionados"
$sc.IconLocation = "$env:SystemRoot\System32\shell32.dll,238"
$sc.Save()

Write-Host ""
Write-Host "Instalación completada." -ForegroundColor Green
Write-Host "Ahora puedes seleccionar archivos, hacer clic derecho -> Enviar a -> Cambiar formato." -ForegroundColor Cyan
