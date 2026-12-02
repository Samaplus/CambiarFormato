$ErrorActionPreference = "Stop"
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$baseUrl = "https://raw.githubusercontent.com/Samaplus/CambiarFormato/main"
$files = @("CambiarFormato.ps1", "lanzar.vbs", "instalar.ps1", "instalar.bat", "desinstalar.ps1", "actualizar.ps1", "actualizar.bat")

Write-Host "Buscando actualizaciones desde GitHub (Samaplus/CambiarFormato)..." -ForegroundColor Cyan
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$ProgressPreference = 'SilentlyContinue'

foreach ($f in $files) {
    $url = "$baseUrl/$f"
    $dst = Join-Path $scriptDir $f
    try {
        Invoke-WebRequest -Uri $url -OutFile $dst -UseBasicParsing
        Write-Host "  Actualizado: $f" -ForegroundColor Green
    } catch {
        Write-Warning "No se pudo actualizar $f : $($_.Exception.Message)"
    }
}

Write-Host ""
Write-Host "Actualización completada (sin volver a descargar FFmpeg)." -ForegroundColor Green
