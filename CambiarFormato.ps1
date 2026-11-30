param(
    [string]$ArgsFile = "",
    [string[]]$Files = @()
)

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

# Recopilar rutas de entrada
$inputPaths = New-Object System.Collections.Generic.List[string]

if ($ArgsFile -and (Test-Path -LiteralPath $ArgsFile)) {
    try {
        $lines = [System.IO.File]::ReadAllLines($ArgsFile, [System.Text.Encoding]::UTF8)
        foreach ($line in $lines) {
            $trimmed = $line.Trim()
            if ($trimmed -and (Test-Path -LiteralPath $trimmed -PathType Leaf)) {
                $inputPaths.Add($trimmed)
            }
        }
    } finally {
        Remove-Item -LiteralPath $ArgsFile -Force -ErrorAction SilentlyContinue
    }
}

foreach ($f in $Files) {
    if ($f -and (Test-Path -LiteralPath $f -PathType Leaf)) {
        if (-not $inputPaths.Contains($f)) {
            $inputPaths.Add($f)
        }
    }
}

# Si se abre sin argumentos, permitir elegir archivos manualmente
if ($inputPaths.Count -eq 0) {
    $ofd = New-Object System.Windows.Forms.OpenFileDialog
    $ofd.Title = "Selecciona los archivos a los que deseas cambiar el formato"
    $ofd.Multiselect = $true
    $ofd.Filter = "Todos los archivos (*.*)|*.*"
    if ($ofd.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        foreach ($fn in $ofd.FileNames) {
            $inputPaths.Add($fn)
        }
    } else {
        exit 0
    }
}

if ($inputPaths.Count -eq 0) {
    exit 0
}

function Normalize-Extension([string]$ext) {
    $clean = $ext.Trim()
    if (-not $clean) { return "" }
    if (-not $clean.StartsWith(".")) {
        $clean = "." + $clean
    }
    return $clean.ToLowerInvariant()
}

function Get-UniqueTargetPath([string]$dir, [string]$baseName, [string]$ext, [string]$sourcePath) {
    $candidate = Join-Path $dir ($baseName + $ext)
    if ($candidate -eq $sourcePath) {
        return $candidate
    }
    if (-not (Test-Path -LiteralPath $candidate)) {
        return $candidate
    }
    $i = 1
    while ($true) {
        $candidate = Join-Path $dir ("{0}_{1}{2}" -f $baseName, $i, $ext)
        if (-not (Test-Path -LiteralPath $candidate)) {
            return $candidate
        }
        $i++
    }
}

function Find-FFmpeg {
    $localFfmpeg = Join-Path $PSScriptRoot "bin\ffmpeg.exe"
    if (Test-Path -LiteralPath $localFfmpeg) { return $localFfmpeg }
    $cmd = Get-Command ffmpeg -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    return $null
}

$ffmpegPath = Find-FFmpeg

# Construir ventana principal
$form = New-Object System.Windows.Forms.Form
$form.Text = "Cambiar Formato de Archivos"
$form.Size = New-Object System.Drawing.Size(640, 480)
$form.MinimumSize = New-Object System.Drawing.Size(540, 420)
$form.StartPosition = "CenterScreen"
$form.Font = New-Object System.Drawing.Font("Segoe UI", 9.5)
$form.BackColor = [System.Drawing.Color]::FromArgb(248, 249, 250)

# Encabezado
$lblHeader = New-Object System.Windows.Forms.Label
$lblHeader.Text = ("Archivos seleccionados: {0}" -f $inputPaths.Count)
$lblHeader.Font = New-Object System.Drawing.Font("Segoe UI", 11, [System.Drawing.FontStyle]::Bold)
$lblHeader.Location = New-Object System.Drawing.Point(16, 14)
$lblHeader.AutoSize = $true
$form.Controls.Add($lblHeader)

# Selector de formato destino
$lblFormat = New-Object System.Windows.Forms.Label
$lblFormat.Text = "Nuevo formato:"
$lblFormat.Location = New-Object System.Drawing.Point(16, 52)
$lblFormat.AutoSize = $true
$form.Controls.Add($lblFormat)

$cmbFormat = New-Object System.Windows.Forms.ComboBox
$cmbFormat.Location = New-Object System.Drawing.Point(125, 49)
$cmbFormat.Size = New-Object System.Drawing.Size(140, 26)
$cmbFormat.DropDownStyle = [System.Windows.Forms.ComboBoxStyle]::DropDown
[void]$cmbFormat.Items.AddRange(@(".mp4", ".mov", ".webm", ".m4v", ".mkv", ".avi", ".gif", ".mp3", ".m4a", ".wav", ".ogg", ".opus", ".aac", ".flac", ".jpg", ".png", ".webp", ".heic", ".avif", ".pdf", ".srt", ".txt"))
$cmbFormat.Text = ".mp4"
$form.Controls.Add($cmbFormat)

$lblHint = New-Object System.Windows.Forms.Label
$lblHint.Text = "(Puedes elegir de la lista o escribir cualquier extensión)"
$lblHint.ForeColor = [System.Drawing.Color]::FromArgb(100, 100, 100)
$lblHint.Location = New-Object System.Drawing.Point(275, 53)
$lblHint.AutoSize = $true
$form.Controls.Add($lblHint)

# Modo de operación
$grpMode = New-Object System.Windows.Forms.GroupBox
$grpMode.Text = "Modo"
$grpMode.Location = New-Object System.Drawing.Point(16, 86)
$grpMode.Size = New-Object System.Drawing.Size(592, 78)
$grpMode.Anchor = [System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Right
$form.Controls.Add($grpMode)

$rbRename = New-Object System.Windows.Forms.RadioButton
$rbRename.Text = "Solo cambiar extensión (Instantáneo, sin recodificar — ideal para .991Z), .mov, etc.)"
$rbRename.Location = New-Object System.Drawing.Point(12, 22)
$rbRename.AutoSize = $true
$rbRename.Checked = $true
$grpMode.Controls.Add($rbRename)

$rbConvert = New-Object System.Windows.Forms.RadioButton
if ($ffmpegPath) {
    $rbConvert.Text = "Convertir formato real usando FFmpeg (para cambiar códec o formato de audio/video/imagen)"
} else {
    $rbConvert.Text = "Convertir formato real (FFmpeg no detectado en el equipo)"
}
$rbConvert.Location = New-Object System.Drawing.Point(12, 48)
$rbConvert.AutoSize = $true
$grpMode.Controls.Add($rbConvert)

# Checkbox conservar original
$chkKeepOriginal = New-Object System.Windows.Forms.CheckBox
$chkKeepOriginal.Text = "Conservar archivo original (crear una copia con el nuevo formato)"
$chkKeepOriginal.Location = New-Object System.Drawing.Point(16, 174)
$chkKeepOriginal.AutoSize = $true
$form.Controls.Add($chkKeepOriginal)

# Lista de vista previa
$lvPreview = New-Object System.Windows.Forms.ListView
$lvPreview.Location = New-Object System.Drawing.Point(16, 206)
$lvPreview.Size = New-Object System.Drawing.Size(592, 175)
$lvPreview.View = [System.Windows.Forms.View]::Details
$lvPreview.FullRowSelect = $true
$lvPreview.GridLines = $true
$lvPreview.Anchor = [System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Bottom -bor [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Right
[void]$lvPreview.Columns.Add("Archivo actual", 285)
[void]$lvPreview.Columns.Add("Resultado", 285)
$form.Controls.Add($lvPreview)

function Update-Preview {
    $targetExt = Normalize-Extension $cmbFormat.Text
    $lvPreview.BeginUpdate()
    $lvPreview.Items.Clear()
    foreach ($p in $inputPaths) {
        $name = [System.IO.Path]::GetFileName($p)
        $base = [System.IO.Path]::GetFileNameWithoutExtension($p)
        $newName = if ($targetExt) { $base + $targetExt } else { $name }
        $item = New-Object System.Windows.Forms.ListViewItem($name)
        [void]$item.SubItems.Add($newName)
        [void]$lvPreview.Items.Add($item)
    }
    $lvPreview.EndUpdate()
}

$cmbFormat.Add_TextChanged({ Update-Preview })
$cmbFormat.Add_SelectedIndexChanged({ Update-Preview })
Update-Preview

# Botones inferiores
$btnCancel = New-Object System.Windows.Forms.Button
$btnCancel.Text = "Cancelar"
$btnCancel.Size = New-Object System.Drawing.Size(100, 32)
$btnCancel.Location = New-Object System.Drawing.Point(400, 396)
$btnCancel.Anchor = [System.Windows.Forms.AnchorStyles]::Bottom -bor [System.Windows.Forms.AnchorStyles]::Right
$btnCancel.Add_Click({ $form.Close() })
$form.Controls.Add($btnCancel)

$btnApply = New-Object System.Windows.Forms.Button
$btnApply.Text = ("Aplicar ({0})" -f $inputPaths.Count)
$btnApply.Size = New-Object System.Drawing.Size(110, 32)
$btnApply.Location = New-Object System.Drawing.Point(508, 396)
$btnApply.BackColor = [System.Drawing.Color]::FromArgb(0, 120, 212)
$btnApply.ForeColor = [System.Drawing.Color]::White
$btnApply.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$btnApply.Anchor = [System.Windows.Forms.AnchorStyles]::Bottom -bor [System.Windows.Forms.AnchorStyles]::Right
$form.AcceptButton = $btnApply
$form.CancelButton = $btnCancel
$form.Controls.Add($btnApply)

$btnApply.Add_Click({
    $targetExt = Normalize-Extension $cmbFormat.Text
    if (-not $targetExt) {
        [System.Windows.Forms.MessageBox]::Show("Escribe o selecciona un formato destino válido (por ejemplo .mp4).", "Formato inválido", "OK", "Warning") | Out-Null
        return
    }

    if ($rbConvert.Checked -and (-not $ffmpegPath)) {
        [System.Windows.Forms.MessageBox]::Show(
            "FFmpeg no está instalado en este equipo.`n`nPara conversiones reales puedes instalarlo ejecutando en PowerShell:`nwinget install Gyan.FFmpeg`n`nO usa la opción 'Solo cambiar extensión' para archivos como .991Z).",
            "FFmpeg requerido", "OK", "Information"
        ) | Out-Null
        return
    }

    $btnApply.Enabled = $false
    $btnCancel.Enabled = $false
    $form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor

    $okCount = 0
    $errors = New-Object System.Collections.Generic.List[string]

    foreach ($src in $inputPaths) {
        try {
            $dir = [System.IO.Path]::GetDirectoryName($src)
            $base = [System.IO.Path]::GetFileNameWithoutExtension($src)
            $dst = Get-UniqueTargetPath $dir $base $targetExt $src

            if ($src -eq $dst) {
                $okCount++
                continue
            }

            if ($rbRename.Checked) {
                if ($chkKeepOriginal.Checked) {
                    [System.IO.File]::Copy($src, $dst, $false)
                } else {
                    [System.IO.File]::Move($src, $dst)
                }
                $okCount++
            } else {
                $psi = New-Object System.Diagnostics.ProcessStartInfo
                $psi.FileName = $ffmpegPath
                $psi.Arguments = ('-y -i "{0}" "{1}"' -f $src, $dst)
                $psi.UseShellExecute = $false
                $psi.CreateNoWindow = $true
                $psi.RedirectStandardError = $true
                $proc = [System.Diagnostics.Process]::Start($psi)
                $stderr = $proc.StandardError.ReadToEnd()
                $proc.WaitForExit()
                if ($proc.ExitCode -eq 0 -and (Test-Path -LiteralPath $dst)) {
                    if (-not $chkKeepOriginal.Checked) {
                        Remove-Item -LiteralPath $src -Force
                    }
                    $okCount++
                } else {
                    $errors.Add(("{0}: FFmpeg devolvió código {1}" -f [System.IO.Path]::GetFileName($src), $proc.ExitCode))
                }
            }
        } catch {
            $errors.Add(("{0}: {1}" -f [System.IO.Path]::GetFileName($src), $_.Exception.Message))
        }
    }

    $form.Cursor = [System.Windows.Forms.Cursors]::Default

    if ($errors.Count -eq 0) {
        [System.Windows.Forms.MessageBox]::Show(
            ("Listo: se procesaron {0} archivo(s) a '{1}'." -f $okCount, $targetExt),
            "Proceso completado", "OK", "Information"
        ) | Out-Null
        $form.Close()
    } else {
        $msg = ("Procesados: {0}`nErrores: {1}`n`n{2}" -f $okCount, $errors.Count, ($errors -join "`n"))
        [System.Windows.Forms.MessageBox]::Show($msg, "Completado con avisos", "OK", "Warning") | Out-Null
        $btnApply.Enabled = $true
        $btnCancel.Enabled = $true
    }
})

[void]$form.ShowDialog()
