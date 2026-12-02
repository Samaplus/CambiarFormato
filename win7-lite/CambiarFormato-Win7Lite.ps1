param(
    [string]$ArgsFile = "",
    [string[]]$Files = @()
)

[System.Reflection.Assembly]::LoadWithPartialName("System.Windows.Forms") | Out-Null
[System.Reflection.Assembly]::LoadWithPartialName("System.Drawing") | Out-Null
[System.Windows.Forms.Application]::EnableVisualStyles()

$inputPaths = New-Object System.Collections.Generic.List[string]

if ($ArgsFile -and ([System.IO.File]::Exists($ArgsFile))) {
    try {
        $lines = [System.IO.File]::ReadAllLines($ArgsFile, [System.Text.Encoding]::UTF8)
        foreach ($line in $lines) {
            $trimmed = $line.Trim()
            if (-not $trimmed) { continue }
            if ([System.IO.File]::Exists($trimmed)) {
                $inputPaths.Add($trimmed)
            } elseif ([System.IO.Directory]::Exists($trimmed)) {
                foreach ($fi in [System.IO.Directory]::GetFiles($trimmed)) {
                    if (-not $inputPaths.Contains($fi)) { $inputPaths.Add($fi) }
                }
            }
        }
    } finally {
        try { [System.IO.File]::Delete($ArgsFile) } catch {}
    }
}

foreach ($f in $Files) {
    if ($f -and [System.IO.File]::Exists($f)) {
        if (-not $inputPaths.Contains($f)) { $inputPaths.Add($f) }
    }
}

if ($inputPaths.Count -eq 0) {
    $ofd = New-Object System.Windows.Forms.OpenFileDialog
    $ofd.Title = "Selecciona los archivos para cambiar extensión (Win7 Lite)"
    $ofd.Multiselect = $true
    $ofd.Filter = "Todos los archivos (*.*)|*.*"
    if ($ofd.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        foreach ($fn in $ofd.FileNames) { $inputPaths.Add($fn) }
    } else {
        exit 0
    }
}

if ($inputPaths.Count -eq 0) { exit 0 }

function Normalize-Extension([string]$ext) {
    $clean = $ext.Trim()
    if (-not $clean) { return "" }
    if (-not $clean.StartsWith(".")) { $clean = "." + $clean }
    return $clean.ToLowerInvariant()
}

function Get-UniqueTargetPath([string]$dir, [string]$baseName, [string]$ext, [string]$sourcePath) {
    $candidate = Join-Path $dir ($baseName + $ext)
    if ($candidate -eq $sourcePath) { return $candidate }
    if (-not ([System.IO.File]::Exists($candidate))) { return $candidate }
    $i = 1
    while ($true) {
        $candidate = Join-Path $dir ("{0}_{1}{2}" -f $baseName, $i, $ext)
        if (-not ([System.IO.File]::Exists($candidate))) { return $candidate }
        $i++
    }
}

function Detect-RealFormat([string]$filePath) {
    $ext = [System.IO.Path]::GetExtension($filePath).ToLowerInvariant()
    $bytes = New-Object byte[] 16
    $readCount = 0
    try {
        $fs = [System.IO.File]::OpenRead($filePath)
        try { $readCount = $fs.Read($bytes, 0, 16) } finally { $fs.Dispose() }
    } catch {}

    $ascii = if ($readCount -gt 0) { [System.Text.Encoding]::ASCII.GetString($bytes, 0, $readCount) } else { "" }

    if ($ascii.StartsWith("%PDF-")) { return @{ Label = "Documento PDF"; RecommendedExt = ".pdf" } }
    if ($readCount -ge 3 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xD8 -and $bytes[2] -eq 0xFF) { return @{ Label = "Imagen JPEG"; RecommendedExt = ".jpg" } }
    if ($readCount -ge 4 -and $bytes[0] -eq 0x89 -and $bytes[1] -eq 0x50 -and $bytes[2] -eq 0x4E -and $bytes[3] -eq 0x47) { return @{ Label = "Imagen PNG"; RecommendedExt = ".png" } }
    if ($ascii.StartsWith("GIF8")) { return @{ Label = "Imagen GIF"; RecommendedExt = ".gif" } }
    if ($readCount -ge 12 -and $ascii.StartsWith("RIFF")) {
        $sub = [System.Text.Encoding]::ASCII.GetString($bytes, 8, 4)
        if ($sub -eq "WEBP") { return @{ Label = "Imagen WebP"; RecommendedExt = ".webp" } }
        if ($sub -eq "WAVE") { return @{ Label = "Audio WAV"; RecommendedExt = ".wav" } }
        if ($sub -eq "AVI ") { return @{ Label = "Video AVI"; RecommendedExt = ".avi" } }
    }
    if ($readCount -ge 12 -and [System.Text.Encoding]::ASCII.GetString($bytes, 4, 4) -eq "ftyp") {
        $brand = [System.Text.Encoding]::ASCII.GetString($bytes, 8, 4)
        if ($brand -eq "M4A ") { return @{ Label = "Audio M4A"; RecommendedExt = ".m4a" } }
        return @{ Label = ("Video QuickTime/MP4 (actual: '{0}')" -f $ext); RecommendedExt = ".mp4" }
    }
    if ($readCount -ge 4 -and $bytes[0] -eq 0x1A -and $bytes[1] -eq 0x45 -and $bytes[2] -eq 0xDF -and $bytes[3] -eq 0xA3) {
        return @{ Label = "Video MKV/WebM"; RecommendedExt = ".mkv" }
    }
    if ($ascii.StartsWith("ID3")) { return @{ Label = "Audio MP3"; RecommendedExt = ".mp3" } }
    $extLabel = if ($ext) { $ext } else { "sin extensión" }
    return @{ Label = ("Archivo ({0})" -f $extLabel); RecommendedExt = ".mp4" }
}

$firstInfo = Detect-RealFormat $inputPaths[0]

$form = New-Object System.Windows.Forms.Form
$form.Text = "Cambiar Formato (Windows 7 Lite)"
$form.Size = New-Object System.Drawing.Size(620, 460)
$form.MinimumSize = New-Object System.Drawing.Size(520, 400)
$form.StartPosition = "CenterScreen"
$form.Font = New-Object System.Drawing.Font("Segoe UI", 9.5)

$lblHeader = New-Object System.Windows.Forms.Label
$lblHeader.Text = ("Archivos seleccionados: {0}  (Modo Lite: cambio instantáneo de extensión)" -f $inputPaths.Count)
$lblHeader.Font = New-Object System.Drawing.Font("Segoe UI", 10, [System.Drawing.FontStyle]::Bold)
$lblHeader.Location = New-Object System.Drawing.Point(16, 12)
$lblHeader.AutoSize = $true
$form.Controls.Add($lblHeader)

$lblDetected = New-Object System.Windows.Forms.Label
$lblDetected.Text = ("Detectado: {0}  •  Sugerencia: {1}" -f $firstInfo.Label, $firstInfo.RecommendedExt)
$lblDetected.ForeColor = [System.Drawing.Color]::FromArgb(0, 102, 184)
$lblDetected.Location = New-Object System.Drawing.Point(16, 36)
$lblDetected.AutoSize = $true
$form.Controls.Add($lblDetected)

$lblFormat = New-Object System.Windows.Forms.Label
$lblFormat.Text = "Nueva extensión:"
$lblFormat.Location = New-Object System.Drawing.Point(16, 68)
$lblFormat.AutoSize = $true
$form.Controls.Add($lblFormat)

$cmbFormat = New-Object System.Windows.Forms.ComboBox
$cmbFormat.Location = New-Object System.Drawing.Point(130, 65)
$cmbFormat.Size = New-Object System.Drawing.Size(140, 26)
$cmbFormat.DropDownStyle = [System.Windows.Forms.ComboBoxStyle]::DropDown
[void]$cmbFormat.Items.AddRange(@(".mp4", ".mov", ".mkv", ".avi", ".mp3", ".m4a", ".wav", ".jpg", ".jpeg", ".jpe", ".png", ".webp", ".pdf", ".srt", ".txt", ".zip"))
$cmbFormat.Text = $firstInfo.RecommendedExt
$form.Controls.Add($cmbFormat)

$chkKeepOriginal = New-Object System.Windows.Forms.CheckBox
$chkKeepOriginal.Text = "Conservar archivo original (crear copia)"
$chkKeepOriginal.Location = New-Object System.Drawing.Point(290, 67)
$chkKeepOriginal.AutoSize = $true
$form.Controls.Add($chkKeepOriginal)

$lvPreview = New-Object System.Windows.Forms.ListView
$lvPreview.Location = New-Object System.Drawing.Point(16, 104)
$lvPreview.Size = New-Object System.Drawing.Size(572, 260)
$lvPreview.View = [System.Windows.Forms.View]::Details
$lvPreview.FullRowSelect = $true
$lvPreview.GridLines = $true
$lvPreview.Anchor = [System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Bottom -bor [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Right
[void]$lvPreview.Columns.Add("Archivo actual", 275)
[void]$lvPreview.Columns.Add("Resultado", 275)
$form.Controls.Add($lvPreview)

function Update-Preview {
    $targetExt = Normalize-Extension $cmbFormat.Text
    $lvPreview.BeginUpdate()
    $lvPreview.Items.Clear()
    foreach ($p in $inputPaths) {
        $name = [System.IO.Path]::GetFileName($p)
        $base = [System.IO.Path]::GetFileNameWithoutExtension($p)
        if (-not $base) { $base = $name }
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

$btnCancel = New-Object System.Windows.Forms.Button
$btnCancel.Text = "Cancelar"
$btnCancel.Size = New-Object System.Drawing.Size(100, 32)
$btnCancel.Location = New-Object System.Drawing.Point(378, 378)
$btnCancel.Anchor = [System.Windows.Forms.AnchorStyles]::Bottom -bor [System.Windows.Forms.AnchorStyles]::Right
$btnCancel.Add_Click({ $form.Close() })
$form.Controls.Add($btnCancel)

$btnApply = New-Object System.Windows.Forms.Button
$btnApply.Text = ("Aplicar ({0})" -f $inputPaths.Count)
$btnApply.Size = New-Object System.Drawing.Size(110, 32)
$btnApply.Location = New-Object System.Drawing.Point(486, 378)
$btnApply.Anchor = [System.Windows.Forms.AnchorStyles]::Bottom -bor [System.Windows.Forms.AnchorStyles]::Right
$form.AcceptButton = $btnApply
$form.CancelButton = $btnCancel
$form.Controls.Add($btnApply)

$btnApply.Add_Click({
    $targetExt = Normalize-Extension $cmbFormat.Text
    if (-not $targetExt) {
        [System.Windows.Forms.MessageBox]::Show("Escribe o selecciona una extensión válida.", "Formato inválido", "OK", "Warning") | Out-Null
        return
    }
    $okCount = 0
    $errors = New-Object System.Collections.Generic.List[string]
    foreach ($src in $inputPaths) {
        try {
            $dir = [System.IO.Path]::GetDirectoryName($src)
            $base = [System.IO.Path]::GetFileNameWithoutExtension($src)
            if (-not $base) { $base = [System.IO.Path]::GetFileName($src) }
            $dst = Get-UniqueTargetPath $dir $base $targetExt $src
            if ($src -eq $dst) { $okCount++; continue }
            if ($chkKeepOriginal.Checked) {
                [System.IO.File]::Copy($src, $dst, $false)
            } else {
                [System.IO.File]::Move($src, $dst)
            }
            $okCount++
        } catch {
            $errors.Add(("{0}: {1}" -f [System.IO.Path]::GetFileName($src), $_.Exception.Message))
        }
    }
    if ($errors.Count -eq 0) {
        [System.Windows.Forms.MessageBox]::Show(("Listo: {0} archivo(s) cambiados a '{1}'." -f $okCount, $targetExt), "Completado", "OK", "Information") | Out-Null
        $form.Close()
    } else {
        [System.Windows.Forms.MessageBox]::Show(("Procesados: {0}`nErrores: {1}`n`n{2}" -f $okCount, $errors.Count, ($errors -join "`n")), "Avisos", "OK", "Warning") | Out-Null
    }
})

[void]$form.ShowDialog()
