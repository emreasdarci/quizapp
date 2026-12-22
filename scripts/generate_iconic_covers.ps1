$ErrorActionPreference = 'Stop'
$dstDir = 'd:\dizi-film-quiz\assets\images\covers'
New-Item -ItemType Directory -Force -Path $dstDir | Out-Null
Add-Type -AssemblyName System.Drawing

function New-IconicPoster {
  param(
    [string]$FileName,
    [string]$Bg1,
    [string]$Bg2,
    [string]$Accent,
    [string]$Motif
  )
  $w = 640; $h = 360
  $bmp = New-Object System.Drawing.Bitmap($w, $h)
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias

  $c1 = [System.Drawing.ColorTranslator]::FromHtml($Bg1)
  $c2 = [System.Drawing.ColorTranslator]::FromHtml($Bg2)
  $acc = [System.Drawing.ColorTranslator]::FromHtml($Accent)

  $rect = New-Object System.Drawing.Rectangle(0, 0, $w, $h)
  $bgBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush($rect, $c1, $c2, 135)
  $g.FillRectangle($bgBrush, $rect)

  # Volumetric halo
  $halo = New-Object System.Drawing.Drawing2D.GraphicsPath
  $halo.AddEllipse(120, -60, 400, 400)
  $pgb = New-Object System.Drawing.Drawing2D.PathGradientBrush($halo)
  $pgb.CenterColor = [System.Drawing.Color]::FromArgb(145, $acc.R, $acc.G, $acc.B)
  $pgb.SurroundColors = @([System.Drawing.Color]::FromArgb(0, $acc.R, $acc.G, $acc.B))
  $g.FillPath($pgb, $halo)

  $dark = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(225, 10, 12, 18))
  $accBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(235, $acc.R, $acc.G, $acc.B))
  $softAcc = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(95, $acc.R, $acc.G, $acc.B))
  $whiteSoft = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(215, 245, 245, 250))
  $accPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(230, $acc.R, $acc.G, $acc.B), 5)
  $thinPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(120, 255, 255, 255), 2)

  switch ($Motif) {
    'kirecburnu_ship' {
      # Leyla ile Mecnun: Starry Bosphorus night, glowing moon, wooden Kirecburnu pier & distant ship!
      $starBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(190, 255, 255, 255))
      foreach ($st in @(@(90,48),@(150,70),@(220,38),@(390,52),@(460,34),@(540,68),@(580,45),@(120,105),@(490,95))) {
        $g.FillEllipse($starBrush, $st[0], $st[1], 4, 4)
      }
      # Moon + reflection
      $g.FillEllipse($whiteSoft, 465, 42, 48, 48)
      # Horizon sea
      $seaBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(195, 8, 22, 42))
      $g.FillRectangle($seaBrush, 0, 215, $w, 145)
      # Moon shimmer on water
      for ($r = 0; $r -lt 6; $r++) {
        $g.FillRectangle($softAcc, 470 - ($r * 4), 228 + ($r * 16), 38 + ($r * 8), 4)
      }
      # Iconic Ship on the horizon ("O gemi bir gun gelecek")
      $hull = @(
        (New-Object System.Drawing.Point(255, 215)),
        (New-Object System.Drawing.Point(395, 215)),
        (New-Object System.Drawing.Point(378, 192)),
        (New-Object System.Drawing.Point(272, 192))
      )
      $g.FillPolygon($dark, $hull)
      $g.FillRectangle($dark, 298, 168, 56, 24)
      # Smokestacks + glowing portholes
      $g.FillRectangle($accBrush, 310, 145, 12, 23)
      $g.FillRectangle($accBrush, 332, 145, 12, 23)
      for ($p = 0; $p -lt 5; $p++) {
        $g.FillEllipse($accBrush, 286 + ($p * 18), 200, 6, 6)
      }
      # Kirecburnu wooden pier in foreground
      $pier = @(
        (New-Object System.Drawing.Point(0, 275)),
        (New-Object System.Drawing.Point(225, 275)),
        (New-Object System.Drawing.Point(250, 360)),
        (New-Object System.Drawing.Point(0, 360))
      )
      $g.FillPolygon($dark, $pier)
      # Pier lantern post
      $g.FillRectangle($dark, 185, 198, 7, 82)
      $g.FillEllipse($accBrush, 178, 186, 22, 22)
      $starBrush.Dispose(); $seaBrush.Dispose()
    }
    'cat_mask' {
      # Sahsiyet: Noir stylized cat mask with glowing crimson eyes
      $pts = @(
        (New-Object System.Drawing.Point(235, 240)),
        (New-Object System.Drawing.Point(248, 115)),
        (New-Object System.Drawing.Point(288, 158)),
        (New-Object System.Drawing.Point(352, 158)),
        (New-Object System.Drawing.Point(392, 115)),
        (New-Object System.Drawing.Point(405, 240)),
        (New-Object System.Drawing.Point(320, 278))
      )
      $g.FillPolygon($dark, $pts)
      $g.DrawPolygon($accPen, $pts)
      $g.FillEllipse($accBrush, 275, 192, 28, 14)
      $g.FillEllipse($accBrush, 337, 192, 28, 14)
    }
    'crown' {
      # Prens: Playful tilted golden crown with violet gem
      $pts = @(
        (New-Object System.Drawing.Point(220, 248)),
        (New-Object System.Drawing.Point(208, 142)),
        (New-Object System.Drawing.Point(270, 188)),
        (New-Object System.Drawing.Point(320, 116)),
        (New-Object System.Drawing.Point(370, 188)),
        (New-Object System.Drawing.Point(432, 142)),
        (New-Object System.Drawing.Point(420, 248))
      )
      $g.FillPolygon($accBrush, $pts)
      $gem = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(245, 124, 58, 237))
      $g.FillEllipse($gem, 306, 200, 28, 28)
      $gem.Dispose()
    }
    'gibi_kuki' {
      # Gibi: Iconic Kuki red collar & 3 minimalist stools under streetlamp
      $g.DrawEllipse($accPen, 248, 115, 144, 144)
      $g.FillEllipse($dark, 266, 133, 108, 108)
      $g.FillEllipse($accBrush, 306, 248, 28, 28)
      $g.FillRectangle($whiteSoft, 314, 255, 12, 14)
    }
    'ethos_piano' {
      # Bir Baskadir: Retro grand piano keys & glowing Istanbul apartment windows
      $g.FillRectangle($whiteSoft, 200, 140, 240, 115)
      for ($k = 0; $k -lt 7; $k++) {
        $g.DrawRectangle($thinPen, 200 + ($k * 34), 140, 34, 115)
        if ($k -ne 2 -and $k -ne 6) {
          $g.FillRectangle($dark, 222 + ($k * 34), 140, 22, 70)
        }
      }
      $g.DrawRectangle($accPen, 198, 138, 244, 119)
    }
    'behzat_siren' {
      # Behzat C.: Ankara red/blue siren glow + Turkish tea glass silhouette
      $blueGlow = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(120, 56, 189, 248))
      $redGlow = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(120, 244, 63, 94))
      $g.FillEllipse($redGlow, 140, 95, 190, 190)
      $g.FillEllipse($blueGlow, 310, 95, 190, 190)
      # Tea glass silhouette
      $glass = @(
        (New-Object System.Drawing.Point(286, 132)),
        (New-Object System.Drawing.Point(354, 132)),
        (New-Object System.Drawing.Point(342, 188)),
        (New-Object System.Drawing.Point(350, 252)),
        (New-Object System.Drawing.Point(290, 252)),
        (New-Object System.Drawing.Point(298, 188))
      )
      $g.FillPolygon($dark, $glass)
      $g.DrawPolygon($accPen, $glass)
      $g.FillRectangle($accBrush, 272, 254, 96, 8)
      $blueGlow.Dispose(); $redGlow.Dispose()
    }
    'breaking_bad' {
      # Br / Ba periodic tiles in glowing emerald
      $g.FillRectangle($dark, 210, 110, 102, 102)
      $g.DrawRectangle($accPen, 210, 110, 102, 102)
      $g.FillRectangle($dark, 326, 152, 102, 102)
      $g.DrawRectangle($accPen, 326, 152, 102, 102)
      $font = New-Object System.Drawing.Font('Segoe UI', 40, [System.Drawing.FontStyle]::Bold)
      $g.DrawString('Br', $font, $accBrush, 224, 126)
      $g.DrawString('Ba', $font, $accBrush, 340, 168)
      $font.Dispose()
    }
    'chernobyl' {
      # Radiation trefoil symbol
      $g.FillEllipse($accBrush, 302, 162, 36, 36)
      foreach ($ang in @(30, 150, 270)) {
        $g.FillPie($accBrush, 220, 80, 200, 200, $ang, 60)
      }
      $g.FillEllipse($dark, 286, 146, 68, 68)
      $g.FillEllipse($accBrush, 304, 164, 32, 32)
    }
    'sopranos' {
      # Noir pool + flying duck silhouettes
      $g.FillEllipse($softAcc, 175, 220, 290, 68)
      $g.DrawEllipse($accPen, 175, 220, 290, 68)
      foreach ($b in @(@(235,135),@(310,108),@(385,142))) {
        $g.DrawArc($accPen, $b[0], $b[1], 36, 22, 190, 160)
        $g.DrawArc($accPen, $b[0] + 34, $b[1], 36, 22, 190, 160)
      }
    }
    'prison_beam' {
      # Shawshank: Prison bars opening into golden beam of hope
      for ($i = 0; $i -lt 5; $i++) {
        if ($i -ne 2) { $g.FillRectangle($dark, 210 + ($i * 52), 70, 14, 220) }
      }
      $beam = @(
        (New-Object System.Drawing.Point(300, 70)),
        (New-Object System.Drawing.Point(340, 70)),
        (New-Object System.Drawing.Point(430, 290)),
        (New-Object System.Drawing.Point(210, 290))
      )
      $g.FillPolygon($softAcc, $beam)
      $g.FillRectangle($accBrush, 295, 165, 50, 14)
      $g.FillRectangle($accBrush, 315, 175, 10, 58)
    }
    'godfather_rose' {
      # Crimson rose + puppet strings
      for ($s = 0; $s -lt 5; $s++) {
        $g.DrawLine($thinPen, 240 + ($s * 40), 40, 280 + ($s * 20), 170)
      }
      $g.FillEllipse($accBrush, 272, 155, 96, 96)
      $g.DrawEllipse($thinPen, 288, 171, 64, 64)
      $g.DrawEllipse($thinPen, 304, 187, 32, 32)
    }
    'bat_signal' {
      # Dark Knight: Glowing spotlight circle + stylized bat wings
      $g.FillEllipse($softAcc, 220, 80, 200, 200)
      $g.DrawEllipse($accPen, 220, 80, 200, 200)
      $bat = @(
        (New-Object System.Drawing.Point(235, 175)),
        (New-Object System.Drawing.Point(280, 155)),
        (New-Object System.Drawing.Point(305, 170)),
        (New-Object System.Drawing.Point(312, 145)),
        (New-Object System.Drawing.Point(320, 162)),
        (New-Object System.Drawing.Point(328, 145)),
        (New-Object System.Drawing.Point(335, 170)),
        (New-Object System.Drawing.Point(360, 155)),
        (New-Object System.Drawing.Point(405, 175)),
        (New-Object System.Drawing.Point(365, 205)),
        (New-Object System.Drawing.Point(320, 222)),
        (New-Object System.Drawing.Point(275, 205))
      )
      $g.FillPolygon($dark, $bat)
    }
    'red_coat' {
      # Schindler's List: Monochrome + single crimson coat silhouette
      $coat = @(
        (New-Object System.Drawing.Point(305, 150)),
        (New-Object System.Drawing.Point(335, 150)),
        (New-Object System.Drawing.Point(355, 260)),
        (New-Object System.Drawing.Point(285, 260))
      )
      $g.FillEllipse($accBrush, 306, 118, 28, 28)
      $g.FillPolygon($accBrush, $coat)
    }
    'briefcase' {
      # Pulp Fiction: Glowing golden briefcase
      $g.FillRectangle($dark, 215, 145, 210, 130)
      $g.DrawRectangle($accPen, 215, 145, 210, 130)
      $g.DrawRectangle($accPen, 285, 118, 70, 27)
      $g.FillRectangle($accBrush, 225, 158, 190, 22)
    }
    'one_ring' {
      # Lord of the Rings: Fiery One Ring
      $ringPen = New-Object System.Drawing.Pen($acc, 18)
      $g.DrawEllipse($ringPen, 235, 95, 170, 170)
      $ringPen.Dispose()
    }
    'matrix_pills' {
      # Matrix: Digital rain lines + red & blue pills
      for ($x = 80; $x -lt 580; $x += 44) {
        $g.DrawLine($thinPen, $x, 30, $x, 330)
      }
      $redB = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(240, 244, 63, 94))
      $blueB = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(240, 56, 189, 248))
      $g.FillEllipse($redB, 220, 155, 86, 44)
      $g.FillEllipse($blueB, 334, 155, 86, 44)
      $redB.Dispose(); $blueB.Dispose()
    }
    'black_hole' {
      # Interstellar: Gargantua black hole with amber accretion ring
      $g.DrawEllipse($accPen, 165, 160, 310, 52)
      $g.FillEllipse($dark, 250, 110, 140, 140)
      $g.DrawEllipse($accPen, 250, 110, 140, 140)
    }
    'lightsabers' {
      # Star Wars: Crossed cyan & red lightsabers
      $p1 = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(240, 56, 189, 248), 9)
      $p2 = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(240, 244, 63, 94), 9)
      $g.DrawLine($p1, 210, 260, 430, 90)
      $g.DrawLine($p2, 430, 260, 210, 90)
      $p1.Dispose(); $p2.Dispose()
    }
    'totem_top' {
      # Inception: Spinning totem top
      $pts = @(
        (New-Object System.Drawing.Point(320, 100)),
        (New-Object System.Drawing.Point(385, 185)),
        (New-Object System.Drawing.Point(320, 270)),
        (New-Object System.Drawing.Point(255, 185))
      )
      $g.FillPolygon($dark, $pts)
      $g.DrawPolygon($accPen, $pts)
      $g.DrawEllipse($thinPen, 225, 252, 190, 26)
    }
    'portal' {
      # Rick & Morty: Swirling neon portal
      for ($r = 0; $r -lt 4; $r++) {
        $g.DrawEllipse($accPen, 210 + ($r * 22), 70 + ($r * 22), 220 - ($r * 44), 220 - ($r * 44))
      }
    }
    'chess_queen' {
      # Queen's Gambit: Chess queen silhouette
      $pts = @(
        (New-Object System.Drawing.Point(265, 265)),
        (New-Object System.Drawing.Point(285, 145)),
        (New-Object System.Drawing.Point(308, 182)),
        (New-Object System.Drawing.Point(320, 115)),
        (New-Object System.Drawing.Point(332, 182)),
        (New-Object System.Drawing.Point(355, 145)),
        (New-Object System.Drawing.Point(375, 265))
      )
      $g.FillPolygon($accBrush, $pts)
      $g.FillEllipse($whiteSoft, 311, 96, 18, 18)
    }
    'magnifier' {
      # Sherlock / Detective / Mystery
      $g.DrawEllipse($accPen, 235, 95, 130, 130)
      $g.FillEllipse($softAcc, 245, 105, 110, 110)
      $handlePen = New-Object System.Drawing.Pen($acc, 14)
      $g.DrawLine($handlePen, 348, 208, 412, 272)
      $handlePen.Dispose()
    }
    'friends_frame' {
      # Friends: Iconic yellow peephole frame
      $framePen = New-Object System.Drawing.Pen($acc, 12)
      $g.DrawRectangle($framePen, 245, 95, 150, 170)
      $g.FillEllipse($dark, 304, 162, 32, 32)
      $g.DrawEllipse($accPen, 304, 162, 32, 32)
      $framePen.Dispose()
    }
    'sword_throne' {
      # Game of Thrones / Vikings / Fantasy
      for ($k = -3; $k -le 3; $k++) {
        $g.DrawLine($accPen, 320 + ($k * 18), 265, 320 + ($k * 30), 95 + ([Math]::Abs($k) * 14))
      }
      $g.FillRectangle($dark, 270, 220, 100, 50)
      $g.DrawRectangle($accPen, 270, 220, 100, 50)
    }
    'film_reel' {
      # Classic Cinema Reel
      $g.DrawEllipse($accPen, 225, 85, 190, 190)
      foreach ($hole in @(@(300,110),@(300,210),@(250,160),@(350,160))) {
        $g.FillEllipse($softAcc, $hole[0], $hole[1], 40, 40)
      }
      $g.FillEllipse($accBrush, 305, 165, 30, 30)
    }
    'planet_orbit' {
      # Sci-Fi / Space / Cosmos
      $g.FillEllipse($dark, 255, 115, 130, 130)
      $g.DrawEllipse($accPen, 255, 115, 130, 130)
      $g.DrawEllipse($accPen, 175, 155, 290, 56)
    }
    'tv_stage' {
      # Drama / TV Series spotlight
      $g.DrawRectangle($accPen, 210, 105, 220, 145)
      $g.FillPolygon($accBrush, @(
        (New-Object System.Drawing.Point(298, 148)),
        (New-Object System.Drawing.Point(298, 208)),
        (New-Object System.Drawing.Point(354, 178))
      ))
    }
    'comedy_mask' {
      # Comedy smiling icon
      $g.DrawEllipse($accPen, 235, 95, 170, 170)
      $g.FillEllipse($accBrush, 280, 148, 20, 20)
      $g.FillEllipse($accBrush, 340, 148, 20, 20)
      $g.DrawArc($accPen, 275, 160, 90, 62, 20, 140)
    }
    default {
      # Crime / Mystery badge star
      $g.DrawEllipse($accPen, 235, 95, 170, 170)
      $g.FillPolygon($accBrush, @(
        (New-Object System.Drawing.Point(320, 118)),
        (New-Object System.Drawing.Point(342, 162)),
        (New-Object System.Drawing.Point(390, 168)),
        (New-Object System.Drawing.Point(354, 200)),
        (New-Object System.Drawing.Point(364, 246)),
        (New-Object System.Drawing.Point(320, 222)),
        (New-Object System.Drawing.Point(276, 246)),
        (New-Object System.Drawing.Point(286, 200)),
        (New-Object System.Drawing.Point(250, 168)),
        (New-Object System.Drawing.Point(298, 162))
      ))
    }
  }

  $thinPen.Dispose(); $accPen.Dispose(); $whiteSoft.Dispose(); $softAcc.Dispose(); $accBrush.Dispose(); $dark.Dispose()
  $pgb.Dispose(); $halo.Dispose(); $bgBrush.Dispose(); $g.Dispose()
  $bmp.Save((Join-Path $dstDir $FileName), [System.Drawing.Imaging.ImageFormat]::Jpeg)
  $bmp.Dispose()
}

# 1) Flagship Turkish Cult Shows (including requested Kirecburnu + Ship for Leyla ile Mecnun!)
New-IconicPoster 'tr_001.jpg' '#1A0B12' '#09090B' '#F43F5E' 'cat_mask'
New-IconicPoster 'tr_002.jpg' '#2E1065' '#09090B' '#F59E0B' 'crown'
New-IconicPoster 'tr_003.jpg' '#1F1B12' '#09090B' '#F97316' 'gibi_kuki'
New-IconicPoster 'tr_004.jpg' '#0F172A' '#020617' '#A78BFA' 'ethos_piano'
New-IconicPoster 'tr_005.jpg' '#0B192C' '#020617' '#38BDF8' 'kirecburnu_ship'
New-IconicPoster 'tr_006.jpg' '#180B18' '#09090B' '#FB7185' 'behzat_siren'

# 2) Flagship IMDb Movies & Shows
New-IconicPoster 'movie_001.jpg' '#0F172A' '#020617' '#F59E0B' 'prison_beam'
New-IconicPoster 'movie_002.jpg' '#270A10' '#09090B' '#E11D48' 'godfather_rose'
New-IconicPoster 'movie_003.jpg' '#0B132B' '#020617' '#38BDF8' 'bat_signal'
New-IconicPoster 'movie_004.jpg' '#18181B' '#09090B' '#EF4444' 'red_coat'
New-IconicPoster 'movie_005.jpg' '#2A0A18' '#09090B' '#FBBF24' 'briefcase'
New-IconicPoster 'show_001.jpg'  '#06281E' '#020617' '#10B981' 'breaking_bad'
New-IconicPoster 'show_002.jpg'  '#0B1E24' '#020617' '#22D3EE' 'chernobyl'
New-IconicPoster 'show_003.jpg'  '#1F1510' '#09090B' '#F59E0B' 'sopranos'

# 3) Iconic IMDb Top 100 Specials
New-IconicPoster 'movie_006.jpg' '#270A10' '#09090B' '#F59E0B' 'godfather_rose'
New-IconicPoster 'movie_007.jpg' '#261405' '#09090B' '#F59E0B' 'one_ring'
New-IconicPoster 'movie_009.jpg' '#1E1508' '#09090B' '#FBBF24' 'one_ring'
New-IconicPoster 'movie_010.jpg' '#231208' '#09090B' '#FB923C' 'one_ring'
New-IconicPoster 'movie_013.jpg' '#0B192C' '#020617' '#38BDF8' 'totem_top'
New-IconicPoster 'movie_015.jpg' '#091529' '#020617' '#38BDF8' 'lightsabers'
New-IconicPoster 'movie_016.jpg' '#042214' '#020617' '#22C55E' 'matrix_pills'
New-IconicPoster 'movie_017.jpg' '#111827' '#020617' '#F59E0B' 'black_hole'
New-IconicPoster 'movie_029.jpg' '#1A0B14' '#020617' '#F43F5E' 'lightsabers'
New-IconicPoster 'movie_066.jpg' '#0B132B' '#020617' '#60A5FA' 'bat_signal'
New-IconicPoster 'movie_076.jpg' '#082018' '#020617' '#34D399' 'lightsabers'
New-IconicPoster 'show_012.jpg'  '#1C1018' '#09090B' '#F59E0B' 'sword_throne'
New-IconicPoster 'show_016.jpg'  '#052E16' '#020617' '#4ADE80' 'portal'
New-IconicPoster 'show_020.jpg'  '#0F172A' '#020617' '#818CF8' 'magnifier'
New-IconicPoster 'show_073.jpg'  '#2E1065' '#09090B' '#FACC15' 'friends_frame'
New-IconicPoster 'show_080.jpg'  '#1E1B4B' '#09090B' '#E2E8F0' 'chess_queen'
New-IconicPoster 'show_068.jpg'  '#1C1917' '#09090B' '#38BDF8' 'sword_throne'

# 4) Rich genre-emblem local covers (for remaining IMDb catalog titles)
New-IconicPoster 'genre_scifi.jpg'   '#082F49' '#020617' '#38BDF8' 'planet_orbit'
New-IconicPoster 'genre_fantasy.jpg' '#2E1065' '#09090B' '#C084FC' 'sword_throne'
New-IconicPoster 'genre_crime.jpg'   '#270B14' '#09090B' '#F43F5E' 'magnifier'
New-IconicPoster 'genre_drama.jpg'   '#1E1B4B' '#09090B' '#F59E0B' 'film_reel'
New-IconicPoster 'genre_comedy.jpg'  '#14291E' '#09090B' '#34D399' 'comedy_mask'
New-IconicPoster 'genre_mystery.jpg' '#0F172A' '#020617' '#818CF8' 'magnifier'
New-IconicPoster 'cat_imdb_shows.jpg' '#111827' '#020617' '#38BDF8' 'tv_stage'

Write-Output 'Generated all iconic show & movie covers!'
