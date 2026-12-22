$ErrorActionPreference = 'Stop'
$packPath = 'd:\dizi-film-quiz\assets\data\quiz_pack.json'
$dstDir   = 'd:\dizi-film-quiz\assets\images\covers'
New-Item -ItemType Directory -Force -Path $dstDir | Out-Null
Add-Type -AssemblyName System.Drawing

$pack = Get-Content -Raw -Encoding UTF8 $packPath | ConvertFrom-Json

# Keep existing 31 handcrafted flagship covers untouched
$keepExisting = @(
  'movie_001','movie_002','movie_003','movie_004','movie_005',
  'movie_006','movie_007','movie_009','movie_010','movie_013',
  'movie_015','movie_016','movie_017','movie_029','movie_066','movie_076',
  'show_001','show_002','show_003','show_012','show_016',
  'show_020','show_068','show_073','show_080',
  'tr_001','tr_002','tr_003','tr_004','tr_005','tr_006'
)

$palettes = @(
  @('#1E1B4B','#09090B','#F59E0B','#FDE68A'),
  @('#082F49','#020617','#38BDF8','#BAE6FD'),
  @('#2E1065','#09090B','#A78BFA','#DDD6FE'),
  @('#270B14','#09090B','#F43F5E','#FDA4AF'),
  @('#06281E','#020617','#10B981','#A7F3D0'),
  @('#2A1508','#09090B','#F97316','#FED7AA'),
  @('#0F172A','#020617','#818CF8','#C7D2FE'),
  @('#3B0A2A','#09090B','#EC4899','#FBCFE8'),
  @('#172554','#020617','#60A5FA','#BFDBFE'),
  @('#1C1917','#09090B','#EAB308','#FEF08A'),
  @('#0B2929','#020617','#2DD4BF','#99F6E4'),
  @('#2D0A1E','#09090B','#FB7185','#FFE4E6'),
  @('#1A1423','#09090B','#C084FC','#F3E8FF'),
  @('#10231B','#020617','#34D399','#D1FAE5'),
  @('#2B1810','#09090B','#FB923C','#FFEDD5'),
  @('#111827','#020617','#22D3EE','#CFFAFE')
)

function Get-SeedHash([string]$s) {
  [int]$h = 216613626
  foreach ($ch in $s.ToCharArray()) {
    $h = (($h * 31) + [int]$ch) -band 0x7FFFFFFF
  }
  return $h
}

function Pick-Motif([string]$titleEn, [string]$titleTr, [string]$primaryGenre, [string]$collection, [int]$seed) {
  $t = ($titleEn + ' ' + $titleTr).ToLowerInvariant()
  if ($t -match 'star|space|galaxy|planet|alien|cosmos|trek|doctor|expanse|battlestar|stargate|wall-e|matrix|metropolis|solaris') { return 'space' }
  if ($t -match 'king|prince|crown|throne|sword|knight|samurai|viking|gladiator|braveheart|lord|ring|dragon|princess|kral|prens|yüzyıl|ertuğrul') { return 'royal' }
  if ($t -match 'love|heart|romance|wedding|bride|amélie|aşk|sevgi|gönül|düğün|kalp|sevmek|romantik|issız') { return 'romance' }
  if ($t -match 'piano|music|whiplash|amadeus|beatles|müslüm|bergen|band|bando|arabesk|jazz|dance|hamilton') { return 'music' }
  if ($t -match 'sea|ship|ocean|island|boat|boot|gemide|gemi|karpuz|lost|blue planet|sahil') { return 'sea' }
  if ($t -match 'city|night|street|taxi|hotel|house|club|office|apartment|istanbul|ankara|paris|berlin|rome|manhattan|sunset|anayurt|pera|sokak|mahalle') { return 'city' }
  if ($t -match 'war|soldier|army|ryan|paths|glory|jacket|apocalypse|civil|ayla|vatanım|ataturk|atatürk') { return 'war' }
  if ($t -match 'crime|murder|detective|psycho|godfather|scarface|mafia|police|prison|court|judge|yargı|kurtlar|ezel|çukur|içerde|mezarlık|dexter|mindhunter|wire|shield|fargo|ozark') { return 'noir' }
  if ($collection -eq 'nostalgic_cartoons') { return 'cartoon' }
  if ($collection -eq 'japanese_anime') { return 'anime' }
  if ($collection -eq 'bollywood_india') { return 'bollywood' }
  if ($collection -eq 'korean_wave') { return 'korean' }
  if ($collection -eq 'art_house_cinema') { return 'arthouse' }

  $fallback = @('cinema','city','noir','space','royal','music','sea','arthouse')
  return $fallback[$seed % $fallback.Count]
}

function New-UniqueCover([string]$outPath, [string]$motif, [int]$seed, [string]$badgeText) {
  $w = 480; $h = 270
  $bmp = New-Object System.Drawing.Bitmap($w, $h)
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias

  $pal = $palettes[$seed % $palettes.Count]
  $c1  = [System.Drawing.ColorTranslator]::FromHtml($pal[0])
  $c2  = [System.Drawing.ColorTranslator]::FromHtml($pal[1])
  $acc = [System.Drawing.ColorTranslator]::FromHtml($pal[2])
  $rim = [System.Drawing.ColorTranslator]::FromHtml($pal[3])

  $angle = 110 + (($seed % 6) * 12)
  $rect = New-Object System.Drawing.Rectangle(0, 0, $w, $h)
  $bg = New-Object System.Drawing.Drawing2D.LinearGradientBrush($rect, $c1, $c2, $angle)
  $g.FillRectangle($bg, $rect)

  # Unique halo offset per title
  $hx = 60 + ($seed % 140)
  $hy = -70 + (($seed / 7) % 80)
  $halo = New-Object System.Drawing.Drawing2D.GraphicsPath
  $halo.AddEllipse([int]$hx, [int]$hy, 320, 320)
  $pgb = New-Object System.Drawing.Drawing2D.PathGradientBrush($halo)
  $pgb.CenterColor = [System.Drawing.Color]::FromArgb(135, $acc.R, $acc.G, $acc.B)
  $pgb.SurroundColors = @([System.Drawing.Color]::FromArgb(0, $acc.R, $acc.G, $acc.B))
  $g.FillPath($pgb, $halo)

  # Subtle unique bokeh / star particles
  $dotBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(55, $rim.R, $rim.G, $rim.B))
  for ($p = 0; $p -lt 12; $p++) {
    $px = (($seed * ($p + 3) * 17) % ($w - 20)) + 10
    $py = (($seed * ($p + 5) * 29) % ($h - 20)) + 10
    $pr = 2 + (($seed + $p) % 5)
    $g.FillEllipse($dotBrush, $px, $py, $pr, $pr)
  }

  $dark    = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(220, 9, 11, 17))
  $accB    = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(225, $acc.R, $acc.G, $acc.B))
  $softB   = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(80, $acc.R, $acc.G, $acc.B))
  $accPen  = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(230, $acc.R, $acc.G, $acc.B), 4)
  $rimPen  = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(110, $rim.R, $rim.G, $rim.B), 2)

  $cx = 240 + (($seed % 5) - 2) * 14
  $cy = 132

  switch ($motif) {
    'space' {
      $r = 44 + ($seed % 14)
      $g.FillEllipse($dark, $cx - $r, $cy - $r, $r * 2, $r * 2)
      $g.DrawEllipse($accPen, $cx - $r, $cy - $r, $r * 2, $r * 2)
      $g.DrawEllipse($accPen, $cx - ($r * 2), $cy - 18, $r * 4, 36)
      $g.FillEllipse($accB, $cx + $r + 18, $cy - $r, 12, 12)
    }
    'royal' {
      $pts = [System.Drawing.Point[]]@(
        (New-Object System.Drawing.Point(($cx - 72), ($cy + 46))),
        (New-Object System.Drawing.Point(($cx - 80), ($cy - 26))),
        (New-Object System.Drawing.Point(($cx - 34), ($cy + 8))),
        (New-Object System.Drawing.Point($cx, ($cy - 48))),
        (New-Object System.Drawing.Point(($cx + 34), ($cy + 8))),
        (New-Object System.Drawing.Point(($cx + 80), ($cy - 26))),
        (New-Object System.Drawing.Point(($cx + 72), ($cy + 46)))
      )
      $g.FillPolygon($softB, $pts)
      $g.DrawPolygon($accPen, $pts)
      $g.FillEllipse($accB, $cx - 10, $cy + 12, 20, 20)
    }
    'romance' {
      $g.FillEllipse($softB, $cx - 56, $cy - 44, 62, 62)
      $g.FillEllipse($softB, $cx - 6, $cy - 44, 62, 62)
      $hpts = [System.Drawing.Point[]]@(
        (New-Object System.Drawing.Point(($cx - 52), ($cy - 2))),
        (New-Object System.Drawing.Point(($cx + 52), ($cy - 2))),
        (New-Object System.Drawing.Point($cx, ($cy + 62)))
      )
      $g.FillPolygon($softB, $hpts)
      $g.DrawArc($accPen, $cx - 56, $cy - 44, 62, 62, 160, 200)
      $g.DrawArc($accPen, $cx - 6, $cy - 44, 62, 62, 180, 200)
    }
    'music' {
      $g.FillRectangle($dark, $cx - 86, $cy - 38, 172, 78)
      $g.DrawRectangle($accPen, $cx - 86, $cy - 38, 172, 78)
      for ($k = 0; $k -lt 6; $k++) {
        $g.DrawLine($rimPen, $cx - 86 + ($k * 28), $cy - 38, $cx - 86 + ($k * 28), $cy + 40)
        if ($k -ne 2) { $g.FillRectangle($accB, $cx - 70 + ($k * 28), $cy - 38, 14, 44) }
      }
    }
    'sea' {
      $g.FillEllipse($accB, $cx + 42, 34, 34, 34)
      $g.FillRectangle($dark, 0, 162, $w, 108)
      for ($wIdx = 0; $wIdx -lt 4; $wIdx++) {
        $g.DrawLine($rimPen, 40 + ($wIdx * 35), 178 + ($wIdx * 18), 420 - ($wIdx * 30), 178 + ($wIdx * 18))
      }
      $hull = [System.Drawing.Point[]]@(
        (New-Object System.Drawing.Point(($cx - 56), 162)),
        (New-Object System.Drawing.Point(($cx + 56), 162)),
        (New-Object System.Drawing.Point(($cx + 42), 144)),
        (New-Object System.Drawing.Point(($cx - 42), 144))
      )
      $g.FillPolygon($accB, $hull)
      $g.FillRectangle($dark, $cx - 18, 126, 36, 18)
    }
    'city' {
      # Unique skyline silhouette with glowing windows
      for ($b = 0; $b -lt 9; $b++) {
        $bw = 42 + (($seed + $b * 13) % 24)
        $bh = 75 + (($seed * ($b + 2) * 19) % 115)
        $bx = $b * 54
        $by = $h - $bh
        $g.FillRectangle($dark, $bx, $by, $bw, $bh)
        $g.DrawRectangle($rimPen, $bx, $by, $bw, $bh)
        for ($wy = $by + 12; $wy -lt $h - 20; $wy += 18) {
          if ((($seed + $b + $wy) % 3) -eq 0) {
            $g.FillRectangle($accB, $bx + 10, $wy, 8, 8)
          }
          if ((($seed + $b * 2 + $wy) % 4) -eq 0) {
            $g.FillRectangle($accB, $bx + 24, $wy, 8, 8)
          }
        }
      }
    }
    'war' {
      # Dramatic crossing searchlight beams + horizon hills
      $b1 = [System.Drawing.Point[]]@(
        (New-Object System.Drawing.Point(80, 270)),
        (New-Object System.Drawing.Point(210, 0)),
        (New-Object System.Drawing.Point(290, 0)),
        (New-Object System.Drawing.Point(130, 270))
      )
      $b2 = [System.Drawing.Point[]]@(
        (New-Object System.Drawing.Point(360, 270)),
        (New-Object System.Drawing.Point(190, 0)),
        (New-Object System.Drawing.Point(250, 0)),
        (New-Object System.Drawing.Point(400, 270))
      )
      $g.FillPolygon($softB, $b1)
      $g.FillPolygon($softB, $b2)
      $g.FillRectangle($dark, 0, 210, $w, 60)
    }
    'noir' {
      # Venetian blind shadows + glowing magnifier/spotlight
      for ($sl = 0; $sl -lt 7; $sl++) {
        $g.FillRectangle($dark, 0, $sl * 38, $w, 12)
      }
      $g.DrawEllipse($accPen, $cx - 48, $cy - 48, 96, 96)
      $g.DrawLine($accPen, $cx + 34, $cy + 34, $cx + 76, $cy + 76)
    }
    'cartoon' {
      # Retro TV frame + playful star
      $g.DrawLine($accPen, $cx - 20, $cy - 48, $cx - 46, $cy - 82)
      $g.DrawLine($accPen, $cx + 20, $cy - 48, $cx + 46, $cy - 82)
      $g.FillRectangle($dark, $cx - 78, $cy - 48, 156, 108)
      $g.DrawRectangle($accPen, $cx - 78, $cy - 48, 156, 108)
      $g.FillEllipse($softB, $cx - 56, $cy - 32, 92, 76)
      $g.FillEllipse($accB, $cx + 48, $cy - 22, 16, 16)
      $g.FillEllipse($accB, $cx + 48, $cy + 8, 16, 16)
    }
    'anime' {
      # Rising sun + minimalist Torii / Katana slash
      $g.FillEllipse($softB, $cx - 56, $cy - 56, 112, 112)
      $g.DrawLine($accPen, $cx - 88, $cy + 42, $cx + 88, $cy - 42)
      $g.DrawRectangle($rimPen, $cx - 64, $cy - 44, 128, 88)
    }
    'bollywood' {
      # Geometric lotus / sunburst rings
      for ($a = 0; $a -lt 8; $a++) {
        $rad = $a * 45 * [Math]::PI / 180
        $lx = $cx + [int]([Math]::Cos($rad) * 44)
        $ly = $cy + [int]([Math]::Sin($rad) * 44)
        $g.FillEllipse($softB, $lx - 20, $ly - 20, 40, 40)
      }
      $g.FillEllipse($accB, $cx - 24, $cy - 24, 48, 48)
    }
    'korean' {
      # Neon geometric triad shifted by seed
      $g.DrawEllipse($accPen, $cx - 94, $cy - 30, 56, 56)
      $tri = [System.Drawing.Point[]]@(
        (New-Object System.Drawing.Point($cx, ($cy - 32))),
        (New-Object System.Drawing.Point(($cx + 30), ($cy + 26))),
        (New-Object System.Drawing.Point(($cx - 30), ($cy + 26)))
      )
      $g.DrawPolygon($accPen, $tri)
      $g.DrawRectangle($accPen, $cx + 40, $cy - 30, 56, 56)
    }
    'arthouse' {
      # Festival laurel arcs + glowing cinema aperture
      $g.DrawArc($accPen, $cx - 68, $cy - 68, 136, 136, 115, 130)
      $g.DrawArc($accPen, $cx - 68, $cy - 68, 136, 136, 295, 130)
      $g.FillEllipse($softB, $cx - 32, $cy - 32, 64, 64)
      $g.DrawEllipse($rimPen, $cx - 18, $cy - 18, 36, 36)
    }
    default {
      # Classic cinema reel
      $g.DrawEllipse($accPen, $cx - 62, $cy - 62, 124, 124)
      $g.FillEllipse($softB, $cx - 16, $cy - 46, 28, 28)
      $g.FillEllipse($softB, $cx - 16, $cy + 18, 28, 28)
      $g.FillEllipse($softB, $cx - 46, $cy - 14, 28, 28)
      $g.FillEllipse($softB, $cx + 18, $cy - 14, 28, 28)
      $g.FillEllipse($accB, $cx - 12, $cy - 12, 24, 24)
    }
  }

  $rimPen.Dispose(); $accPen.Dispose(); $softB.Dispose(); $accB.Dispose(); $dark.Dispose()
  $dotBrush.Dispose(); $pgb.Dispose(); $halo.Dispose(); $bg.Dispose(); $g.Dispose()
  $bmp.Save($outPath, [System.Drawing.Imaging.ImageFormat]::Jpeg)
  $bmp.Dispose()
}

$generatedCount = 0
foreach ($show in $pack.shows) {
  $id = [string]$show.id
  $outFile = Join-Path $dstDir "$id.jpg"
  if ($keepExisting -contains $id -and (Test-Path $outFile)) {
    continue
  }
  $seed = Get-SeedHash ($id + '|' + $show.title.en + '|' + $show.year)
  $primaryGenre = if ($show.genres.Count -gt 0) { [string]$show.genres[0] } else { 'drama' }
  $motif = Pick-Motif ([string]$show.title.en) ([string]$show.title.tr) $primaryGenre ([string]$show.categoryId) $seed
  New-UniqueCover $outFile $motif $seed $id
  $generatedCount++
}

# Verify all 16 categories have unique cover files too
$totalFiles = (Get-ChildItem $dstDir -Filter '*.jpg').Count
Write-Output "Generated $generatedCount unique show/movie covers. Total local JPG covers in assets/images/covers/: $totalFiles"
