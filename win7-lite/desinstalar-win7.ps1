$sendTo = [Environment]::GetFolderPath('SendTo')
$lnkPath = Join-Path $sendTo "Cambiar formato.lnk"
if (Test-Path $lnkPath) {
    Remove-Item $lnkPath -Force
    Write-Host "Acceso directo eliminado." -ForegroundColor Green
} else {
    Write-Host "No se encontró acceso directo." -ForegroundColor Yellow
}
