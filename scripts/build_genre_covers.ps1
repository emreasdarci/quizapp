$ErrorActionPreference = 'Stop'
$dstDir = 'd:\dizi-film-quiz\assets\images\covers'
Add-Type -AssemblyName System.Drawing

function New-GenreCover {
  param([string]$File, [string]$C1, [string]$C2, [string]$Acc)
  $w = 640; $h = 360
  $bmp = New-Object System.Drawing.Bitmap($w, $h)
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias

  $rect = New-Object System.Drawing.Rectangle(0, 0, $w, $h)
  $col1 = [System.Drawing.ColorTranslator]::FromHtml($C1)
  $col2 = [System.Drawing.ColorTranslator]::FromHtml($C2)
  $colA = [System.Drawing.ColorTranslator]::FromHtml($Acc)

  $bg = New-Object System.Drawing.Drawing2D.LinearGradientBrush($rect, $col1, $col2, 135)
  $g.FillRectangle($bg, $rect)

  $path = New-Object System.Drawing.Drawing2D.GraphicsPath
  $path.AddEllipse(100, -80, 440, 440)
  $pgb = New-Object System.Drawing.Drawing2D.PathGradientBrush($path)
  $pgb.CenterColor = [System.Drawing.Color]::FromArgb(140, $colA.R, $colA.G, $colA.B)
  $pgb.SurroundColors = @([System.Drawing.Color]::FromArgb(0, $colA.R, $colA.G, $colA.B))
  $g.FillPath($pgb, $path)

  # Subtle film-frame lines
  $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(35, 255, 255, 255), 2)
  $g.DrawLine($pen, 0, 48, $w, 48)
  $g.DrawLine($pen, 0, $h - 48, $w, $h - 48)

  $pen.Dispose(); $pgb.Dispose(); $path.Dispose(); $bg.Dispose(); $g.Dispose()
  $bmp.Save((Join-Path $dstDir $File), [System.Drawing.Imaging.ImageFormat]::Jpeg)
  $bmp.Dispose()
}

New-GenreCover 'genre_scifi.jpg'   '#082F49' '#020617' '#38BDF8'
New-GenreCover 'genre_fantasy.jpg' '#2E1065' '#09090B' '#C084FC'
New-GenreCover 'genre_crime.jpg'   '#270B14' '#09090B' '#F43F5E'
New-GenreCover 'genre_drama.jpg'   '#1E1B4B' '#09090B' '#F59E0B'
New-GenreCover 'genre_comedy.jpg'  '#14291E' '#09090B' '#34D399'
New-GenreCover 'genre_mystery.jpg' '#0F172A' '#020617' '#818CF8'
Write-Output 'Generated 6 genre covers.'
