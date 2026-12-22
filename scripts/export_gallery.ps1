param([switch]$Install, [int[]]$KeepAtlas = @())
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$root = Split-Path $PSScriptRoot
$out = "$root/output/artwork"
$codec = [Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object MimeType -eq 'image/jpeg'
$options = [Drawing.Imaging.EncoderParameters]::new(1)
$options.Param[0] = [Drawing.Imaging.EncoderParameter]::new([Drawing.Imaging.Encoder]::Quality,[long]94)
foreach ($folder in 'backup','export') {
    [IO.Directory]::CreateDirectory("$out/$folder") | Out-Null
}
$files = Get-ChildItem "$out/masters/*.png" | Sort-Object Name
$targets = @{}
foreach ($file in $files) {
    $name = $file.BaseName
    $cols = 1
    $rows = 1
    $size = 960
    if ($name -match '^atlas([0-9])$') {
        $start = 10 * [int]$Matches[1] + 1
        $cols = 5
        $rows = 2
        $size = 384
    } elseif ($name -eq 'gibi') {
        $start = 3
        $cols = 3
        $size = 384
    } elseif ($name -eq 'leyla') {
        $start = 6
        $cols = 2
        $rows = 2
        $size = 384
    } elseif ($name -notmatch '^cat_[a-z_]+$') { throw $name }
    $img = [Drawing.Image]::FromFile($file.FullName)
    try {
        $w = $img.Width / $cols
        $h = $img.Height / $rows
        if ([Math]::Abs($w / $h - 1) -gt 0.06) { throw "Check framing $name $w $h" }
        $side = [Math]::Min($w,$h)
        if ($cols -gt 1) { $side *= 0.968 }
        for ($i=0; $i -lt $cols*$rows; $i++) {
            $id = $name
            $folder = 'covers'
            if ($cols -gt 1) {
                $id = 'av_{0:d3}' -f ($start+$i)
                $folder = 'avatars'
            }
            $target = "$root/assets/images/$folder/$id.jpg"
            if (!(Test-Path $target)) { throw $target }
            if ($name -eq 'atlas0' -and $i -in 2..4 -and (Test-Path "$out/masters/gibi.png")) { continue }
            if ($name -eq 'atlas0' -and $i -in 5..8 -and (Test-Path "$out/masters/leyla.png")) { continue }
            $targets.Add($id,$target)
            $bmp = [Drawing.Bitmap]::new($size,$size)
            $g = [Drawing.Graphics]::FromImage($bmp)
            try {
                $x = ($i % $cols + 0.5)*$w - $side/2
                $y = ([Math]::Floor($i / $cols)+0.5)*$h - $side/2
                $g.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
                $g.DrawImage($img,[Drawing.Rectangle]::new(0,0,$size,$size),[single]$x,[single]$y,[single]$side,[single]$side,[Drawing.GraphicsUnit]::Pixel)
                $bmp.Save("$out/export/$id.jpg",$codec,$options)
            } finally { $g.Dispose(); $bmp.Dispose() }
        }
    } finally { $img.Dispose() }
}
$options.Dispose()
foreach ($group in 'cat','av') {
    $names = @($targets.Keys | Where-Object { $_.StartsWith($group) } | Sort-Object)
    if (!$names.Count) { continue }
    $n = 10
    $px = 108
    if ($group -eq 'cat') { $n = 3; $px = 210 }
    $sheet = [Drawing.Bitmap]::new($n*$px,([Math]::Ceiling($names.Count/$n)*$px))
    $g = [Drawing.Graphics]::FromImage($sheet)
    try {
        $g.Clear([Drawing.Color]::Black)
        $g.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        for ($i=0;$i -lt $names.Count;$i++) {
            $img = [Drawing.Image]::FromFile("$out/export/$($names[$i]).jpg")
            try {
                $g.DrawImage($img,[Drawing.Rectangle]::new(($i%$n)*$px,([Math]::Floor($i/$n)*$px),($px-2),($px-2)))
            } finally { $img.Dispose() }
        }
        $sheet.Save("$out/$group.png",[Drawing.Imaging.ImageFormat]::Png)
    } finally { $g.Dispose(); $sheet.Dispose() }
}
if ($Install) {
    foreach ($atlas in $KeepAtlas) {
        if ($atlas -lt 0 -or $atlas -gt 9) { throw $atlas }
        foreach ($slot in 1..10) {
            $id = 'av_{0:d3}' -f ($atlas*10+$slot)
            if ($targets.ContainsKey($id)) { throw "Conflicting atlas $atlas" }
            Copy-Item -LiteralPath "$root/assets/images/avatars/$id.jpg" -Destination "$out/export/$id.jpg"
        }
    }
    if (($targets.Count + 10*$KeepAtlas.Count) -ne 109) { throw 'Incomplete set' }
    foreach ($id in $targets.Keys) {
        $backup = "$out/backup/$id.jpg"
        if (!(Test-Path $backup)) { Copy-Item -LiteralPath $targets[$id] -Destination $backup }
        Copy-Item -LiteralPath "$out/export/$id.jpg" -Destination $targets[$id]
    }
}
Write-Output $targets.Count
