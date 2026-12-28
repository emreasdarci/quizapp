$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$root = Split-Path -Parent $PSScriptRoot
$outRoot = Join-Path $root 'store\app-store'
$ipDynTrDir = Join-Path $outRoot 'iphone-dynamic-island-tr'
$ipDynEnDir = Join-Path $outRoot 'iphone-dynamic-island-en'
$ipTrDir = Join-Path $outRoot 'iphone-6.9-tr'
$ipEnDir = Join-Path $outRoot 'iphone-6.9-en'
$ip65TrDir = Join-Path $outRoot 'iphone-6.5-tr'
$ip65EnDir = Join-Path $outRoot 'iphone-6.5-en'
$pdTrDir = Join-Path $outRoot 'ipad-13-tr'
$pdEnDir = Join-Path $outRoot 'ipad-13-en'
$pd12TrDir = Join-Path $outRoot 'ipad-12.9-tr'
$pd12EnDir = Join-Path $outRoot 'ipad-12.9-en'
New-Item -ItemType Directory -Force -Path $outRoot, $ipDynTrDir, $ipDynEnDir, $ipTrDir, $ipEnDir, $ip65TrDir, $ip65EnDir, $pdTrDir, $pdEnDir, $pd12TrDir, $pd12EnDir | Out-Null

$pfc = New-Object System.Drawing.Text.PrivateFontCollection
$pfc.AddFontFile((Join-Path $root 'assets\fonts\dmsans-DMSans.ttf'))
$dmFamily = $pfc.Families[0]

function U([string]$s) { return [regex]::Unescape($s) }

function New-RoundedPath([float]$x, [float]$y, [float]$w, [float]$h, [float]$r) {
  $path = New-Object System.Drawing.Drawing2D.GraphicsPath
  $d = $r * 2
  $path.AddArc($x, $y, $d, $d, 180, 90)
  $path.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
  $path.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90)
  $path.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
  $path.CloseFigure()
  return $path
}

$whiteBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 246, 245, 251))
$goldBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 255, 202, 98))
$mutedBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 198, 196, 220))

# Official Apple App Store dimensions:
# - iPhone 6.9": 1320 x 2868 px (opaque 24-bit RGB PNG)
# - iPad 13":    2064 x 2752 px (opaque 24-bit RGB PNG)
function New-AppStoreShot([string]$srcImg, [string]$dstImg, [string]$badge, [string]$title, [string]$sub, [int]$width, [int]$height) {
  $scale = $height / 1920.0
  $bmp = New-Object System.Drawing.Bitmap($width, $height, [System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
  $gr = [System.Drawing.Graphics]::FromImage($bmp)
  $gr.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
  $gr.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
  $gr.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit

  $rect = New-Object System.Drawing.Rectangle(0, 0, $width, $height)
  $grad = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
    $rect,
    [System.Drawing.Color]::FromArgb(255, 26, 19, 52),
    [System.Drawing.Color]::FromArgb(255, 14, 14, 24),
    90.0
  )
  $gr.FillRectangle($grad, $rect)

  $sp = New-Object System.Drawing.Drawing2D.GraphicsPath
  $glowW = [int]($width * 0.85)
  $glowH = [int](580 * $scale)
  $sp.AddEllipse([int](($width - $glowW) / 2), [int](-120 * $scale), $glowW, $glowH)
  $spb = New-Object System.Drawing.Drawing2D.PathGradientBrush($sp)
  $spb.CenterColor = [System.Drawing.Color]::FromArgb(120, 103, 67, 223)
  $spb.SurroundColors = @([System.Drawing.Color]::FromArgb(0, 16, 16, 28))
  $gr.FillPath($spb, $sp)

  $sfCenter = New-Object System.Drawing.StringFormat
  $sfCenter.Alignment = [System.Drawing.StringAlignment]::Center

  $tScale = [math]::Min($width / 1080.0, $scale)
  $fb = New-Object System.Drawing.Font($dmFamily, [float](24 * $tScale), [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
  $ft = New-Object System.Drawing.Font($dmFamily, [float](54 * $tScale), [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
  $fs = New-Object System.Drawing.Font($dmFamily, [float](29 * $tScale), [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)

  $textPad = [int](64 * $tScale)
  $subPad = [int](84 * $tScale)
  $gr.DrawString($badge, $fb, $goldBrush, ($width / 2), [float](76 * $scale), $sfCenter)
  $gr.DrawString($title, $ft, $whiteBrush, (New-Object System.Drawing.RectangleF($textPad, [float](124 * $scale), ($width - 2 * $textPad), [float](144 * $scale))), $sfCenter)
  $gr.DrawString($sub, $fs, $mutedBrush, (New-Object System.Drawing.RectangleF($subPad, [float](258 * $scale), ($width - 2 * $subPad), [float](96 * $scale))), $sfCenter)

  # Preserve source 390:844 phone screen aspect ratio cleanly inside safe area
  $sh = [int](1430 * $scale)
  $sw = [int]($sh * (390.0 / 844.0))
  if ($sw -gt ($width - 140)) {
    $sw = $width - 140
    $sh = [int]($sw * (844.0 / 390.0))
  }
  $sx = [int](($width - $sw) / 2)
  $sy = [int](396 * $scale)

  $bezelPad = [int](18 * $scale)
  $bezel = New-RoundedPath ($sx - $bezelPad) ($sy - $bezelPad) ($sw + 2 * $bezelPad) ($sh + 2 * $bezelPad) ([float](56 * $scale))
  $bezelFill = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 38, 38, 62))
  $bezelPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(165, 173, 155, 255), [float](3 * $scale))
  $gr.FillPath($bezelFill, $bezel)
  $gr.DrawPath($bezelPen, $bezel)

  $shot = [System.Drawing.Image]::FromFile($srcImg)
  $clip = New-RoundedPath $sx $sy $sw $sh ([float](44 * $scale))
  $gr.SetClip($clip)
  $gr.DrawImage($shot, $sx, $sy, $sw, $sh)
  $gr.ResetClip()
  $shot.Dispose()

  $bmp.Save($dstImg, [System.Drawing.Imaging.ImageFormat]::Png)
  $gr.Dispose(); $bmp.Dispose()
}

$trSpecs = @(
  @{src=(Join-Path $root 'output\new-discover.png'); file='01-kesfet.png'; badge=(U "QUIZAPP \u2022 KE\u015EFET"); title=(U "476+ Dizi, Film ve \u00C7izgi Film"); sub=(U "Favori 4 yap\u0131m\u0131n\u0131 vitrine sabitle, hemen tura ba\u015Fla")},
  @{src=(Join-Path $root 'output\new-quiz.png'); file='02-yarisma.png'; badge=(U "SAHNE & REPL\u0130K"); title=(U "15 Saniyede \u0130pucunu Yakala"); sub=(U "50/50, \u00C7ift \u015Eans, Pas Ge\u00E7 ve \u0130statistik jokerleriyle yar\u0131\u015F")},
  @{src=(Join-Path $root 'output\duel.png'); file='03-canli-oda.png'; badge=(U "CANLI \u00C7OK OYUNCULU"); title=(U "1v1 D\u00FCello & 12 Ki\u015Filik Odalar"); sub=(U "6 haneli oda kodunu payla\u015F, arkada\u015Flar\u0131nla e\u015Fzamanl\u0131 yar\u0131\u015F")},
  @{src=(Join-Path $root 'output\rank.png'); file='04-liderlik.png'; badge=(U "S\u0130NEMA L\u0130GLER\u0130"); title=(U "Fig\u00FCran'dan Y\u00F6netmen'e Y\u00FCksel"); sub=(U "Haftal\u0131k ve genel liderlik tablosunda zirveye \u00E7\u0131k")},
  @{src=(Join-Path $root 'output\new-welcome.png'); file='05-cevrimdisi.png'; badge=(U "\u00C7EVR\u0130MDI\u015EI & \u00D6D\u00DCLL\u00DC JETON"); title=(U "Hesaps\u0131z \u00C7evrimd\u0131\u015F\u0131 Oyna"); sub=(U "Zorunlu reklam yok \u2022 \u0130ste\u011Fe ba\u011Fl\u0131 \u00F6d\u00FCll\u00FC jeton kazan")}
)

$enSpecs = @(
  @{src=(Join-Path $root 'output\new-discover.png'); file='01-discover.png'; badge="QUIZAPP - DISCOVER"; title="476+ Movies, Series & Cartoons"; sub="Pin your top 4 favorites and jump into 10-question rounds"},
  @{src=(Join-Path $root 'output\new-quiz.png'); file='02-quiz-arena.png'; badge="SCENE & LORE TRIVIA"; title="Beat the 15-Second Clock"; sub="Use 50/50, Double Chance, Skip and Audience Stats jokers"},
  @{src=(Join-Path $root 'output\duel.png'); file='03-live-rooms.png'; badge="LIVE MULTIPLAYER"; title="1v1 Duels & 12-Player Rooms"; sub="Share a 6-character code to compete live on identical questions"},
  @{src=(Join-Path $root 'output\rank.png'); file='04-leagues.png'; badge="CINEMA LEAGUES"; title="Climb from Extra to Director"; sub="Track your rank across weekly and all-time leaderboards"},
  @{src=(Join-Path $root 'output\new-welcome.png'); file='05-offline-privacy.png'; badge="OFFLINE & BONUS COINS"; title="Play Offline Anytime"; sub="No forced pop-up ads - Optional rewarded coin videos"}
)

foreach ($s in $trSpecs) {
  New-AppStoreShot $s.src (Join-Path $ipDynTrDir $s.file) $s.badge $s.title $s.sub 1206 2622
  New-AppStoreShot $s.src (Join-Path $ipTrDir $s.file) $s.badge $s.title $s.sub 1320 2868
  New-AppStoreShot $s.src (Join-Path $ip65TrDir $s.file) $s.badge $s.title $s.sub 1284 2778
  New-AppStoreShot $s.src (Join-Path $pdTrDir $s.file) $s.badge $s.title $s.sub 2064 2752
  New-AppStoreShot $s.src (Join-Path $pd12TrDir $s.file) $s.badge $s.title $s.sub 2048 2732
}
foreach ($s in $enSpecs) {
  New-AppStoreShot $s.src (Join-Path $ipDynEnDir $s.file) $s.badge $s.title $s.sub 1206 2622
  New-AppStoreShot $s.src (Join-Path $ipEnDir $s.file) $s.badge $s.title $s.sub 1320 2868
  New-AppStoreShot $s.src (Join-Path $ip65EnDir $s.file) $s.badge $s.title $s.sub 1284 2778
  New-AppStoreShot $s.src (Join-Path $pdEnDir $s.file) $s.badge $s.title $s.sub 2064 2752
  New-AppStoreShot $s.src (Join-Path $pd12EnDir $s.file) $s.badge $s.title $s.sub 2048 2732
}

Get-ChildItem -Recurse -File $outRoot | Select-Object FullName, Length
