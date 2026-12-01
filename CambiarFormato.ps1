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
            if (-not $trimmed) { continue }
            if (Test-Path -LiteralPath $trimmed -PathType Leaf) {
                $inputPaths.Add($trimmed)
            } elseif (Test-Path -LiteralPath $trimmed -PathType Container) {
                Get-ChildItem -LiteralPath $trimmed -File | ForEach-Object {
                    if (-not $inputPaths.Contains($_.FullName)) { $inputPaths.Add($_.FullName) }
                }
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
    if (-not (Test-Path -LiteralPath $candidate)) { return $candidate }
    $i = 1
    while ($true) {
        $candidate = Join-Path $dir ("{0}_{1}{2}" -f $baseName, $i, $ext)
        if (-not (Test-Path -LiteralPath $candidate)) { return $candidate }
        $i++
    }
}

function Find-Tool([string]$exeName) {
    $localTool = Join-Path $PSScriptRoot ("bin\" + $exeName)
    if (Test-Path -LiteralPath $localTool) { return $localTool }
    $cmd = Get-Command $exeName -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    return $null
}

function Detect-RealFormat([string]$filePath) {
    $ext = [System.IO.Path]::GetExtension($filePath).ToLowerInvariant()
    $bytes = New-Object byte[] 16
    $readCount = 0
    try {
        $fs = [System.IO.File]::OpenRead($filePath)
        try { $readCount = $fs.Read($bytes, 0, 16) } finally { $fs.Dispose() }
    } catch { }

    $ascii = if ($readCount -gt 0) { [System.Text.Encoding]::ASCII.GetString($bytes, 0, $readCount) } else { "" }

    # PDF (%PDF-)
    if ($ascii.StartsWith("%PDF-")) {
        return @{ Kind = "pdf"; Label = "Documento PDF"; RecommendedExt = ".png"; RecommendedMode = "convert" }
    }
    # JPEG (FF D8 FF)
    if ($readCount -ge 3 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xD8 -and $bytes[2] -eq 0xFF) {
        $recExt = if ($ext -in @(".jpg", ".jpeg")) { ".pdf" } else { ".jpg" }
        $recMode = if ($ext -in @(".jpg", ".jpeg")) { "convert" } else { "rename" }
        return @{ Kind = "image"; Label = "Imagen JPEG"; RecommendedExt = $recExt; RecommendedMode = $recMode }
    }
    # PNG (89 50 4E 47)
    if ($readCount -ge 4 -and $bytes[0] -eq 0x89 -and $bytes[1] -eq 0x50 -and $bytes[2] -eq 0x4E -and $bytes[3] -eq 0x47) {
        $recExt = if ($ext -eq ".png") { ".pdf" } else { ".png" }
        $recMode = if ($ext -eq ".png") { "convert" } else { "rename" }
        return @{ Kind = "image"; Label = "Imagen PNG"; RecommendedExt = $recExt; RecommendedMode = $recMode }
    }
    # GIF (GIF87a / GIF89a)
    if ($ascii.StartsWith("GIF8")) {
        return @{ Kind = "image"; Label = "Imagen GIF"; RecommendedExt = ".mp4"; RecommendedMode = "convert" }
    }
    # RIFF (WEBP, WAV, AVI)
    if ($readCount -ge 12 -and $ascii.StartsWith("RIFF")) {
        $sub = [System.Text.Encoding]::ASCII.GetString($bytes, 8, 4)
        if ($sub -eq "WEBP") { return @{ Kind = "image"; Label = "Imagen WebP"; RecommendedExt = ".png"; RecommendedMode = "convert" } }
        if ($sub -eq "WAVE") { return @{ Kind = "audio"; Label = "Audio WAV"; RecommendedExt = ".mp3"; RecommendedMode = "convert" } }
        if ($sub -eq "AVI ") { return @{ Kind = "video"; Label = "Video AVI"; RecommendedExt = ".mp4"; RecommendedMode = "convert" } }
    }
    # ftyp (MP4, MOV, HEIC, M4A)
    if ($readCount -ge 12 -and [System.Text.Encoding]::ASCII.GetString($bytes, 4, 4) -eq "ftyp") {
        $brand = [System.Text.Encoding]::ASCII.GetString($bytes, 8, 4)
        if ($brand -in @("heic", "heix", "mif1", "msf1")) {
            return @{ Kind = "image"; Label = "Imagen HEIC (iPhone)"; RecommendedExt = ".jpg"; RecommendedMode = "convert" }
        }
        if ($brand -eq "M4A ") {
            $recMode = if ($ext -eq ".m4a") { "convert" } else { "rename" }
            $recExt = if ($ext -eq ".m4a") { ".mp3" } else { ".m4a" }
            return @{ Kind = "audio"; Label = "Audio M4A"; RecommendedExt = $recExt; RecommendedMode = $recMode }
        }
        if ($ext -notin @(".mp4", ".mov", ".m4v")) {
            return @{ Kind = "video"; Label = ("Video QuickTime/MP4 (extensión rota '{0}')" -f $ext); RecommendedExt = ".mp4"; RecommendedMode = "rename" }
        }
        $recExt = if ($ext -eq ".mov") { ".mp4" } else { ".mp3" }
        return @{ Kind = "video"; Label = "Video MP4/MOV"; RecommendedExt = $recExt; RecommendedMode = "convert" }
    }
    # MKV / WebM (1A 45 DF A3)
    if ($readCount -ge 4 -and $bytes[0] -eq 0x1A -and $bytes[1] -eq 0x45 -and $bytes[2] -eq 0xDF -and $bytes[3] -eq 0xA3) {
        return @{ Kind = "video"; Label = "Video WebM/MKV"; RecommendedExt = ".mp4"; RecommendedMode = "convert" }
    }
    # Audio MP3 / FLAC / OGG
    if ($ascii.StartsWith("ID3") -or ($readCount -ge 2 -and $bytes[0] -eq 0xFF -and ($bytes[1] -band 0xE0) -eq 0xE0)) {
        return @{ Kind = "audio"; Label = "Audio MP3"; RecommendedExt = ".wav"; RecommendedMode = "convert" }
    }
    if ($ascii.StartsWith("fLaC") -or $ascii.StartsWith("OggS")) {
        return @{ Kind = "audio"; Label = "Audio OGG/FLAC"; RecommendedExt = ".mp3"; RecommendedMode = "convert" }
    }
    # Office / ZIP (PK 03 04)
    if ($ext -in @(".docx", ".xlsx", ".pptx", ".doc", ".xls", ".ppt")) {
        return @{ Kind = "office"; Label = "Documento Office"; RecommendedExt = ".pdf"; RecommendedMode = "convert" }
    }

    $extLabel = if ($ext) { $ext } else { "sin extensión" }
    return @{ Kind = "other"; Label = ("Archivo ({0})" -f $extLabel); RecommendedExt = ".mp4"; RecommendedMode = "rename" }
}

function Convert-ImageToPdfNative([string]$srcImage, [string]$dstPdf, [string]$ffmpegPath) {
    $tempJpg = $null
    try {
        $ext = [System.IO.Path]::GetExtension($srcImage).ToLowerInvariant()
        $jpgBytes = $null
        $w = 0; $h = 0

        if ($ext -in @(".jpg", ".jpeg")) {
            $img = [System.Drawing.Image]::FromFile($srcImage)
            try { $w = $img.Width; $h = $img.Height } finally { $img.Dispose() }
            $jpgBytes = [System.IO.File]::ReadAllBytes($srcImage)
        } else {
            $loadPath = $srcImage
            if ($ext -in @(".webp", ".avif") -and $ffmpegPath) {
                $tempJpg = [System.IO.Path]::ChangeExtension([System.IO.Path]::GetTempFileName(), ".jpg")
                $p = Start-Process -FilePath $ffmpegPath -ArgumentList @("-y", "-i", $srcImage, $tempJpg) -Wait -PassThru -WindowStyle Hidden
                if ($p.ExitCode -eq 0 -and (Test-Path -LiteralPath $tempJpg)) { $loadPath = $tempJpg }
            }
            $img = [System.Drawing.Image]::FromFile($loadPath)
            try {
                $w = $img.Width; $h = $img.Height
                # Dibujar sobre fondo blanco para que PNGs transparentes no salgan con fondo negro en JPEG/PDF
                $flat = New-Object System.Drawing.Bitmap($w, $h, [System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
                try {
                    $g = [System.Drawing.Graphics]::FromImage($flat)
                    try {
                        $g.Clear([System.Drawing.Color]::White)
                        $g.DrawImage($img, 0, 0, $w, $h)
                    } finally { $g.Dispose() }
                    $ms = New-Object System.IO.MemoryStream
                    try {
                        $flat.Save($ms, [System.Drawing.Imaging.ImageFormat]::Jpeg)
                        $jpgBytes = $ms.ToArray()
                    } finally { $ms.Dispose() }
                } finally { $flat.Dispose() }
            } finally { $img.Dispose() }
        }

        # Construir PDF 1.4 válido envolviendo el flujo JPEG (0 dependencias externas)
        $enc = [System.Text.Encoding]::ASCII
        $out = New-Object System.IO.MemoryStream
        $offsets = New-Object System.Collections.Generic.List[long]

        $writeStr = { param($s) $b = $enc.GetBytes($s); $out.Write($b, 0, $b.Length) }
        & $writeStr "%PDF-1.4`n"

        $offsets.Add($out.Position)
        & $writeStr "1 0 obj`n<< /Type /Catalog /Pages 2 0 R >>`nendobj`n"

        $offsets.Add($out.Position)
        & $writeStr "2 0 obj`n<< /Type /Pages /Kids [3 0 R] /Count 1 >>`nendobj`n"

        $offsets.Add($out.Position)
        & $writeStr ("3 0 obj`n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 {0} {1}] /Resources << /XObject << /Im0 4 0 R >> >> /Contents 5 0 R >>`nendobj`n" -f $w, $h)

        $offsets.Add($out.Position)
        & $writeStr ("4 0 obj`n<< /Type /XObject /Subtype /Image /Width {0} /Height {1} /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length {2} >>`nstream`n" -f $w, $h, $jpgBytes.Length)
        $out.Write($jpgBytes, 0, $jpgBytes.Length)
        & $writeStr "`nendstream`nendobj`n"

        $contentStream = ("q {0} 0 0 {1} 0 0 cm /Im0 Do Q" -f $w, $h)
        $offsets.Add($out.Position)
        & $writeStr ("5 0 obj`n<< /Length {0} >>`nstream`n{1}`nendstream`nendobj`n" -f $contentStream.Length, $contentStream)

        $xrefPos = $out.Position
        & $writeStr "xref`n0 6`n0000000000 65535 f `n"
        foreach ($off in $offsets) {
            & $writeStr ("{0:D10} 00000 n `n" -f $off)
        }
        & $writeStr ("trailer`n<< /Size 6 /Root 1 0 R >>`nstartxref`n{0}`n%%EOF" -f $xrefPos)

        [System.IO.File]::WriteAllBytes($dstPdf, $out.ToArray())
        $out.Dispose()
        return $true
    } finally {
        if ($tempJpg -and (Test-Path -LiteralPath $tempJpg)) { Remove-Item -LiteralPath $tempJpg -Force -ErrorAction SilentlyContinue }
    }
}

function Convert-PdfToImagesNative([string]$srcPdf, [string]$dir, [string]$base, [string]$targetExt) {
    Add-Type -AssemblyName System.Runtime.WindowsRuntime
    $null = [Windows.Storage.StorageFile, Windows.Storage, ContentType = WindowsRuntime]
    $null = [Windows.Data.Pdf.PdfDocument, Windows.Data.Pdf, ContentType = WindowsRuntime]
    $null = [Windows.Storage.Streams.InMemoryRandomAccessStream, Windows.Storage.Streams, ContentType = WindowsRuntime]

    $asTaskGeneric = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
        $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'
    })[0]
    $asTaskAction = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
        $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncAction'
    })[0]

    $awaitOp = {
        param($op, $resultType)
        $task = $asTaskGeneric.MakeGenericMethod($resultType).Invoke($null, @($op))
        $task.Wait()
        return $task.Result
    }

    $storageFile = & $awaitOp ([Windows.Storage.StorageFile]::GetFileFromPathAsync($srcPdf)) ([Windows.Storage.StorageFile])
    $pdfDoc = & $awaitOp ([Windows.Data.Pdf.PdfDocument]::LoadFromFileAsync($storageFile)) ([Windows.Data.Pdf.PdfDocument])

    $imgFormat = if ($targetExt -in @(".jpg", ".jpeg")) { [System.Drawing.Imaging.ImageFormat]::Jpeg } else { [System.Drawing.Imaging.ImageFormat]::Png }
    $pageCount = $pdfDoc.PageCount

    for ($i = 0; $i -lt $pageCount; $i++) {
        $page = $pdfDoc.GetPage([uint32]$i)
        $ras = New-Object Windows.Storage.Streams.InMemoryRandomAccessStream
        try {
            $action = $page.RenderToStreamAsync($ras)
            $task = $asTaskAction.Invoke($null, @($action))
            $task.Wait()

            $netStream = [System.IO.WindowsRuntimeStreamExtensions]::AsStreamForRead($ras.GetInputStreamAt(0))
            $bmp = [System.Drawing.Image]::FromStream($netStream)
            try {
                $pageBase = if ($pageCount -eq 1) { $base } else { "{0}_pag{1}" -f $base, ($i + 1) }
                $dst = Get-UniqueTargetPath $dir $pageBase $targetExt $srcPdf
                $bmp.Save($dst, $imgFormat)
            } finally {
                $bmp.Dispose()
                $netStream.Dispose()
            }
        } finally {
            $ras.Dispose()
            $page.Dispose()
        }
    }
    $pdfDoc = $null
    $storageFile = $null
    [System.GC]::Collect()
    [System.GC]::WaitForPendingFinalizers()
    return $true
}

function Convert-HeicNative([string]$srcHeic, [string]$dstPath, [string]$targetExt) {
    Add-Type -AssemblyName System.Runtime.WindowsRuntime
    $null = [Windows.Storage.StorageFile, Windows.Storage, ContentType = WindowsRuntime]
    $null = [Windows.Storage.FileAccessMode, Windows.Storage, ContentType = WindowsRuntime]
    $null = [Windows.Graphics.Imaging.BitmapDecoder, Windows.Graphics.Imaging, ContentType = WindowsRuntime]
    $null = [Windows.Graphics.Imaging.BitmapEncoder, Windows.Graphics.Imaging, ContentType = WindowsRuntime]
    $null = [Windows.Graphics.Imaging.SoftwareBitmap, Windows.Graphics.Imaging, ContentType = WindowsRuntime]

    $asTaskGeneric = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
        $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'
    })[0]
    $asTaskAction = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
        $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncAction'
    })[0]

    $awaitOp = {
        param($op, $resultType)
        $task = $asTaskGeneric.MakeGenericMethod($resultType).Invoke($null, @($op))
        $task.Wait()
        return $task.Result
    }

    $inFile = & $awaitOp ([Windows.Storage.StorageFile]::GetFileFromPathAsync($srcHeic)) ([Windows.Storage.StorageFile])
    $inStream = & $awaitOp ($inFile.OpenAsync([Windows.Storage.FileAccessMode]::Read)) ([Windows.Storage.Streams.IRandomAccessStream])
    try {
        $decoder = & $awaitOp ([Windows.Graphics.Imaging.BitmapDecoder]::CreateAsync($inStream)) ([Windows.Graphics.Imaging.BitmapDecoder])
        $softBmp = & $awaitOp ($decoder.GetSoftwareBitmapAsync()) ([Windows.Graphics.Imaging.SoftwareBitmap])
        try {
            $encoderId = switch ($targetExt) {
                ".png"  { [Windows.Graphics.Imaging.BitmapEncoder]::PngEncoderId }
                ".bmp"  { [Windows.Graphics.Imaging.BitmapEncoder]::BmpEncoderId }
                ".tif"  { [Windows.Graphics.Imaging.BitmapEncoder]::TiffEncoderId }
                ".tiff" { [Windows.Graphics.Imaging.BitmapEncoder]::TiffEncoderId }
                ".gif"  { [Windows.Graphics.Imaging.BitmapEncoder]::GifEncoderId }
                default { [Windows.Graphics.Imaging.BitmapEncoder]::JpegEncoderId }
            }

            $outDir = [System.IO.Path]::GetDirectoryName($dstPath)
            $outName = [System.IO.Path]::GetFileName($dstPath)
            $folder = & $awaitOp ([Windows.Storage.StorageFolder]::GetFolderFromPathAsync($outDir)) ([Windows.Storage.StorageFolder])
            $outFile = & $awaitOp ($folder.CreateFileAsync($outName, [Windows.Storage.CreationCollisionOption]::ReplaceExisting)) ([Windows.Storage.StorageFile])
            $outStream = & $awaitOp ($outFile.OpenAsync([Windows.Storage.FileAccessMode]::ReadWrite)) ([Windows.Storage.Streams.IRandomAccessStream])
            try {
                $encoder = & $awaitOp ([Windows.Graphics.Imaging.BitmapEncoder]::CreateAsync($encoderId, $outStream)) ([Windows.Graphics.Imaging.BitmapEncoder])
                $encoder.SetSoftwareBitmap($softBmp)
                $flushTask = $asTaskAction.Invoke($null, @($encoder.FlushAsync()))
                $flushTask.Wait()
            } finally {
                $outStream.Dispose()
            }
        } finally {
            $softBmp.Dispose()
        }
    } finally {
        $inStream.Dispose()
    }
    $inFile = $null; $folder = $null; $outFile = $null; $decoder = $null; $encoder = $null
    [System.GC]::Collect()
    [System.GC]::WaitForPendingFinalizers()
    return $true
}

$ffmpegPath = Find-Tool "ffmpeg.exe"
$magickPath = Find-Tool "magick.exe"

# Analizar el primer archivo (o mayoría) para detectar formato y recomendar sin bloquear
$firstInfo = Detect-RealFormat $inputPaths[0]

# Construir ventana principal
$form = New-Object System.Windows.Forms.Form
$form.Text = "Cambiar Formato de Archivos"
$form.Size = New-Object System.Drawing.Size(660, 505)
$form.MinimumSize = New-Object System.Drawing.Size(560, 440)
$form.StartPosition = "CenterScreen"
$form.Font = New-Object System.Drawing.Font("Segoe UI", 9.5)
$form.BackColor = [System.Drawing.Color]::FromArgb(248, 249, 250)

$lblHeader = New-Object System.Windows.Forms.Label
$lblHeader.Text = ("Archivos seleccionados: {0}" -f $inputPaths.Count)
$lblHeader.Font = New-Object System.Drawing.Font("Segoe UI", 11, [System.Drawing.FontStyle]::Bold)
$lblHeader.Location = New-Object System.Drawing.Point(16, 12)
$lblHeader.AutoSize = $true
$form.Controls.Add($lblHeader)

$lblDetected = New-Object System.Windows.Forms.Label
$recModeText = if ($firstInfo.RecommendedMode -eq "rename") { "Solo cambiar extensión" } else { "Convertir formato real" }
$lblDetected.Text = ("Detectado: {0}  •  Sugerencia: {1} ({2})" -f $firstInfo.Label, $firstInfo.RecommendedExt, $recModeText)
$lblDetected.ForeColor = [System.Drawing.Color]::FromArgb(0, 102, 184)
$lblDetected.Location = New-Object System.Drawing.Point(16, 38)
$lblDetected.AutoSize = $true
$form.Controls.Add($lblDetected)

$lblFormat = New-Object System.Windows.Forms.Label
$lblFormat.Text = "Nuevo formato:"
$lblFormat.Location = New-Object System.Drawing.Point(16, 70)
$lblFormat.AutoSize = $true
$form.Controls.Add($lblFormat)

$cmbFormat = New-Object System.Windows.Forms.ComboBox
$cmbFormat.Location = New-Object System.Drawing.Point(125, 67)
$cmbFormat.Size = New-Object System.Drawing.Size(140, 26)
$cmbFormat.DropDownStyle = [System.Windows.Forms.ComboBoxStyle]::DropDown
[void]$cmbFormat.Items.AddRange(@(".mp4", ".mov", ".webm", ".m4v", ".mkv", ".avi", ".gif", ".mp3", ".m4a", ".wav", ".ogg", ".opus", ".aac", ".flac", ".jpg", ".png", ".webp", ".heic", ".avif", ".pdf", ".srt", ".txt"))
$cmbFormat.Text = $firstInfo.RecommendedExt
$form.Controls.Add($cmbFormat)

$lblHint = New-Object System.Windows.Forms.Label
$lblHint.Text = "(Puedes elegir otro o escribir el que quieras)"
$lblHint.ForeColor = [System.Drawing.Color]::FromArgb(100, 100, 100)
$lblHint.Location = New-Object System.Drawing.Point(275, 71)
$lblHint.AutoSize = $true
$form.Controls.Add($lblHint)

$grpMode = New-Object System.Windows.Forms.GroupBox
$grpMode.Text = "Modo (preseleccionado según el archivo, puedes cambiarlo libremente)"
$grpMode.Location = New-Object System.Drawing.Point(16, 104)
$grpMode.Size = New-Object System.Drawing.Size(612, 78)
$grpMode.Anchor = [System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Right
$form.Controls.Add($grpMode)

$rbRename = New-Object System.Windows.Forms.RadioButton
$rbRename.Text = "Solo cambiar extensión (Instantáneo, sin recodificar — ideal para .991Z), .mov, etc.)"
$rbRename.Location = New-Object System.Drawing.Point(12, 22)
$rbRename.AutoSize = $true
$grpMode.Controls.Add($rbRename)

$rbConvert = New-Object System.Windows.Forms.RadioButton
$rbConvert.Text = "Convertir formato real (Video/Audio con FFmpeg, Imágenes ↔ PDF nativo)"
$rbConvert.Location = New-Object System.Drawing.Point(12, 48)
$rbConvert.AutoSize = $true
$grpMode.Controls.Add($rbConvert)

if ($firstInfo.RecommendedMode -eq "rename") {
    $rbRename.Checked = $true
} else {
    $rbConvert.Checked = $true
}

$chkKeepOriginal = New-Object System.Windows.Forms.CheckBox
$chkKeepOriginal.Text = "Conservar archivo original (crear una copia con el nuevo formato)"
$chkKeepOriginal.Location = New-Object System.Drawing.Point(16, 192)
$chkKeepOriginal.AutoSize = $true
$form.Controls.Add($chkKeepOriginal)

$lvPreview = New-Object System.Windows.Forms.ListView
$lvPreview.Location = New-Object System.Drawing.Point(16, 224)
$lvPreview.Size = New-Object System.Drawing.Size(612, 180)
$lvPreview.View = [System.Windows.Forms.View]::Details
$lvPreview.FullRowSelect = $true
$lvPreview.GridLines = $true
$lvPreview.Anchor = [System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Bottom -bor [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Right
[void]$lvPreview.Columns.Add("Archivo actual", 295)
[void]$lvPreview.Columns.Add("Resultado", 295)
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
$btnCancel.Location = New-Object System.Drawing.Point(418, 418)
$btnCancel.Anchor = [System.Windows.Forms.AnchorStyles]::Bottom -bor [System.Windows.Forms.AnchorStyles]::Right
$btnCancel.Add_Click({ $form.Close() })
$form.Controls.Add($btnCancel)

$btnApply = New-Object System.Windows.Forms.Button
$btnApply.Text = ("Aplicar ({0})" -f $inputPaths.Count)
$btnApply.Size = New-Object System.Drawing.Size(110, 32)
$btnApply.Location = New-Object System.Drawing.Point(526, 418)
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

    $btnApply.Enabled = $false
    $btnCancel.Enabled = $false
    $form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor

    $okCount = 0
    $errors = New-Object System.Collections.Generic.List[string]

    foreach ($src in $inputPaths) {
        try {
            $dir = [System.IO.Path]::GetDirectoryName($src)
            $base = [System.IO.Path]::GetFileNameWithoutExtension($src)
            if (-not $base) { $base = [System.IO.Path]::GetFileName($src) }
            $srcExt = [System.IO.Path]::GetExtension($src).ToLowerInvariant()
            $dst = Get-UniqueTargetPath $dir $base $targetExt $src

            if ($src -eq $dst) { $okCount++; continue }

            if ($rbRename.Checked) {
                if ($chkKeepOriginal.Checked) {
                    [System.IO.File]::Copy($src, $dst, $false)
                } else {
                    [System.IO.File]::Move($src, $dst)
                }
                $okCount++
                continue
            }

            # Modo conversión real: enrutamiento automático sin bloqueos
            $handled = $false

            # 1) PDF -> Imagen (.png / .jpg) nativo Windows 10/11
            if ($srcExt -eq ".pdf" -and $targetExt -in @(".png", ".jpg", ".jpeg")) {
                if (Convert-PdfToImagesNative $src $dir $base $targetExt) {
                    [System.GC]::Collect()
                    [System.GC]::WaitForPendingFinalizers()
                    if (-not $chkKeepOriginal.Checked) { Remove-Item -LiteralPath $src -Force }
                    $okCount++
                    $handled = $true
                }
            }
            # 2) Imagen -> PDF nativo (0 dependencias)
            elseif ($targetExt -eq ".pdf" -and $srcExt -in @(".jpg", ".jpeg", ".png", ".bmp", ".gif", ".tiff", ".tif", ".webp", ".avif", ".heic", ".heif")) {
                $pdfSrc = $src
                $tempHeicJpg = $null
                if ($srcExt -in @(".heic", ".heif")) {
                    $tempHeicJpg = [System.IO.Path]::ChangeExtension([System.IO.Path]::GetTempFileName(), ".jpg")
                    try {
                        $null = Convert-HeicNative $src $tempHeicJpg ".jpg"
                        $pdfSrc = $tempHeicJpg
                    } catch {
                        if ($magickPath) {
                            $p = Start-Process -FilePath $magickPath -ArgumentList @($src, $tempHeicJpg) -Wait -PassThru -WindowStyle Hidden
                            if ($p.ExitCode -eq 0) { $pdfSrc = $tempHeicJpg }
                        }
                    }
                }
                try {
                    if (Convert-ImageToPdfNative $pdfSrc $dst $ffmpegPath) {
                        if (-not $chkKeepOriginal.Checked) { Remove-Item -LiteralPath $src -Force }
                        $okCount++
                        $handled = $true
                    }
                } finally {
                    if ($tempHeicJpg -and (Test-Path -LiteralPath $tempHeicJpg)) { Remove-Item -LiteralPath $tempHeicJpg -Force -ErrorAction SilentlyContinue }
                }
            }
            # 3) HEIC/HEIF -> Imagen usando WinRT nativo de Windows 10/11 (o ImageMagick si está disponible)
            elseif ($srcExt -in @(".heic", ".heif") -and $targetExt -in @(".jpg", ".jpeg", ".png", ".bmp", ".gif", ".tif", ".tiff")) {
                $heicOk = $false
                try {
                    $heicOk = Convert-HeicNative $src $dst $targetExt
                } catch {
                    $heicOk = $false
                }
                if (-not $heicOk -and $magickPath) {
                    $psi = New-Object System.Diagnostics.ProcessStartInfo
                    $psi.FileName = $magickPath
                    $psi.Arguments = ('"{0}" "{1}"' -f $src, $dst)
                    $psi.UseShellExecute = $false
                    $psi.CreateNoWindow = $true
                    $proc = [System.Diagnostics.Process]::Start($psi)
                    $proc.WaitForExit()
                    if ($proc.ExitCode -eq 0 -and (Test-Path -LiteralPath $dst)) { $heicOk = $true }
                }
                if ($heicOk) {
                    if (-not $chkKeepOriginal.Checked) { Remove-Item -LiteralPath $src -Force }
                    $okCount++
                    $handled = $true
                } else {
                    $errors.Add(("{0}: Para convertir .heic en este Windows instala gratis 'Extensiones de imagen HEIF' desde Microsoft Store (o coloca magick.exe en bin\)." -f [System.IO.Path]::GetFileName($src)))
                    $handled = $true
                }
            }
            # 4) Imágenes avanzadas con ImageMagick si está disponible (.psd, .svg, RAW)
            elseif ($magickPath -and ($srcExt -in @(".psd", ".svg", ".cr2", ".nef", ".arw", ".dng", ".raw"))) {
                $psi = New-Object System.Diagnostics.ProcessStartInfo
                $psi.FileName = $magickPath
                $psi.Arguments = ('"{0}" "{1}"' -f $src, $dst)
                $psi.UseShellExecute = $false
                $psi.CreateNoWindow = $true
                $proc = [System.Diagnostics.Process]::Start($psi)
                $proc.WaitForExit()
                if ($proc.ExitCode -eq 0 -and (Test-Path -LiteralPath $dst)) {
                    if (-not $chkKeepOriginal.Checked) { Remove-Item -LiteralPath $src -Force }
                    $okCount++
                    $handled = $true
                } else {
                    $errors.Add(("{0}: ImageMagick devolvió código {1}" -f [System.IO.Path]::GetFileName($src), $proc.ExitCode))
                    $handled = $true
                }
            }

            # 4) Video / Audio / Imágenes estándar con FFmpeg
            if (-not $handled) {
                if (-not $ffmpegPath) {
                    $errors.Add(("{0}: FFmpeg no encontrado en bin\ffmpeg.exe (ejecuta instalar.bat)." -f [System.IO.Path]::GetFileName($src)))
                    continue
                }
                $psi = New-Object System.Diagnostics.ProcessStartInfo
                $psi.FileName = $ffmpegPath
                $psi.Arguments = ('-y -i "{0}" "{1}"' -f $src, $dst)
                $psi.UseShellExecute = $false
                $psi.CreateNoWindow = $true
                $psi.RedirectStandardError = $true
                $proc = [System.Diagnostics.Process]::Start($psi)
                $null = $proc.StandardError.ReadToEnd()
                $proc.WaitForExit()
                if ($proc.ExitCode -eq 0 -and (Test-Path -LiteralPath $dst)) {
                    if (-not $chkKeepOriginal.Checked) { Remove-Item -LiteralPath $src -Force }
                    $okCount++
                } else {
                    $errors.Add(("{0}: No se pudo convertir con FFmpeg (código {1})" -f [System.IO.Path]::GetFileName($src), $proc.ExitCode))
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
[System.GC]::Collect()
[System.GC]::WaitForPendingFinalizers()
