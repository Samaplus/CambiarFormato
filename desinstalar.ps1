$sendTo = [Environment]::GetFolderPath('SendTo')
$lnkPath = Join-Path $sendTo "Cambiar formato.lnk"

if (Test-Path -LiteralPath $lnkPath) {
    Remove-Item -LiteralPath $lnkPath -Force
    Write-Host "Acceso directo eliminado de 'Enviar a': $lnkPath" -ForegroundColor Green
} else {
    Write-Host "No se encontró ningún acceso directo instalado en 'Enviar a'." -ForegroundColor Yellow
}
