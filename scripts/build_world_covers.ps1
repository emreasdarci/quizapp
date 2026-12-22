$ErrorActionPreference = 'Stop'
$dstDir = 'd:\dizi-film-quiz\assets\images\covers'
Add-Type -AssemblyName System.Drawing

function New-CatPoster {
  param([string]$File, [string]$Bg1, [string]$Bg2, [string]$Acc, [string]$Motif)
  $w = 640; $h = 360
  $bmp = New-Object System.Drawing.Bitmap($w, $h)
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias

  $c1 = [System.Drawing.ColorTranslator]::FromHtml($Bg1)
  $c2 = [System.Drawing.ColorTranslator]::FromHtml($Bg2)
  $acc = [System.Drawing.ColorTranslator]::FromHtml($Acc)

  $rect = New-Object System.Drawing.Rectangle(0, 0, $w, $h)
  $bg = New-Object System.Drawing.Drawing2D.LinearGradientBrush($rect, $c1, $c2, 135)
  $g.FillRectangle($bg, $rect)

  $halo = New-Object System.Drawing.Drawing2D.GraphicsPath
  $halo.AddEllipse(120, -60, 400, 400)
  $pgb = New-Object System.Drawing.Drawing2D.PathGradientBrush($halo)
  $pgb.CenterColor = [System.Drawing.Color]::FromArgb(145, $acc.R, $acc.G, $acc.B)
  $pgb.SurroundColors = @([System.Drawing.Color]::FromArgb(0, $acc.R, $acc.G, $acc.B))
  $g.FillPath($pgb, $halo)

  $accBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(230, $acc.R, $acc.G, $acc.B))
  $softAcc = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(95, $acc.R, $acc.G, $acc.B))
  $dark = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(220, 10, 12, 18))
  $accPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(230, $acc.R, $acc.G, $acc.B), 6)

  switch ($Motif) {
    'yesilcam' {
      # Classic clapperboard + warm sepia cinema beam
      $g.FillRectangle($dark, 210, 135, 220, 140)
      $g.DrawRectangle($accPen, 210, 135, 220, 140)
      $g.FillRectangle($accBrush, 210, 105, 220, 30)
      for ($i = 0; $i -lt 5; $i++) {
        $pts = [System.Drawing.Point[]]@(
          (New-Object System.Drawing.Point((225 + ($i * 42)), 105)),
          (New-Object System.Drawing.Point((245 + ($i * 42)), 105)),
          (New-Object System.Drawing.Point((230 + ($i * 42)), 135)),
          (New-Object System.Drawing.Point((210 + ($i * 42)), 135))
        )
        $g.FillPolygon($dark, $pts)
      }
    }
    'bollywood' {
      # Ornate mandala / lotus sunburst
      for ($r = 0; $r -lt 12; $r++) {
        $ang = $r * 30 * [Math]::PI / 180
        $cx = 320 + [int]([Math]::Cos($ang) * 72)
        $cy = 180 + [int]([Math]::Sin($ang) * 72)
        $g.FillEllipse($softAcc, $cx - 28, $cy - 28, 56, 56)
      }
      $g.FillEllipse($accBrush, 282, 142, 76, 76)
      $g.FillEllipse($dark, 298, 158, 44, 44)
    }
    'korean' {
      # Squid-style geometric circle + triangle + square neon emblems
      $g.DrawEllipse($accPen, 165, 135, 90, 90)
      $tri = [System.Drawing.Point[]]@(
        (New-Object System.Drawing.Point(320, 132)),
        (New-Object System.Drawing.Point(370, 225)),
        (New-Object System.Drawing.Point(270, 225))
      )
      $g.DrawPolygon($accPen, $tri)
      $g.DrawRectangle($accPen, 390, 135, 90, 90)
    }
    'anime' {
      # Torii gate + glowing rising sun
      $g.FillEllipse($softAcc, 240, 85, 160, 160)
      $g.FillRectangle($accBrush, 210, 120, 220, 18)
      $g.FillRectangle($accBrush, 232, 155, 176, 12)
      $g.FillRectangle($accBrush, 250, 135, 18, 135)
      $g.FillRectangle($accBrush, 372, 135, 18, 135)
    }
    'cartoons' {
      # Retro CRT TV with rabbit-ear antennas & playful star
      $g.DrawLine($accPen, 280, 105, 245, 62)
      $g.DrawLine($accPen, 360, 105, 395, 62)
      $g.FillRectangle($dark, 205, 105, 230, 165)
      $g.DrawRectangle($accPen, 205, 105, 230, 165)
      $g.FillEllipse($softAcc, 228, 125, 150, 125)
      $g.FillEllipse($accBrush, 394, 140, 22, 22)
      $g.FillEllipse($accBrush, 394, 178, 22, 22)
    }
    'romance' {
      # Glowing minimalist heart emblem
      $g.FillEllipse($accBrush, 252, 118, 76, 76)
      $g.FillEllipse($accBrush, 312, 118, 76, 76)
      $hpts = [System.Drawing.Point[]]@(
        (New-Object System.Drawing.Point(255, 168)),
        (New-Object System.Drawing.Point(385, 168)),
        (New-Object System.Drawing.Point(320, 258))
      )
      $g.FillPolygon($accBrush, $hpts)
    }
  }

  $accPen.Dispose(); $dark.Dispose(); $softAcc.Dispose(); $accBrush.Dispose()
  $pgb.Dispose(); $halo.Dispose(); $bg.Dispose(); $g.Dispose()
  $bmp.Save((Join-Path $dstDir $File), [System.Drawing.Imaging.ImageFormat]::Jpeg)
  $bmp.Dispose()
}

New-CatPoster 'cat_yesilcam.jpg'  '#2A1B0E' '#09090B' '#F59E0B' 'yesilcam'
New-CatPoster 'cat_bollywood.jpg' '#3B0A2A' '#09090B' '#F97316' 'bollywood'
New-CatPoster 'cat_korean.jpg'    '#29091A' '#09090B' '#EC4899' 'korean'
New-CatPoster 'cat_anime.jpg'     '#1E0B2E' '#09090B' '#FB7185' 'anime'
New-CatPoster 'cat_cartoons.jpg'  '#0C2A3E' '#09090B' '#38BDF8' 'cartoons'
New-CatPoster 'cat_romance.jpg'   '#2E0B1E' '#09090B' '#F43F5E' 'romance'
Write-Output 'Generated 6 new category covers.'
