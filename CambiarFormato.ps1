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

    if ($ascii.StartsWith("%PDF-")) {
        return @{ Kind = "pdf"; Label = "Documento PDF"; RecommendedExt = ".png"; RecommendedMode = "convert" }
    }
    if ($readCount -ge 3 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xD8 -and $bytes[2] -eq 0xFF) {
        $recExt = if ($ext -in @(".jpg", ".jpeg", ".jpe", ".jfif")) { ".pdf" } else { ".jpg" }
        $recMode = if ($ext -in @(".jpg", ".jpeg", ".jpe", ".jfif")) { "convert" } else { "rename" }
        return @{ Kind = "image"; Label = "Imagen JPEG"; RecommendedExt = $recExt; RecommendedMode = $recMode }
    }
    if ($readCount -ge 4 -and $bytes[0] -eq 0x89 -and $bytes[1] -eq 0x50 -and $bytes[2] -eq 0x4E -and $bytes[3] -eq 0x47) {
        $recExt = if ($ext -eq ".png") { ".pdf" } else { ".png" }
        $recMode = if ($ext -eq ".png") { "convert" } else { "rename" }
        return @{ Kind = "image"; Label = "Imagen PNG"; RecommendedExt = $recExt; RecommendedMode = $recMode }
    }
    if ($ascii.StartsWith("GIF8")) {
        return @{ Kind = "image"; Label = "Imagen GIF"; RecommendedExt = ".mp4"; RecommendedMode = "convert" }
    }
    if ($readCount -ge 12 -and $ascii.StartsWith("RIFF")) {
        $sub = [System.Text.Encoding]::ASCII.GetString($bytes, 8, 4)
        if ($sub -eq "WEBP") { return @{ Kind = "image"; Label = "Imagen WebP"; RecommendedExt = ".png"; RecommendedMode = "convert" } }
        if ($sub -eq "WAVE") { return @{ Kind = "audio"; Label = "Audio WAV"; RecommendedExt = ".mp3"; RecommendedMode = "convert" } }
        if ($sub -eq "AVI ") { return @{ Kind = "video"; Label = "Video AVI"; RecommendedExt = ".mp4"; RecommendedMode = "convert" } }
    }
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
    if ($readCount -ge 4 -and $bytes[0] -eq 0x1A -and $bytes[1] -eq 0x45 -and $bytes[2] -eq 0xDF -and $bytes[3] -eq 0xA3) {
        return @{ Kind = "video"; Label = "Video WebM/MKV"; RecommendedExt = ".mp4"; RecommendedMode = "convert" }
    }
    if ($ascii.StartsWith("ID3") -or ($readCount -ge 2 -and $bytes[0] -eq 0xFF -and ($bytes[1] -band 0xE0) -eq 0xE0)) {
        return @{ Kind = "audio"; Label = "Audio MP3"; RecommendedExt = ".wav"; RecommendedMode = "convert" }
    }
    if ($ascii.StartsWith("fLaC") -or $ascii.StartsWith("OggS")) {
        return @{ Kind = "audio"; Label = "Audio OGG/FLAC"; RecommendedExt = ".mp3"; RecommendedMode = "convert" }
    }
    if ($ext -in @(".docx", ".xlsx", ".pptx", ".doc", ".xls", ".ppt")) {
        return @{ Kind = "office"; Label = "Documento Office"; RecommendedExt = ".pdf"; RecommendedMode = "convert" }
    }

    $extLabel = if ($ext) { $ext } else { "sin extensión" }
    return @{ Kind = "other"; Label = ("Archivo ({0})" -f $extLabel); RecommendedExt = ".mp4"; RecommendedMode = "rename" }
}

function Apply-DrawingRotation($img, [string]$rotateMode) {
    switch ($rotateMode) {
        "90d"  { $img.RotateFlip([System.Drawing.RotateFlipType]::Rotate90FlipNone) }
        "90i"  { $img.RotateFlip([System.Drawing.RotateFlipType]::Rotate270FlipNone) }
        "180"  { $img.RotateFlip([System.Drawing.RotateFlipType]::Rotate180FlipNone) }
        "fliph"{ $img.RotateFlip([System.Drawing.RotateFlipType]::RotateNoneFlipX) }
        "flipv"{ $img.RotateFlip([System.Drawing.RotateFlipType]::RotateNoneFlipY) }
    }
}

function Get-JpegBytesFromImage([string]$srcImage, [string]$ffmpegPath, [string]$rotateMode, [bool]$compress) {
    $ext = [System.IO.Path]::GetExtension($srcImage).ToLowerInvariant()
    $tempConv = $null
    try {
        $loadPath = $srcImage
        if ($ext -in @(".webp", ".avif") -and $ffmpegPath) {
            $tempConv = [System.IO.Path]::ChangeExtension([System.IO.Path]::GetTempFileName(), ".png")
            $p = Start-Process -FilePath $ffmpegPath -ArgumentList @("-y", "-i", $srcImage, $tempConv) -Wait -PassThru -WindowStyle Hidden
            if ($p.ExitCode -eq 0 -and (Test-Path -LiteralPath $tempConv)) { $loadPath = $tempConv }
        } elseif ($ext -in @(".heic", ".heif")) {
            $tempConv = [System.IO.Path]::ChangeExtension([System.IO.Path]::GetTempFileName(), ".jpg")
            $null = Convert-HeicNative $srcImage $tempConv ".jpg"
            $loadPath = $tempConv
        }

        $img = [System.Drawing.Image]::FromFile($loadPath)
        try {
            Apply-DrawingRotation $img $rotateMode
            $w = $img.Width; $h = $img.Height
            $flat = New-Object System.Drawing.Bitmap($w, $h, [System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
            try {
                $g = [System.Drawing.Graphics]::FromImage($flat)
                try {
                    $g.Clear([System.Drawing.Color]::White)
                    $g.DrawImage($img, 0, 0, $w, $h)
                } finally { $g.Dispose() }
                $ms = New-Object System.IO.MemoryStream
                try {
                    if ($compress) {
                        $jpegCodec = [System.Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq "image/jpeg" } | Select-Object -First 1
                        $encParams = New-Object System.Drawing.Imaging.EncoderParameters(1)
                        $encParams.Param[0] = New-Object System.Drawing.Imaging.EncoderParameter([System.Drawing.Imaging.Encoder]::Quality, [long]72)
                        $flat.Save($ms, $jpegCodec, $encParams)
                    } else {
                        $flat.Save($ms, [System.Drawing.Imaging.ImageFormat]::Jpeg)
                    }
                    return @{ Bytes = $ms.ToArray(); Width = $w; Height = $h }
                } finally { $ms.Dispose() }
            } finally { $flat.Dispose() }
        } finally { $img.Dispose() }
    } finally {
        if ($tempConv -and (Test-Path -LiteralPath $tempConv)) { Remove-Item -LiteralPath $tempConv -Force -ErrorAction SilentlyContinue }
    }
}

function Convert-ImagesToPdfNative([string[]]$srcImages, [string]$dstPdf, [string]$ffmpegPath, [string]$rotateMode, [bool]$compress) {
    $enc = [System.Text.Encoding]::ASCII
    $out = New-Object System.IO.MemoryStream
    $offsets = New-Object System.Collections.Generic.List[long]
    $writeStr = { param($s) $b = $enc.GetBytes($s); $out.Write($b, 0, $b.Length) }

    $pagesData = New-Object System.Collections.Generic.List[hashtable]
    foreach ($imgPath in $srcImages) {
        $pagesData.Add((Get-JpegBytesFromImage $imgPath $ffmpegPath $rotateMode $compress))
    }

    $count = $pagesData.Count
    & $writeStr "%PDF-1.4`n"

    # Obj 1: Catalog, Obj 2: Pages
    $offsets.Add($out.Position)
    & $writeStr "1 0 obj`n<< /Type /Catalog /Pages 2 0 R >>`nendobj`n"

    $kidsRefs = (0..($count - 1) | ForEach-Object { "{0} 0 R" -f (3 + ($_ * 3)) }) -join " "
    $offsets.Add($out.Position)
    & $writeStr ("2 0 obj`n<< /Type /Pages /Kids [{0}] /Count {1} >>`nendobj`n" -f $kidsRefs, $count)

    for ($i = 0; $i -lt $count; $i++) {
        $pd = $pagesData[$i]
        $pageObjId = 3 + ($i * 3)
        $imgObjId = $pageObjId + 1
        $contentObjId = $pageObjId + 2
        $w = $pd.Width; $h = $pd.Height

        $offsets.Add($out.Position)
        & $writeStr ("{0} 0 obj`n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 {1} {2}] /Resources << /XObject << /Im0 {3} 0 R >> >> /Contents {4} 0 R >>`nendobj`n" -f $pageObjId, $w, $h, $imgObjId, $contentObjId)

        $offsets.Add($out.Position)
        & $writeStr ("{0} 0 obj`n<< /Type /XObject /Subtype /Image /Width {1} /Height {2} /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length {3} >>`nstream`n" -f $imgObjId, $w, $h, $pd.Bytes.Length)
        $out.Write($pd.Bytes, 0, $pd.Bytes.Length)
        & $writeStr "`nendstream`nendobj`n"

        $contentStream = ("q {0} 0 0 {1} 0 0 cm /Im0 Do Q" -f $w, $h)
        $offsets.Add($out.Position)
        & $writeStr ("{0} 0 obj`n<< /Length {1} >>`nstream`n{2}`nendstream`nendobj`n" -f $contentObjId, $contentStream.Length, $contentStream)
    }

    $totalObjs = 1 + $offsets.Count
    $xrefPos = $out.Position
    & $writeStr ("xref`n0 {0}`n0000000000 65535 f `n" -f $totalObjs)
    foreach ($off in $offsets) {
        & $writeStr ("{0:D10} 00000 n `n" -f $off)
    }
    & $writeStr ("trailer`n<< /Size {0} /Root 1 0 R >>`nstartxref`n{1}`n%%EOF" -f $totalObjs, $xrefPos)

    [System.IO.File]::WriteAllBytes($dstPdf, $out.ToArray())
    $out.Dispose()
    return $true
}

function Convert-PdfToImagesNative([string]$srcPdf, [string]$dir, [string]$base, [string]$targetExt, [string]$rotateMode) {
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

    $imgFormat = if ($targetExt -in @(".jpg", ".jpeg", ".jpe")) { [System.Drawing.Imaging.ImageFormat]::Jpeg } else { [System.Drawing.Imaging.ImageFormat]::Png }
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
                Apply-DrawingRotation $bmp $rotateMode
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
$firstInfo = Detect-RealFormat $inputPaths[0]

# Construir ventana principal
$form = New-Object System.Windows.Forms.Form
$form.Text = "Cambiar Formato de Archivos"
$form.Size = New-Object System.Drawing.Size(680, 585)
$form.MinimumSize = New-Object System.Drawing.Size(580, 500)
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
[void]$cmbFormat.Items.AddRange(@(".mp4", ".mov", ".webm", ".m4v", ".mkv", ".avi", ".ts", ".gif", ".mp3", ".m4a", ".wav", ".ogg", ".opus", ".aac", ".flac", ".jpg", ".jpeg", ".jpe", ".png", ".webp", ".heic", ".avif", ".tiff", ".bmp", ".ico", ".svg", ".pdf", ".srt", ".vtt", ".txt", ".csv", ".json", ".zip"))
$cmbFormat.Text = $firstInfo.RecommendedExt
$form.Controls.Add($cmbFormat)

$lblRotate = New-Object System.Windows.Forms.Label
$lblRotate.Text = "Rotar / Voltear:"
$lblRotate.Location = New-Object System.Drawing.Point(285, 70)
$lblRotate.AutoSize = $true
$form.Controls.Add($lblRotate)

$cmbRotate = New-Object System.Windows.Forms.ComboBox
$cmbRotate.Location = New-Object System.Drawing.Point(390, 67)
$cmbRotate.Size = New-Object System.Drawing.Size(220, 26)
$cmbRotate.DropDownStyle = [System.Windows.Forms.ComboBoxStyle]::DropDownList
[void]$cmbRotate.Items.AddRange(@("Sin rotación", "Rotar 90° derecha", "Rotar 90° izquierda", "Rotar 180°", "Voltear horizontal (espejo)", "Voltear vertical"))
$cmbRotate.SelectedIndex = 0
$form.Controls.Add($cmbRotate)

$grpMode = New-Object System.Windows.Forms.GroupBox
$grpMode.Text = "Modo (preseleccionado según el archivo, puedes cambiarlo libremente)"
$grpMode.Location = New-Object System.Drawing.Point(16, 104)
$grpMode.Size = New-Object System.Drawing.Size(632, 78)
$grpMode.Anchor = [System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Right
$form.Controls.Add($grpMode)

$rbRename = New-Object System.Windows.Forms.RadioButton
$rbRename.Text = "Solo cambiar extensión (Instantáneo, sin recodificar — ideal para .991Z), .mov, etc.)"
$rbRename.Location = New-Object System.Drawing.Point(12, 22)
$rbRename.AutoSize = $true
$grpMode.Controls.Add($rbRename)

$rbConvert = New-Object System.Windows.Forms.RadioButton
$rbConvert.Text = "Convertir formato real (Video/Audio/Miniatura con FFmpeg, Imágenes ↔ PDF / HEIC nativo)"
$rbConvert.Location = New-Object System.Drawing.Point(12, 48)
$rbConvert.AutoSize = $true
$grpMode.Controls.Add($rbConvert)

if ($firstInfo.RecommendedMode -eq "rename") { $rbRename.Checked = $true } else { $rbConvert.Checked = $true }

$chkKeepOriginal = New-Object System.Windows.Forms.CheckBox
$chkKeepOriginal.Text = "Conservar archivo original"
$chkKeepOriginal.Location = New-Object System.Drawing.Point(16, 192)
$chkKeepOriginal.AutoSize = $true
$form.Controls.Add($chkKeepOriginal)

$chkCompress = New-Object System.Windows.Forms.CheckBox
$chkCompress.Text = "Comprimir (ideal para WhatsApp / Web)"
$chkCompress.Location = New-Object System.Drawing.Point(210, 192)
$chkCompress.AutoSize = $true
$form.Controls.Add($chkCompress)

$chkMergePdf = New-Object System.Windows.Forms.CheckBox
$chkMergePdf.Text = "Unir imágenes en 1 solo PDF"
$chkMergePdf.Location = New-Object System.Drawing.Point(475, 192)
$chkMergePdf.AutoSize = $true
$chkMergePdf.Checked = ($inputPaths.Count -gt 1 -and $firstInfo.Kind -eq "image" -and $firstInfo.RecommendedExt -eq ".pdf")
$form.Controls.Add($chkMergePdf)

# Si elige rotar, comprimir, unir PDF o destino .pdf desde imagen, activar modo conversión automáticamente
$cmbRotate.Add_SelectedIndexChanged({
    if ($cmbRotate.SelectedIndex -gt 0) { $rbConvert.Checked = $true }
})
$chkCompress.Add_CheckedChanged({
    if ($chkCompress.Checked) { $rbConvert.Checked = $true }
})
$script:userToggledMerge = $false
$chkMergePdf.Add_Click({ $script:userToggledMerge = $true })
$chkMergePdf.Add_CheckedChanged({
    if ($chkMergePdf.Checked) {
        $rbConvert.Checked = $true
        if ((Normalize-Extension $cmbFormat.Text) -ne ".pdf") {
            $cmbFormat.Text = ".pdf"
        }
    }
})

$lvPreview = New-Object System.Windows.Forms.ListView
$lvPreview.Location = New-Object System.Drawing.Point(16, 224)
$lvPreview.Size = New-Object System.Drawing.Size(632, 255)
$lvPreview.View = [System.Windows.Forms.View]::Details
$lvPreview.FullRowSelect = $true
$lvPreview.GridLines = $true
$lvPreview.Anchor = [System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Bottom -bor [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Right
[void]$lvPreview.Columns.Add("Archivo actual", 305)
[void]$lvPreview.Columns.Add("Resultado", 305)
$form.Controls.Add($lvPreview)

function Update-Preview {
    $targetExt = Normalize-Extension $cmbFormat.Text
    if ($targetExt -eq ".pdf" -and $firstInfo.Kind -eq "image") {
        $rbConvert.Checked = $true
        if ($inputPaths.Count -gt 1 -and -not $script:userToggledMerge) {
            $chkMergePdf.Checked = $true
        }
    }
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
$btnCancel.Location = New-Object System.Drawing.Point(438, 496)
$btnCancel.Anchor = [System.Windows.Forms.AnchorStyles]::Bottom -bor [System.Windows.Forms.AnchorStyles]::Right
$btnCancel.Add_Click({ $form.Close() })
$form.Controls.Add($btnCancel)

$btnApply = New-Object System.Windows.Forms.Button
$btnApply.Text = ("Aplicar ({0})" -f $inputPaths.Count)
$btnApply.Size = New-Object System.Drawing.Size(110, 32)
$btnApply.Location = New-Object System.Drawing.Point(546, 496)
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

    $rotateCode = switch ($cmbRotate.SelectedIndex) {
        1 { "90d" }
        2 { "90i" }
        3 { "180" }
        4 { "fliph" }
        5 { "flipv" }
        default { "none" }
    }
    $compress = $chkCompress.Checked

    $btnApply.Enabled = $false
    $btnCancel.Enabled = $false
    $form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor

    $okCount = 0
    $errors = New-Object System.Collections.Generic.List[string]
    $imgExts = @(".jpg", ".jpeg", ".jpe", ".jfif", ".png", ".bmp", ".gif", ".tiff", ".tif", ".webp", ".avif", ".heic", ".heif")
    $videoExts = @(".mp4", ".mov", ".mkv", ".webm", ".avi", ".m4v", ".ts", ".flv", ".wmv", ".3gp")

    # Caso especial: Unir múltiples imágenes en 1 solo PDF (aunque el usuario haya dejado "Solo cambiar extensión" por descuido)
    if ($targetExt -eq ".pdf" -and $chkMergePdf.Checked -and $inputPaths.Count -gt 1) {
        $imagesToMerge = $inputPaths | Where-Object { ([System.IO.Path]::GetExtension($_).ToLowerInvariant()) -in $imgExts }
        if ($imagesToMerge.Count -gt 0) {
            try {
                $firstDir = [System.IO.Path]::GetDirectoryName($imagesToMerge[0])
                $dstMerged = Get-UniqueTargetPath $firstDir "Imagenes_Unidas" ".pdf" $imagesToMerge[0]
                if (Convert-ImagesToPdfNative $imagesToMerge $dstMerged $ffmpegPath $rotateCode $compress) {
                    if (-not $chkKeepOriginal.Checked) {
                        foreach ($im in $imagesToMerge) { Remove-Item -LiteralPath $im -Force }
                    }
                    $okCount += $imagesToMerge.Count
                }
            } catch {
                $errors.Add(("Unir PDF: {0}" -f $_.Exception.Message))
            }
            $inputPaths = $inputPaths | Where-Object { $_ -notin $imagesToMerge }
        }
    }

    foreach ($src in $inputPaths) {
        try {
            $dir = [System.IO.Path]::GetDirectoryName($src)
            $base = [System.IO.Path]::GetFileNameWithoutExtension($src)
            if (-not $base) { $base = [System.IO.Path]::GetFileName($src) }
            $srcExt = [System.IO.Path]::GetExtension($src).ToLowerInvariant()
            $dst = Get-UniqueTargetPath $dir $base $targetExt $src

            $mustConvertPdf = ($targetExt -eq ".pdf" -and $srcExt -in $imgExts)
            if ($rbRename.Checked -and -not $mustConvertPdf) {
                if ($src -eq $dst) { $okCount++; continue }
                if ($chkKeepOriginal.Checked) {
                    [System.IO.File]::Copy($src, $dst, $false)
                } else {
                    [System.IO.File]::Move($src, $dst)
                }
                $okCount++
                continue
            }

            $handled = $false

            # 1) PDF -> Imagen (.png / .jpg / .jpe) nativo Windows 10/11
            if ($srcExt -eq ".pdf" -and $targetExt -in @(".png", ".jpg", ".jpeg", ".jpe")) {
                if (Convert-PdfToImagesNative $src $dir $base $targetExt $rotateCode) {
                    [System.GC]::Collect()
                    [System.GC]::WaitForPendingFinalizers()
                    if (-not $chkKeepOriginal.Checked) { Remove-Item -LiteralPath $src -Force }
                    $okCount++
                    $handled = $true
                }
            }
            # 2) Imagen individual -> PDF nativo
            elseif ($targetExt -eq ".pdf" -and $srcExt -in $imgExts) {
                if (Convert-ImagesToPdfNative @($src) $dst $ffmpegPath $rotateCode $compress) {
                    if (-not $chkKeepOriginal.Checked) { Remove-Item -LiteralPath $src -Force }
                    $okCount++
                    $handled = $true
                }
            }
            # 3) HEIC/HEIF -> Imagen usando WinRT nativo
            elseif ($srcExt -in @(".heic", ".heif") -and $targetExt -in @(".jpg", ".jpeg", ".jpe", ".png", ".bmp", ".gif", ".tif", ".tiff")) {
                $heicOk = $false
                try {
                    $heicOk = Convert-HeicNative $src $dst $targetExt
                } catch { $heicOk = $false }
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
            # 4) Imágenes avanzadas con ImageMagick si está disponible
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

            # 5) FFmpeg (Video, Audio, Video->Miniatura, Rotar, Comprimir)
            if (-not $handled) {
                if (-not $ffmpegPath) {
                    $errors.Add(("{0}: FFmpeg no encontrado en bin\ffmpeg.exe (ejecuta instalar.bat)." -f [System.IO.Path]::GetFileName($src)))
                    continue
                }

                $vfParts = New-Object System.Collections.Generic.List[string]
                switch ($rotateCode) {
                    "90d"   { $vfParts.Add("transpose=1") }
                    "90i"   { $vfParts.Add("transpose=2") }
                    "180"   { $vfParts.Add("transpose=2,transpose=2") }
                    "fliph" { $vfParts.Add("hflip") }
                    "flipv" { $vfParts.Add("vflip") }
                }

                $extraArgs = ""
                $isVideoToStaticImg = ($srcExt -in $videoExts) -and ($targetExt -in @(".jpg", ".jpeg", ".jpe", ".png", ".webp", ".bmp", ".tif", ".tiff"))

                if ($isVideoToStaticImg) {
                    $extraArgs = "-frames:v 1"
                    if ($targetExt -eq ".jpe") { $extraArgs += " -f image2 -c:v mjpeg" }
                } elseif ($compress) {
                    if ($targetExt -in $videoExts) {
                        $vfParts.Add("scale='min(1280,iw)':-2")
                        $extraArgs = "-c:v libx264 -crf 28 -preset veryfast -c:a aac -b:a 128k"
                    } elseif ($targetExt -in @(".jpg", ".jpeg", ".jpe", ".webp")) {
                        $extraArgs = "-q:v 6"
                        if ($targetExt -eq ".jpe") { $extraArgs += " -f image2 -c:v mjpeg" }
                    }
                } elseif ($targetExt -eq ".jpe") {
                    $extraArgs = "-f image2 -c:v mjpeg"
                }

                $vfArg = if ($vfParts.Count -gt 0) { ('-vf "{0}"' -f ($vfParts -join ",")) } else { "" }
                $ffArgs = ('-y -i "{0}" {1} {2} "{3}"' -f $src, $vfArg, $extraArgs, $dst).Trim()

                $psi = New-Object System.Diagnostics.ProcessStartInfo
                $psi.FileName = $ffmpegPath
                $psi.Arguments = $ffArgs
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
