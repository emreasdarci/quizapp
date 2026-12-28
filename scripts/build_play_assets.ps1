$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$root = Split-Path -Parent $PSScriptRoot
$outRoot = Join-Path $root 'store\google-play'
$trDir = Join-Path $outRoot 'screenshots-tr'
$enDir = Join-Path $outRoot 'screenshots-en'
$trTab7Dir = Join-Path $outRoot 'screenshots-tablet7-tr'
$enTab7Dir = Join-Path $outRoot 'screenshots-tablet7-en'
$trTab10Dir = Join-Path $outRoot 'screenshots-tablet10-tr'
$enTab10Dir = Join-Path $outRoot 'screenshots-tablet10-en'
New-Item -ItemType Directory -Force -Path $outRoot, $trDir, $enDir, $trTab7Dir, $enTab7Dir, $trTab10Dir, $enTab10Dir | Out-Null

# 1. Exact 512x512 High-Res Play Store Icon
Copy-Item (Join-Path $root 'assets\images\logo\quizapp_logo.png') (Join-Path $outRoot 'icon-512x512.png') -Force

# Load project font (DM Sans)
$pfc = New-Object System.Drawing.Text.PrivateFontCollection
$pfc.AddFontFile((Join-Path $root 'assets\fonts\dmsans-DMSans.ttf'))
$dmFamily = $pfc.Families[0]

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

# 2. Generate 1024x500 Feature Graphic (24bppRgb opaque)
$fg = New-Object System.Drawing.Bitmap(1024, 500, [System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
$g = [System.Drawing.Graphics]::FromImage($fg)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
$g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit

$bgRect = New-Object System.Drawing.Rectangle(0, 0, 1024, 500)
$bgBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
  $bgRect,
  [System.Drawing.Color]::FromArgb(255, 16, 16, 28),
  [System.Drawing.Color]::FromArgb(255, 40, 26, 82),
  25.0
)
$g.FillRectangle($bgBrush, $bgRect)

$glowPath = New-Object System.Drawing.Drawing2D.GraphicsPath
$glowPath.AddEllipse(520, -60, 560, 560)
$pgb = New-Object System.Drawing.Drawing2D.PathGradientBrush($glowPath)
$pgb.CenterColor = [System.Drawing.Color]::FromArgb(125, 103, 67, 223)
$pgb.SurroundColors = @([System.Drawing.Color]::FromArgb(0, 16, 16, 28))
$g.FillPath($pgb, $glowPath)

$logo = [System.Drawing.Image]::FromFile((Join-Path $root 'assets\images\logo\quizapp_logo.png'))
$logoPath = New-RoundedPath 64 56 64 64 16
$g.SetClip($logoPath)
$g.DrawImage($logo, 64, 56, 64, 64)
$g.ResetClip()

$fBrand = New-Object System.Drawing.Font($dmFamily, 29, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
$fTag = New-Object System.Drawing.Font($dmFamily, 14, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
$fHero = New-Object System.Drawing.Font($dmFamily, 50, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
$fSub = New-Object System.Drawing.Font($dmFamily, 20, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
$fPill = New-Object System.Drawing.Font($dmFamily, 15, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)

$whiteBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 246, 245, 251))
$goldBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 255, 202, 98))
$mutedBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 198, 196, 220))

$g.DrawString("QuiZapp", $fBrand, $whiteBrush, 142, 70)

$pillText = "D`u{0130}Z`u{0130} `u{00B7} F`u{0130}LM `u{00B7} `u{00C7}`u{0130}ZG`u{0130} F`u{0130}LM YARI`u{015E}MASI"
# Compatible Unicode builder for PS 5.1
function U([string]$s) { return [regex]::Unescape($s) }

$pillLabel = U "D\u0130Z\u0130 \u00B7 F\u0130LM \u00B7 \u00C7\u0130ZG\u0130 F\u0130LM YARI\u015EMASI"
$pillSz = $g.MeasureString($pillLabel, $fTag)
$pillPath = New-RoundedPath 64 146 ([math]::Ceiling($pillSz.Width) + 28) 34 17
$pillFill = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(45, 255, 202, 98))
$pillPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(110, 255, 202, 98), 1.5)
$g.FillPath($pillFill, $pillPath)
$g.DrawPath($pillPen, $pillPath)
$g.DrawString($pillLabel, $fTag, $goldBrush, 78, 154)

$heroText = U "Sahneyi`nhat\u0131rlad\u0131n m\u0131?"
$subText = U "476+ Yap\u0131m  \u2022  Canl\u0131 D\u00FCello  \u2022  \u00C7evrimd\u0131\u015F\u0131 Oyun"
$g.DrawString($heroText, $fHero, $whiteBrush, 60, 198)
$g.DrawString($subText, $fSub, $mutedBrush, 64, 342)

$chips = @(
  (U "Zorunlu Reklam Yok"),
  (U "1v1 & 12 Ki\u015Filik Oda"),
  "TR / EN"
)
$cx = 64
foreach ($ch in $chips) {
  $sz = $g.MeasureString($ch, $fPill)
  $cw = [math]::Ceiling($sz.Width) + 28
  $cp = New-RoundedPath $cx 402 $cw 36 12
  $cf = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(190, 29, 29, 48))
  $cpen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(130, 103, 67, 223), 1.5)
  $g.FillPath($cf, $cp)
  $g.DrawPath($cpen, $cp)
  $g.DrawString($ch, $fPill, $whiteBrush, ($cx + 14), 410)
  $cx += $cw + 12
}

$cinema = [System.Drawing.Image]::FromFile((Join-Path $root 'assets\images\logo\cinema.png'))
$chRatio = $cinema.Height / $cinema.Width
$cwImg = 380
$chImg = [int]($cwImg * $chRatio)
$g.DrawImage($cinema, 600, [int]((500 - $chImg) / 2), $cwImg, $chImg)

$fg.Save((Join-Path $outRoot 'feature-graphic-1024x500.png'), [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $fg.Dispose()

# 3. Framed Play Store screenshots (Phone 1080x1920, 7" Tablet 1200x1920, 10" Tablet 1600x2560)
function New-PlayScreenshot([string]$srcImg, [string]$dstImg, [string]$badge, [string]$title, [string]$sub, [int]$width = 1080, [int]$height = 1920) {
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
  $glowW = [int](800 * $scale)
  $glowH = [int](560 * $scale)
  $sp.AddEllipse([int](($width - $glowW) / 2), [int](-120 * $scale), $glowW, $glowH)
  $spb = New-Object System.Drawing.Drawing2D.PathGradientBrush($sp)
  $spb.CenterColor = [System.Drawing.Color]::FromArgb(115, 103, 67, 223)
  $spb.SurroundColors = @([System.Drawing.Color]::FromArgb(0, 16, 16, 28))
  $gr.FillPath($spb, $sp)

  $sfCenter = New-Object System.Drawing.StringFormat
  $sfCenter.Alignment = [System.Drawing.StringAlignment]::Center

  $fb = New-Object System.Drawing.Font($dmFamily, [float](23 * $scale), [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
  $ft = New-Object System.Drawing.Font($dmFamily, [float](52 * $scale), [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
  $fs = New-Object System.Drawing.Font($dmFamily, [float](28 * $scale), [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)

  $textPad = [int](64 * $scale)
  $subPad = [int](80 * $scale)
  $gr.DrawString($badge, $fb, $goldBrush, ($width / 2), [float](78 * $scale), $sfCenter)
  $gr.DrawString($title, $ft, $whiteBrush, (New-Object System.Drawing.RectangleF($textPad, [float](126 * $scale), ($width - 2 * $textPad), [float](140 * $scale))), $sfCenter)
  $gr.DrawString($sub, $fs, $mutedBrush, (New-Object System.Drawing.RectangleF($subPad, [float](258 * $scale), ($width - 2 * $subPad), [float](96 * $scale))), $sfCenter)

  $sw = [int](656 * $scale)
  $sh = [int](1420 * $scale)
  $sx = [int](($width - $sw) / 2)
  $sy = [int](402 * $scale)

  $bezelPad = [int](18 * $scale)
  $bezel = New-RoundedPath ($sx - $bezelPad) ($sy - $bezelPad) ($sw + 2 * $bezelPad) ($sh + 2 * $bezelPad) ([float](54 * $scale))
  $bezelFill = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 38, 38, 62))
  $bezelPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(160, 173, 155, 255), [float](3 * $scale))
  $gr.FillPath($bezelFill, $bezel)
  $gr.DrawPath($bezelPen, $bezel)

  $shot = [System.Drawing.Image]::FromFile($srcImg)
  $clip = New-RoundedPath $sx $sy $sw $sh ([float](42 * $scale))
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
  New-PlayScreenshot $s.src (Join-Path $trDir $s.file) $s.badge $s.title $s.sub 1080 1920
  New-PlayScreenshot $s.src (Join-Path $trTab7Dir $s.file) $s.badge $s.title $s.sub 1200 1920
  New-PlayScreenshot $s.src (Join-Path $trTab10Dir $s.file) $s.badge $s.title $s.sub 1600 2560
}
foreach ($s in $enSpecs) {
  New-PlayScreenshot $s.src (Join-Path $enDir $s.file) $s.badge $s.title $s.sub 1080 1920
  New-PlayScreenshot $s.src (Join-Path $enTab7Dir $s.file) $s.badge $s.title $s.sub 1200 1920
  New-PlayScreenshot $s.src (Join-Path $enTab10Dir $s.file) $s.badge $s.title $s.sub 1600 2560
}

$logo.Dispose(); $cinema.Dispose()
Get-ChildItem -Recurse -File $outRoot | Select-Object Name, Length
