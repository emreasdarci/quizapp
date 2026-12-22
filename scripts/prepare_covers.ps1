$ErrorActionPreference = 'Stop'
$srcDir = 'C:\Users\ZBOOK\.gemini\antigravity\brain\b572118d-640e-4954-ba1d-7aae499ca9a4'
$dstDir = 'd:\dizi-film-quiz\assets\images\covers'
New-Item -ItemType Directory -Force -Path $dstDir | Out-Null

$copyMap = @{
  'cat_imdb_movies_1796672500336.jpg'  = 'cat_imdb_movies.jpg'
  'cat_imdb_shows_1796672509774.jpg'   = 'cat_imdb_shows.jpg'
  'cat_turkish_cult_1796672519151.jpg' = 'cat_turkish_cult.jpg'
  'movie_002_1796672495236.jpg'        = 'movie_002.jpg'
  'movie_003_1796672510010.jpg'        = 'movie_003.jpg'
  'movie_004_1796672520425.jpg'        = 'movie_004.jpg'
  'show_001_1796672497427.jpg'         = 'show_001.jpg'
  'show_002_1796672511329.jpg'         = 'show_002.jpg'
  'show_003_1796672520541.jpg'         = 'show_003.jpg'
  'tr_003_1796672493409.jpg'           = 'tr_003.jpg'
  'tr_004_1796672503479.jpg'           = 'tr_004.jpg'
  'tr_005_1796672513174.jpg'           = 'tr_005.jpg'
  'tr_006_1796672523474.jpg'           = 'tr_006.jpg'
}

foreach ($k in $copyMap.Keys) {
  Copy-Item -Force (Join-Path $srcDir $k) (Join-Path $dstDir $copyMap[$k])
}

Add-Type -AssemblyName System.Drawing

function New-CinematicCover {
  param(
    [string]$OutPath,
    [string]$TopHex,
    [string]$BottomHex,
    [string]$AccentHex,
    [string]$Style
  )
  $w = 1280; $h = 720
  $bmp = New-Object System.Drawing.Bitmap($w, $h)
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias

  $c1 = [System.Drawing.ColorTranslator]::FromHtml($TopHex)
  $c2 = [System.Drawing.ColorTranslator]::FromHtml($BottomHex)
  $acc = [System.Drawing.ColorTranslator]::FromHtml($AccentHex)

  $rect = New-Object System.Drawing.Rectangle(0, 0, $w, $h)
  $bgBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush($rect, $c1, $c2, 135)
  $g.FillRectangle($bgBrush, $rect)

  # Volumetric radial light glow
  $path = New-Object System.Drawing.Drawing2D.GraphicsPath
  $path.AddEllipse(220, -140, 840, 840)
  $pgb = New-Object System.Drawing.Drawing2D.PathGradientBrush($path)
  $pgb.CenterColor = [System.Drawing.Color]::FromArgb(145, $acc.R, $acc.G, $acc.B)
  $pgb.SurroundColors = @([System.Drawing.Color]::FromArgb(0, $acc.R, $acc.G, $acc.B))
  $g.FillPath($pgb, $path)

  # Style-specific silhouettes
  $darkBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(205, 8, 10, 16))
  if ($Style -eq 'prison_beam') {
    # Rain streaks + stone walls + hopeful sunbeam
    $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(45, 255, 235, 190), 2)
    for ($i = 0; $i -lt 90; $i++) {
      $x = ($i * 19) % $w
      $y = ($i * 53) % $h
      $g.DrawLine($pen, $x, $y, $x - 24, $y + 70)
    }
    $g.FillRectangle($darkBrush, 0, 500, $w, 220)
    $g.FillRectangle($darkBrush, 0, 0, 180, $h)
    $g.FillRectangle($darkBrush, 1100, 0, 180, $h)
    $pen.Dispose()
  } elseif ($Style -eq 'neon_briefcase') {
    # Glowing golden briefcase silhouette + retro neon strips
    $neonPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(180, 244, 63, 94), 5)
    $g.DrawLine($neonPen, 0, 180, $w, 180)
    $g.DrawLine($neonPen, 0, 540, $w, 540)
    $goldBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(220, 251, 191, 36))
    $g.FillRectangle($darkBrush, 430, 320, 420, 240)
    $g.FillRectangle($goldBrush, 450, 340, 380, 32)
    $neonPen.Dispose(); $goldBrush.Dispose()
  } elseif ($Style -eq 'noir_cat') {
    # Noir mist + stylized cat mask silhouette
    $pts = @(
      (New-Object System.Drawing.Point(500, 460)),
      (New-Object System.Drawing.Point(520, 240)),
      (New-Object System.Drawing.Point(585, 315)),
      (New-Object System.Drawing.Point(695, 315)),
      (New-Object System.Drawing.Point(760, 240)),
      (New-Object System.Drawing.Point(780, 460)),
      (New-Object System.Drawing.Point(640, 520))
    )
    $g.FillPolygon($darkBrush, $pts)
    $eyeBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(230, 244, 63, 94))
    $g.FillEllipse($eyeBrush, 565, 375, 48, 22)
    $g.FillEllipse($eyeBrush, 667, 375, 48, 22)
    $eyeBrush.Dispose()
  } elseif ($Style -eq 'medieval_crown') {
    # Playful tilted golden crown silhouette on dark castle backdrop
    $crownBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(235, 251, 191, 36))
    $pts = @(
      (New-Object System.Drawing.Point(450, 470)),
      (New-Object System.Drawing.Point(430, 290)),
      (New-Object System.Drawing.Point(545, 370)),
      (New-Object System.Drawing.Point(640, 245)),
      (New-Object System.Drawing.Point(735, 370)),
      (New-Object System.Drawing.Point(850, 290)),
      (New-Object System.Drawing.Point(830, 470))
    )
    $g.FillPolygon($crownBrush, $pts)
    $gemBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(240, 139, 92, 246))
    $g.FillEllipse($gemBrush, 624, 395, 32, 32)
    $crownBrush.Dispose(); $gemBrush.Dispose()
  }

  $darkBrush.Dispose(); $pgb.Dispose(); $path.Dispose(); $bgBrush.Dispose(); $g.Dispose()
  $bmp.Save($OutPath, [System.Drawing.Imaging.ImageFormat]::Jpeg)
  $bmp.Dispose()
}

New-CinematicCover (Join-Path $dstDir 'movie_001.jpg') '#0F172A' '#020617' '#F59E0B' 'prison_beam'
New-CinematicCover (Join-Path $dstDir 'movie_005.jpg') '#2A0A18' '#09090B' '#FBBF24' 'neon_briefcase'
New-CinematicCover (Join-Path $dstDir 'tr_001.jpg')    '#1A0B12' '#09090B' '#F43F5E' 'noir_cat'
New-CinematicCover (Join-Path $dstDir 'tr_002.jpg')    '#2E1065' '#09090B' '#F59E0B' 'medieval_crown'

Get-ChildItem $dstDir | Select-Object Name, Length | Format-Table -AutoSize
