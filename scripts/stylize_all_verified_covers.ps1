$ErrorActionPreference = 'Stop'
$rawDir   = 'd:\dizi-film-quiz\scripts\_tmp_verified_posters'
$dstDir   = 'd:\dizi-film-quiz\assets\images\covers'
$packPath = 'd:\dizi-film-quiz\assets\data\quiz_pack.json'

Add-Type -AssemblyName System.Drawing

$csharp = @"
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;

public static class CoverStudioV2 {
    private static ImageCodecInfo GetJpegEncoder() {
        foreach (var codec in ImageCodecInfo.GetImageDecoders()) {
            if (codec.FormatID == ImageFormat.Jpeg.Guid) return codec;
        }
        return null;
    }

    private static void SaveJpeg(Bitmap bmp, string dstPath, long quality) {
        var enc = GetJpegEncoder();
        if (enc == null) {
            bmp.Save(dstPath, ImageFormat.Jpeg);
            return;
        }
        using (var ep = new EncoderParameters(1)) {
            ep.Param[0] = new EncoderParameter(Encoder.Quality, quality);
            bmp.Save(dstPath, enc, ep);
        }
    }

    public static void StylizeToCover(string srcPath, string dstPath, int targetW, int targetH, float customYBias) {
        using (var src = new Bitmap(srcPath)) {
            using (var resized = new Bitmap(targetW, targetH, PixelFormat.Format24bppRgb)) {
                using (var g = Graphics.FromImage(resized)) {
                    g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                    g.SmoothingMode = SmoothingMode.HighQuality;
                    g.PixelOffsetMode = PixelOffsetMode.HighQuality;

                    float scale = Math.Max((float)targetW / src.Width, (float)targetH / src.Height);
                    int sw = (int)Math.Round(src.Width * scale);
                    int sh = (int)Math.Round(src.Height * scale);
                    int ox = (targetW - sw) / 2;
                    // For portrait posters cropped to 16:9, anchor near upper-third (0.18) unless customYBias >= 0 is specified
                    float yBias = (customYBias >= 0f) ? customYBias : ((src.Height > src.Width) ? 0.18f : 0.50f);
                    int oy = (int)Math.Round((targetH - sh) * yBias);
                    g.DrawImage(src, ox, oy, sw, sh);
                }

                var rect = new Rectangle(0, 0, targetW, targetH);
                var data = resized.LockBits(rect, ImageLockMode.ReadWrite, PixelFormat.Format24bppRgb);
                int stride = data.Stride;
                int bytes = stride * targetH;
                byte[] buf = new byte[bytes];
                byte[] outBuf = new byte[bytes];
                Marshal.Copy(data.Scan0, buf, 0, bytes);

                int[] gw = { 1, 2, 1, 2, 4, 2, 1, 2, 1 };
                int[] kx = { -1, 0, 1, -2, 0, 2, -1, 0, 1 };
                int[] ky = { -1, -2, -1, 0, 0, 0, 1, 2, 1 };

                for (int y = 0; y < targetH; y++) {
                    for (int x = 0; x < targetW; x++) {
                        int idx = y * stride + x * 3;
                        if (x == 0 || y == 0 || x == targetW - 1 || y == targetH - 1) {
                            outBuf[idx]     = buf[idx];
                            outBuf[idx + 1] = buf[idx + 1];
                            outBuf[idx + 2] = buf[idx + 2];
                            continue;
                        }

                        int sumB = 0, sumG = 0, sumR = 0;
                        int gx = 0, gy = 0;
                        int k = 0;

                        for (int dy = -1; dy <= 1; dy++) {
                            int row = (y + dy) * stride;
                            for (int dx = -1; dx <= 1; dx++) {
                                int nIdx = row + (x + dx) * 3;
                                int nb = buf[nIdx];
                                int ng = buf[nIdx + 1];
                                int nr = buf[nIdx + 2];
                                int w = gw[k];
                                sumB += nb * w;
                                sumG += ng * w;
                                sumR += nr * w;
                                int lum = (nr * 30 + ng * 59 + nb * 11) / 100;
                                gx += lum * kx[k];
                                gy += lum * ky[k];
                                k++;
                            }
                        }

                        double r = sumR / 16.0;
                        double gCol = sumG / 16.0;
                        double b = sumB / 16.0;

                        // Subtle saturation boost for vibrant cel-shaded look
                        double avg = (r + gCol + b) / 3.0;
                        r = avg + (r - avg) * 1.24;
                        gCol = avg + (gCol - avg) * 1.24;
                        b = avg + (b - avg) * 1.24;

                        // Clean cel-shaded color quantization (preserves facial features)
                        double step = 28.0;
                        r = Math.Round(r / step) * step;
                        gCol = Math.Round(gCol / step) * step;
                        b = Math.Round(b / step) * step;

                        // Crisp cel ink outlines
                        int edge = Math.Abs(gx) + Math.Abs(gy);
                        if (edge > 175) {
                            double df = edge > 280 ? 0.38 : 0.62;
                            r *= df;
                            gCol *= df;
                            b *= df;
                        }

                        outBuf[idx]     = (byte)Math.Max(0, Math.Min(255, (int)b));
                        outBuf[idx + 1] = (byte)Math.Max(0, Math.Min(255, (int)gCol));
                        outBuf[idx + 2] = (byte)Math.Max(0, Math.Min(255, (int)r));
                    }
                }

                Marshal.Copy(outBuf, 0, data.Scan0, bytes);
                resized.UnlockBits(data);
                SaveJpeg(resized, dstPath, 90L);
            }
        }
    }

    public static void BuildCategoryCollage(string[] imgPaths, string dstPath, int targetW, int targetH) {
        using (var canvas = new Bitmap(targetW, targetH, PixelFormat.Format24bppRgb)) {
            using (var g = Graphics.FromImage(canvas)) {
                g.Clear(Color.FromArgb(13, 14, 18));
                g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                g.SmoothingMode = SmoothingMode.AntiAlias;

                int halfW = targetW / 2;
                int halfH = targetH / 2;
                int gap = 3;

                Rectangle[] slots = {
                    new Rectangle(0, 0, halfW - gap, halfH - gap),
                    new Rectangle(halfW + gap, 0, targetW - (halfW + gap), halfH - gap),
                    new Rectangle(0, halfH + gap, halfW - gap, targetH - (halfH + gap)),
                    new Rectangle(halfW + gap, halfH + gap, targetW - (halfW + gap), targetH - (halfH + gap))
                };

                for (int i = 0; i < 4 && i < imgPaths.Length; i++) {
                    if (!System.IO.File.Exists(imgPaths[i])) continue;
                    using (var tile = new Bitmap(imgPaths[i])) {
                        var slot = slots[i];
                        g.SetClip(slot);
                        float scale = Math.Max((float)slot.Width / tile.Width, (float)slot.Height / tile.Height);
                        int sw = (int)Math.Round(tile.Width * scale);
                        int sh = (int)Math.Round(tile.Height * scale);
                        int ox = slot.X + (slot.Width - sw) / 2;
                        int oy = slot.Y + (slot.Height - sh) / 2;
                        g.DrawImage(tile, ox, oy, sw, sh);
                        g.ResetClip();
                    }
                }

                using (var br = new LinearGradientBrush(
                    new Rectangle(0, 0, targetW, targetH),
                    Color.FromArgb(25, 10, 12, 18),
                    Color.FromArgb(145, 10, 12, 18),
                    90f)) {
                    g.FillRectangle(br, 0, 0, targetW, targetH);
                }
            }
            SaveJpeg(canvas, dstPath, 90L);
        }
    }

    public static void BuildHeroBanner(string[] srcPaths, string outPath) {
        int w = 1200, h = 360;
        using (var bmp = new Bitmap(w, h, PixelFormat.Format24bppRgb)) {
            using (var g = Graphics.FromImage(bmp)) {
                g.Clear(Color.FromArgb(18, 15, 38));
                g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                int panelW = w / 4;
                for (int i = 0; i < 4 && i < srcPaths.Length; i++) {
                    if (!System.IO.File.Exists(srcPaths[i])) continue;
                    using (var img = new Bitmap(srcPaths[i])) {
                        var slot = new Rectangle(i * panelW, 0, panelW, h);
                        g.SetClip(slot);
                        float sc = Math.Max((float)slot.Width / img.Width, (float)slot.Height / img.Height);
                        int sw = (int)Math.Round(img.Width * sc);
                        int sh = (int)Math.Round(img.Height * sc);
                        g.DrawImage(img, slot.X + (slot.Width - sw) / 2, slot.Y + (slot.Height - sh) / 2, sw, sh);
                        g.ResetClip();
                    }
                }
                using (var br = new LinearGradientBrush(
                    new Rectangle(0, 0, w, h),
                    Color.FromArgb(220, 30, 27, 75),
                    Color.FromArgb(135, 76, 29, 149),
                    15f)) {
                    g.FillRectangle(br, 0, 0, w, h);
                }
            }
            SaveJpeg(bmp, outPath, 90L);
        }
    }
}
"@

Add-Type -TypeDefinition $csharp -ReferencedAssemblies System.Drawing

# Custom vertical crop overrides for posters whose subjects/titles sit in the center or lower half
$customBias = @{
  'show_043'  = 0.78
  'movie_012' = 0.72
  'show_050'  = 0.68
  'art_010'   = 0.56
  'tr_004'    = 0.48
}

# 1) Stylize all verified downloaded posters in $rawDir into assets/images/covers/<id>.jpg
$files = Get-ChildItem $rawDir -Filter '*.img' | Sort-Object Name
$ok = 0; $err = 0; $errIds = @()
foreach ($f in $files) {
  $id = [System.IO.Path]::GetFileNameWithoutExtension($f.Name)
  $outPath = Join-Path $dstDir "$id.jpg"
  $bias = if ($customBias.ContainsKey($id)) { [float]$customBias[$id] } else { [float]-1.0 }
  try {
    [CoverStudioV2]::StylizeToCover($f.FullName, $outPath, 480, 270, $bias)
    $ok++
  } catch {
    $err++
    $errIds += "$id ($($_.Exception.Message))"
  }
}
Write-Output "Stylized $ok verified show/movie covers (errors=$err)."
if ($err -gt 0) {
  Write-Output "Errors: $($errIds -join '; ')"
  exit 1
}

# 2) Build matching 2x2 stylized poster collage for EVERY ONE of the 16 categories!
$pack = Get-Content -Raw -Encoding UTF8 $packPath | ConvertFrom-Json
$verifiedIds = @{}
foreach ($f in $files) {
  $verifiedIds[[System.IO.Path]::GetFileNameWithoutExtension($f.Name)] = $true
}

$catCount = 0
foreach ($cat in $pack.categories) {
  $catId = [string]$cat.id
  $catOut = Join-Path 'd:\dizi-film-quiz' ($cat.coverAsset -replace '/', '\')

  $matching = @($pack.shows | Where-Object { $_.allCategoryKeys -contains $catId })
  $preferred = @($matching | Where-Object { $verifiedIds.ContainsKey([string]$_.id) })
  $pool = if ($preferred.Count -ge 4) { $preferred } else { $matching }

  $pickedPaths = @()
  for ($i = 0; $i -lt $pool.Count -and $pickedPaths.Count -lt 4; $i++) {
    $p = Join-Path $dstDir ("$($pool[$i].id).jpg")
    if (Test-Path $p) { $pickedPaths += $p }
  }

  if ($pickedPaths.Count -gt 0) {
    [CoverStudioV2]::BuildCategoryCollage([string[]]$pickedPaths, $catOut, 640, 360)
    $catCount++
    Write-Output "  Category $catId -> $($cat.coverAsset) ($($pickedPaths.Count) tiles)"
  }
}
Write-Output "Built $catCount matching 2x2 stylized category collage covers!"

# 3) Rebuild hero_banner.jpg from 4 verified iconic covers
$heroSources = @(
  (Join-Path $dstDir 'show_001.jpg'),
  (Join-Path $dstDir 'tr_002.jpg'),
  (Join-Path $dstDir 'movie_003.jpg'),
  (Join-Path $dstDir 'show_012.jpg')
)
[CoverStudioV2]::BuildHeroBanner([string[]]$heroSources, (Join-Path $dstDir 'hero_banner.jpg'))
Write-Output "Rebuilt hero_banner.jpg from 4 verified covers!"
