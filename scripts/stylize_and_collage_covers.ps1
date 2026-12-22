$ErrorActionPreference = 'Stop'
$rawDir   = 'd:\dizi-film-quiz\scripts\_verified_posters'
$dstDir   = 'd:\dizi-film-quiz\assets\images\covers'
$packPath = 'd:\dizi-film-quiz\assets\data\quiz_pack.json'

Add-Type -AssemblyName System.Drawing

$csharp = @"
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;

public static class CoverStudio {
    public static void StylizeToCover(string srcPath, string dstPath, int targetW, int targetH) {
        using (var src = new Bitmap(srcPath)) {
            using (var resized = new Bitmap(targetW, targetH, PixelFormat.Format24bppRgb)) {
                using (var g = Graphics.FromImage(resized)) {
                    g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                    g.SmoothingMode = SmoothingMode.HighQuality;
                    float scale = Math.Max((float)targetW / src.Width, (float)targetH / src.Height);
                    int sw = (int)(src.Width * scale);
                    int sh = (int)(src.Height * scale);
                    int ox = (targetW - sw) / 2;
                    int oy = (int)((targetH - sh) * 0.22f);
                    g.DrawImage(src, ox, oy, sw, sh);
                }

                var rect = new Rectangle(0, 0, targetW, targetH);
                var data = resized.LockBits(rect, ImageLockMode.ReadWrite, PixelFormat.Format24bppRgb);
                int stride = data.Stride;
                int bytes = stride * targetH;
                byte[] buf = new byte[bytes];
                byte[] outBuf = new byte[bytes];
                Marshal.Copy(data.Scan0, buf, 0, bytes);

                int[] kx = { -1, 0, 1, -2, 0, 2, -1, 0, 1 };
                int[] ky = { -1, -2, -1, 0, 0, 0, 1, 2, 1 };

                for (int y = 0; y < targetH; y++) {
                    for (int x = 0; x < targetW; x++) {
                        int idx = y * stride + x * 3;
                        if (x == 0 || y == 0 || x == targetW - 1 || y == targetH - 1) {
                            outBuf[idx] = buf[idx];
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
                                sumB += nb; sumG += ng; sumR += nr;
                                int lum = (nr * 30 + ng * 59 + nb * 11) / 100;
                                gx += lum * kx[k];
                                gy += lum * ky[k];
                                k++;
                            }
                        }

                        double r = sumR / 9.0;
                        double gCol = sumG / 9.0;
                        double b = sumB / 9.0;

                        double avg = (r + gCol + b) / 3.0;
                        r = avg + (r - avg) * 1.28;
                        gCol = avg + (gCol - avg) * 1.28;
                        b = avg + (b - avg) * 1.28;

                        double step = 36.0;
                        r = Math.Round(r / step) * step;
                        gCol = Math.Round(gCol / step) * step;
                        b = Math.Round(b / step) * step;

                        int edge = Math.Abs(gx) + Math.Abs(gy);
                        if (edge > 165) {
                            double df = edge > 260 ? 0.35 : 0.62;
                            r *= df; gCol *= df; b *= df;
                        }

                        outBuf[idx]     = (byte)Math.Max(0, Math.Min(255, (int)b));
                        outBuf[idx + 1] = (byte)Math.Max(0, Math.Min(255, (int)gCol));
                        outBuf[idx + 2] = (byte)Math.Max(0, Math.Min(255, (int)r));
                    }
                }

                Marshal.Copy(outBuf, 0, data.Scan0, bytes);
                resized.UnlockBits(data);
                resized.Save(dstPath, ImageFormat.Jpeg);
            }
        }
    }

    // 2x2 stylized poster collage for Category Covers so Categories match Show/Movie cover style!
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
                    new Rectangle(halfW + gap, 0, halfW - gap, halfH - gap),
                    new Rectangle(0, halfH + gap, halfW - gap, halfH - gap),
                    new Rectangle(halfW + gap, halfH + gap, halfW - gap, halfH - gap)
                };

                for (int i = 0; i < 4 && i < imgPaths.Length; i++) {
                    if (!System.IO.File.Exists(imgPaths[i])) continue;
                    using (var tile = new Bitmap(imgPaths[i])) {
                        var slot = slots[i];
                        g.SetClip(slot);
                        float scale = Math.Max((float)slot.Width / tile.Width, (float)slot.Height / tile.Height);
                        int sw = (int)(tile.Width * scale);
                        int sh = (int)(tile.Height * scale);
                        int ox = slot.X + (slot.Width - sw) / 2;
                        int oy = slot.Y + (slot.Height - sh) / 2;
                        g.DrawImage(tile, ox, oy, sw, sh);
                        g.ResetClip();
                    }
                }

                // Subtle cinema vignette overlay
                using (var br = new LinearGradientBrush(
                    new Rectangle(0, 0, targetW, targetH),
                    Color.FromArgb(30, 10, 12, 18),
                    Color.FromArgb(145, 10, 12, 18),
                    90f)) {
                    g.FillRectangle(br, 0, 0, targetW, targetH);
                }
            }
            canvas.Save(dstPath, ImageFormat.Jpeg);
        }
    }
}
"@

Add-Type -TypeDefinition $csharp -ReferencedAssemblies System.Drawing

# 1) Stylize all verified downloaded posters into assets/images/covers/<id>.jpg
$files = Get-ChildItem $rawDir -Filter '*.img' -ErrorAction SilentlyContinue
$ok = 0; $err = 0
foreach ($f in $files) {
  $id = [System.IO.Path]::GetFileNameWithoutExtension($f.Name)
  $outPath = Join-Path $dstDir "$id.jpg"
  try {
    [CoverStudio]::StylizeToCover($f.FullName, $outPath, 480, 270)
    $ok++
  } catch {
    $err++
  }
}
Write-Output "Stylized $ok verified show/movie covers (errors=$err)."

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

  # Prefer verified real posters from this category for the 2x2 collage!
  $matching = @($pack.shows | Where-Object { $_.allCategoryKeys -contains $catId })
  $preferred = @($matching | Where-Object { $verifiedIds.ContainsKey([string]$_.id) })
  $pool = if ($preferred.Count -ge 4) { $preferred } else { $matching }

  $pickedPaths = @()
  for ($i = 0; $i -lt 4 -and $i -lt $pool.Count; $i++) {
    $p = Join-Path $dstDir ("$($pool[$i].id).jpg")
    if (Test-Path $p) { $pickedPaths += $p }
  }

  if ($pickedPaths.Count -gt 0) {
    [CoverStudio]::BuildCategoryCollage([string[]]$pickedPaths, $catOut, 640, 360)
    $catCount++
  }
}

Write-Output "Built $catCount matching 2x2 stylized category collage covers!"
