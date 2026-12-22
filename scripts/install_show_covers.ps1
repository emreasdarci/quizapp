param([switch]$Install)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$root = Split-Path $PSScriptRoot
$out = Join-Path $root 'output/covers'
$shows = (Get-Content -Raw -Encoding UTF8 "$root/assets/data/quiz_pack.json" | ConvertFrom-Json).shows
foreach ($folder in 'backup','cards') {
    [IO.Directory]::CreateDirectory("$out/$folder") | Out-Null
}
$codec = [Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object MimeType -eq 'image/jpeg'
$options = [Drawing.Imaging.EncoderParameters]::new(1)
$options.Param[0] = [Drawing.Imaging.EncoderParameter]::new([Drawing.Imaging.Encoder]::Quality,[long]90)
$seen = @{}
$report = foreach ($show in $shows) {
    $id = $show.id
    if ($id -notmatch '^[a-z0-9_]+$' -or $seen.ContainsKey($id) -or $show.coverAsset -ne "assets/images/covers/$id.jpg") {
        throw "Unexpected catalog entry $id"
    }
    $seen[$id] = $true
    $src = "$out/originals/$id.png"
    $card = "$out/cards/$id.jpg"
    $target = "$root/$($show.coverAsset)"
    $backup = "$out/backup/$id.jpg"
    $status = 'pending'
    if (Test-Path -LiteralPath $src) {
        if (!(Test-Path $card) -or (Get-Item $src).LastWriteTimeUtc -gt (Get-Item $card).LastWriteTimeUtc) {
            $img = [Drawing.Image]::FromFile($src)
            $bmp = [Drawing.Bitmap]::new(960,600)
            $g = [Drawing.Graphics]::FromImage($bmp)
            try {
                $ratio = $img.Width / $img.Height
                if ($ratio -lt 1.45 -or $ratio -gt 1.95) { throw "Check framing $id" }
                $scale = [Math]::Max(960 / $img.Width,600 / $img.Height)
                $w = [int]($img.Width * $scale)
                $h = [int]($img.Height * $scale)
                $g.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
                $g.DrawImage($img,[Drawing.Rectangle]::new((960-$w)/2,(600-$h)/2,$w,$h))
                $bmp.Save($card,$codec,$options)
            } finally { $g.Dispose(); $bmp.Dispose(); $img.Dispose() }
        }
        $status = 'ready'
        if ($Install) {
            if ((Test-Path $target) -and !(Test-Path $backup)) { Copy-Item -LiteralPath $target -Destination $backup }
            if (!(Test-Path $target) -or (Get-FileHash $card).Hash -ne (Get-FileHash $target).Hash) {
                Copy-Item -LiteralPath $card -Destination $target
            }
            if ((Get-FileHash $card).Hash -ne (Get-FileHash $target).Hash) { throw "Failed to install $id" }
            $status = 'installed'
        }
    }
    [pscustomobject]@{Id=$id;Title=$show.title.tr;Category=$show.categoryId;Status=$status;Asset=$show.coverAsset}
}
$options.Dispose()
$report | Export-Csv "$out/catalog.csv" -NoTypeInformation -Encoding UTF8
$json = ($report | ConvertTo-Json -Compress).Replace('<','\u003c')
$html = @'
<!doctype html><html lang="tr"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Yapım kapakları</title>
<style>
body{margin:0;background:#171c20;color:#fff7e7;font:16px system-ui}
header{position:sticky;top:0;background:#171c20f5;padding:20px 4vw;display:flex;flex-wrap:wrap;align-items:center;gap:12px}
h1{font:normal 28px Georgia;margin:0 auto 0 0}
select,input{font:inherit;background:#252e35;color:inherit;border:1px solid #55616a;border-radius:6px;padding:9px;max-width:95%}
main{display:grid;grid-template-columns:repeat(auto-fill,minmax(min(265px,100%),1fr));gap:24px 16px;padding:12px 4vw 5vw}
a{color:inherit;text-decoration:none}a:hover{color:#f2b360}
img{display:block;width:100%;aspect-ratio:1.6;border-radius:7px;margin-bottom:8px}
output{color:#f2b360}
</style>
<header><h1>Yapım kapakları</h1><input type="search" placeholder="Yapım ara" aria-label="Yapım ara"><select aria-label="Kategori"><option value="">Tüm kategoriler</option></select><output></output></header>
<main></main>
<script>
const rows=__CATALOG__, names={mystery:'Gizem',imdb_top_100_movies:'IMDb filmleri',imdb_top_100_shows:'IMDb dizileri',turkish_yesilcam_cinema:'Türk sineması',turkish_tv_series:'Türk dizileri',art_house_cinema:'Sanat sineması',bollywood_india:'Bollywood',korean_wave:'Kore yapımları',japanese_anime:'Anime',nostalgic_cartoons:'Nostaljik çizgi diziler'};
const search=document.querySelector('input'), select=document.querySelector('select'), grid=document.querySelector('main');
for(const key of new Set(rows.map(r=>r.Category)))select.add(new Option(names[key]||key,key));
const norm=s=>s.toLocaleLowerCase('tr').normalize('NFD').replace(/[\u0300-\u036f]/g,'').replaceAll('ı','i');
function render(){
 grid.replaceChildren();
 for(const r of rows){
  if(r.Status==='pending'||select.value&&r.Category!==select.value||!norm(r.Title+' '+r.Id).includes(norm(search.value)))continue;
  const a=document.createElement('a'),img=new Image();
  a.href='originals/'+r.Id+'.png';a.target='_blank';a.title=r.Id;
  img.loading='lazy';img.alt='';img.src='cards/'+r.Id+'.jpg';
  a.append(img,r.Title);grid.append(a);
 }
 document.querySelector('output').textContent=grid.childElementCount+' / '+rows.length;
}
search.oninput=select.onchange=render;render()
</script></html>
'@
Set-Content -LiteralPath "$out/index.html" -Value ($html.Replace('__CATALOG__',$json)) -Encoding UTF8
$report | Group-Object Status | Select-Object Name,Count
