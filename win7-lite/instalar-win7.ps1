$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$vbsPath = Join-Path $scriptDir "lanzar.vbs"
$sendTo = [Environment]::GetFolderPath('SendTo')
$lnkPath = Join-Path $sendTo "Cambiar formato.lnk"

$wsh = New-Object -ComObject WScript.Shell
$sc = $wsh.CreateShortcut($lnkPath)
$sc.TargetPath = "$env:SystemRoot\System32\wscript.exe"
$sc.Arguments = ('"{0}"' -f $vbsPath)
$sc.WorkingDirectory = $scriptDir
$sc.Description = "Cambiar extensión de archivos (Win7 Lite)"
$sc.IconLocation = "$env:SystemRoot\System32\shell32.dll,238"
$sc.Save()

Write-Host "Instalación Windows 7 Lite completada." -ForegroundColor Green
Write-Host "Uso: clic derecho -> Enviar a -> Cambiar formato." -ForegroundColor Cyan
