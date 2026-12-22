$ErrorActionPreference = 'Stop'
$rawDir = 'd:\dizi-film-quiz\scripts\_raw_posters'
$dstDir = 'd:\dizi-film-quiz\assets\images\covers'

Add-Type -AssemblyName System.Drawing

# Compile a fast C# cel-shading / anime-poster stylizer using LockBits!
$csharp = @"
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;

public static class AnimeStylizer {
    public static void StylizeToCover(string srcPath, string dstPath, int targetW, int targetH) {
        using (var src = new Bitmap(srcPath)) {
            using (var resized = new Bitmap(targetW, targetH, PixelFormat.Format24bppRgb)) {
                using (var g = Graphics.FromImage(resized)) {
                    g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                    g.SmoothingMode = SmoothingMode.HighQuality;
                    // Cover-crop (slightly biased upward so faces/heads stay framed)
                    float scale = Math.Max((float)targetW / src.Width, (float)targetH / src.Height);
                    int sw = (int)(src.Width * scale);
                    int sh = (int)(src.Height * scale);
                    int ox = (targetW - sw) / 2;
                    int oy = (int)((targetH - sh) * 0.25f);
                    g.DrawImage(src, ox, oy, sw, sh);
                }

                var rect = new Rectangle(0, 0, targetW, targetH);
                var data = resized.LockBits(rect, ImageLockMode.ReadWrite, PixelFormat.Format24bppRgb);
                int stride = data.Stride;
                int bytes = stride * targetH;
                byte[] buf = new byte[bytes];
                byte[] outBuf = new byte[bytes];
                Marshal.Copy(data.Scan0, buf, 0, bytes);

                // 1) Light 3x3 painterly smoothing + cel-shading quantization + vibrance boost
                // 2) Sobel edge detection for subtle animated ink outlines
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
                        int[] kx = { -1, 0, 1, -2, 0, 2, -1, 0, 1 };
                        int[] ky = { -1, -2, -1, 0, 0, 0, 1, 2, 1 };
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

                        // Smoothed average
                        double r = sumR / 9.0;
                        double gCol = sumG / 9.0;
                        double b = sumB / 9.0;

                        // Boost saturation (+28%) for animated poster pop
                        double avg = (r + gCol + b) / 3.0;
                        r = avg + (r - avg) * 1.28;
                        gCol = avg + (gCol - avg) * 1.28;
                        b = avg + (b - avg) * 1.28;

                        // Cel-shading soft quantization (7 smooth illustration levels)
                        double step = 38.0;
                        r = Math.Round(r / step) * step;
                        gCol = Math.Round(gCol / step) * step;
                        b = Math.Round(b / step) * step;

                        // Ink outline from Sobel magnitude
                        int edge = Math.Abs(gx) + Math.Abs(gy);
                        if (edge > 165) {
                            double darkFactor = edge > 260 ? 0.35 : 0.62;
                            r *= darkFactor;
                            gCol *= darkFactor;
                            b *= darkFactor;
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
}
"@

Add-Type -TypeDefinition $csharp -ReferencedAssemblies System.Drawing

$files = Get-ChildItem $rawDir -Filter '*.img'
$ok = 0; $err = 0
foreach ($f in $files) {
  $id = [System.IO.Path]::GetFileNameWithoutExtension($f.Name)
  $outPath = Join-Path $dstDir "$id.jpg"
  try {
    [AnimeStylizer]::StylizeToCover($f.FullName, $outPath, 480, 270)
    $ok++
  } catch {
    $err++
  }
}

Write-Output "Stylized $ok covers with cel-shaded animation effect (errors=$err)."
