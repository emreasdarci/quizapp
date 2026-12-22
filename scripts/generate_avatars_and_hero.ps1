$ErrorActionPreference = 'Stop'
$catalogPath = 'd:\dizi-film-quiz\assets\data\avatars.json'
$avatarDir   = 'd:\dizi-film-quiz\assets\images\avatars'
$coverDir    = 'd:\dizi-film-quiz\assets\images\covers'
New-Item -ItemType Directory -Force -Path $avatarDir | Out-Null

Add-Type -AssemblyName System.Drawing

$csharp = @"
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;

public static class AvatarStudio {
    public static void DrawAvatar(string outPath, string bgHex, string accHex, string prop, string initials, int seed) {
        int s = 256;
        using (var bmp = new Bitmap(s, s, PixelFormat.Format24bppRgb)) {
            using (var g = Graphics.FromImage(bmp)) {
                g.SmoothingMode = SmoothingMode.AntiAlias;
                var c1 = ColorTranslator.FromHtml(bgHex);
                var acc = ColorTranslator.FromHtml(accHex);
                var c2 = Color.FromArgb(10, 12, 18);

                using (var bg = new LinearGradientBrush(new Rectangle(0, 0, s, s), c1, c2, 135f)) {
                    g.FillRectangle(bg, 0, 0, s, s);
                }

                // Luminous radial halo behind character
                using (var halo = new GraphicsPath()) {
                    halo.AddEllipse(24, 18, 208, 208);
                    using (var pgb = new PathGradientBrush(halo)) {
                        pgb.CenterColor = Color.FromArgb(145, acc.R, acc.G, acc.B);
                        pgb.SurroundColors = new[] { Color.FromArgb(0, acc.R, acc.G, acc.B) };
                        g.FillPath(pgb, halo);
                    }
                }

                // Character shoulders/bust
                using (var bodyB = new SolidBrush(Color.FromArgb(235, 22, 26, 38)))
                using (var accB = new SolidBrush(Color.FromArgb(235, acc.R, acc.G, acc.B)))
                using (var skinB = new SolidBrush(PickSkin(prop, seed)))
                using (var darkB = new SolidBrush(Color.FromArgb(235, 16, 18, 26)))
                using (var whiteB = new SolidBrush(Color.FromArgb(240, 248, 250, 252)))
                using (var accPen = new Pen(acc, 6f))
                using (var darkPen = new Pen(Color.FromArgb(230, 12, 14, 20), 4f)) {

                    // Shoulders
                    g.FillEllipse(bodyB, 34, 174, 188, 120);
                    g.DrawArc(accPen, 34, 174, 188, 120, 195, 150);

                    // Head shape (square for SpongeBob, round for others)
                    if (prop == "sponge") {
                        g.FillRectangle(accB, 76, 68, 104, 108);
                        g.DrawRectangle(darkPen, 76, 68, 104, 108);
                    } else {
                        g.FillEllipse(skinB, 76, 66, 104, 112);
                        g.DrawEllipse(darkPen, 76, 66, 104, 112);
                    }

                    // Character-specific iconic props & silhouettes!
                    if (prop == "cat_mask" || prop == "bat_cowl" || prop == "cat_ears") {
                        var leftEar = new[] { new Point(78, 94), new Point(84, 38), new Point(116, 74) };
                        var rightEar = new[] { new Point(178, 94), new Point(172, 38), new Point(140, 74) };
                        var earB = (prop == "cat_ears") ? accB : darkB;
                        g.FillPolygon(earB, leftEar);
                        g.FillPolygon(earB, rightEar);
                        if (prop == "cat_mask" || prop == "bat_cowl") {
                            g.FillEllipse(darkB, 76, 66, 104, 88);
                            g.FillEllipse(accB, 96, 104, 22, 11);
                            g.FillEllipse(accB, 138, 104, 22, 11);
                        }
                    } else if (prop == "pikachu" || prop == "bunny_ears") {
                        int earH = prop == "bunny_ears" ? 72 : 58;
                        g.FillEllipse(accB, 80, 74 - earH, 26, earH + 10);
                        g.FillEllipse(accB, 150, 74 - earH, 26, earH + 10);
                    } else if (prop == "mouse_ears") {
                        g.FillEllipse(accB, 56, 46, 48, 48);
                        g.FillEllipse(accB, 152, 46, 48, 48);
                    } else if (prop == "yoda_ears") {
                        g.FillPolygon(accB, new[] { new Point(76, 110), new Point(22, 92), new Point(74, 132) });
                        g.FillPolygon(accB, new[] { new Point(180, 110), new Point(234, 92), new Point(182, 132) });
                    } else if (prop == "crown") {
                        var cr = new[] {
                            new Point(82, 74), new Point(78, 36), new Point(106, 56),
                            new Point(128, 26), new Point(150, 56), new Point(178, 36), new Point(174, 74)
                        };
                        g.FillPolygon(accB, cr);
                    } else if (prop == "heisenberg" || prop == "fedora" || prop == "cowboy" || prop == "straw_hat") {
                        var hatB = (prop == "straw_hat") ? accB : darkB;
                        g.FillRectangle(hatB, 50, 68, 156, 14);
                        g.FillRectangle(hatB, 80, 34, 96, 36);
                        g.FillRectangle(accB, 80, 60, 96, 8);
                    } else if (prop == "wizard_hat" || prop == "smurf_red" || prop == "smurf_white") {
                        var hB = prop == "smurf_white" ? whiteB : accB;
                        g.FillPolygon(hB, new[] { new Point(66, 78), new Point(128, 18), new Point(190, 78) });
                    } else if (prop == "vader" || prop == "mando" || prop == "helmet") {
                        g.FillEllipse(darkB, 64, 52, 128, 132);
                        g.FillRectangle(accB, 88, 108, 80, 14);
                        if (prop == "mando") g.FillRectangle(accB, 121, 108, 14, 56);
                    } else if (prop == "spiky_hair") {
                        g.FillPolygon(accB, new[] {
                            new Point(74, 86), new Point(64, 44), new Point(98, 60),
                            new Point(128, 26), new Point(158, 60), new Point(192, 44), new Point(182, 86)
                        });
                    } else if (prop == "headband" || prop == "ninja_mask") {
                        g.FillRectangle(accB, 74, prop == "ninja_mask" ? 96 : 74, 108, 22);
                    } else if (prop == "flat_cap" || prop == "cap" || prop == "beanie") {
                        g.FillPie(accB, 72, 44, 112, 64, 180, 180);
                        if (prop != "beanie") g.FillRectangle(darkB, 72, 72, 124, 10);
                    }

                    // Eyes & expressions (skip full helmets/masks that drew their own eyes)
                    if (prop != "cat_mask" && prop != "bat_cowl" && prop != "vader" && prop != "mando" && prop != "helmet") {
                        if (prop == "sunglasses" || prop == "round_shades" || prop == "heisenberg" || prop == "visor" || prop == "blindfold") {
                            g.FillRectangle(darkB, 86, 102, 36, 20);
                            g.FillRectangle(darkB, 134, 102, 36, 20);
                            g.DrawLine(darkPen, 122, 110, 134, 110);
                            if (prop == "visor" || prop == "blindfold") g.FillRectangle(accB, 84, 102, 88, 18);
                        } else if (prop == "laser_eyes") {
                            g.FillEllipse(accB, 96, 106, 18, 14);
                            g.FillEllipse(accB, 142, 106, 18, 14);
                        } else {
                            g.FillEllipse(darkB, 98, 108, 14, 14);
                            g.FillEllipse(darkB, 144, 108, 14, 14);
                            g.FillEllipse(whiteB, 101, 110, 5, 5);
                            g.FillEllipse(whiteB, 147, 110, 5, 5);
                        }

                        if (prop == "glasses_beard" || prop == "glasses_tie") {
                            g.DrawRectangle(accPen, 88, 100, 34, 24);
                            g.DrawRectangle(accPen, 134, 100, 34, 24);
                        }
                        if (prop == "mustache" || prop == "heisenberg") {
                            g.FillRectangle(darkB, 106, 136, 44, 11);
                        }
                        if (prop == "joker") {
                            g.DrawArc(new Pen(Color.FromArgb(240, 239, 68, 68), 6f), 96, 128, 64, 34, 15, 150);
                        } else {
                            g.DrawArc(darkPen, 108, 134, 40, 22, 20, 140);
                        }
                    }

                    // Accent collar / stripes / tie
                    if (prop == "stripes") {
                        for (int x = 62; x <= 194; x += 22) g.DrawLine(accPen, x, 190, x, 256);
                    } else if (prop == "suit_tie" || prop == "glasses_tie" || prop == "rose_suit") {
                        g.FillPolygon(accB, new[] { new Point(128, 186), new Point(118, 228), new Point(128, 246), new Point(138, 228) });
                    } else if (prop == "bowtie") {
                        g.FillPolygon(accB, new[] { new Point(104, 186), new Point(128, 198), new Point(104, 210) });
                        g.FillPolygon(accB, new[] { new Point(152, 186), new Point(128, 198), new Point(152, 210) });
                    }
                }
            }
            bmp.Save(outPath, ImageFormat.Jpeg);
        }
    }

    private static Color PickSkin(string prop, int seed) {
        if (prop == "smurf_red" || prop == "smurf_white") return Color.FromArgb(56, 189, 248);
        if (prop == "yoda_ears") return Color.FromArgb(134, 239, 172);
        if (prop == "pikachu") return Color.FromArgb(250, 204, 21);
        if (prop == "joker") return Color.FromArgb(241, 245, 249);
        if (prop == "ninja_mask") return Color.FromArgb(74, 222, 128);
        Color[] tones = {
            Color.FromArgb(245, 214, 186),
            Color.FromArgb(232, 190, 155),
            Color.FromArgb(214, 168, 132),
            Color.FromArgb(248, 224, 202)
        };
        return tones[seed % tones.Length];
    }

    // Panoramic Hero Banner collage from 4 stylized local show covers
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
                        int sw = (int)(img.Width * sc);
                        int sh = (int)(img.Height * sc);
                        g.DrawImage(img, slot.X + (slot.Width - sw) / 2, slot.Y + (slot.Height - sh) / 2, sw, sh);
                        g.ResetClip();
                    }
                }
                // Deep purple/indigo cinematic left-to-right gradient scrim
                using (var br = new LinearGradientBrush(
                    new Rectangle(0, 0, w, h),
                    Color.FromArgb(228, 30, 27, 75),
                    Color.FromArgb(145, 76, 29, 149),
                    15f)) {
                    g.FillRectangle(br, 0, 0, w, h);
                }
            }
            bmp.Save(outPath, ImageFormat.Jpeg);
        }
    }
}
"@

Add-Type -TypeDefinition $csharp -ReferencedAssemblies System.Drawing

$avatars = Get-Content -Raw -Encoding UTF8 $catalogPath | ConvertFrom-Json
$count = 0
foreach ($av in $avatars) {
  $outFile = Join-Path $avatarDir "$($av.id).jpg"
  [AvatarStudio]::DrawAvatar($outFile, [string]$av.c1, [string]$av.acc, [string]$av.prop, [string]$av.name, $count)
  $count++
}

# Build panoramic Hero Banner from 4 stylized local covers
$heroSources = @(
  (Join-Path $coverDir 'show_001.jpg'),
  (Join-Path $coverDir 'tr_005.jpg'),
  (Join-Path $coverDir 'movie_003.jpg'),
  (Join-Path $coverDir 'show_012.jpg')
)
[AvatarStudio]::BuildHeroBanner([string[]]$heroSources, (Join-Path $coverDir 'hero_banner.jpg'))

Write-Output "Generated $count character avatars + hero_banner.jpg!"
