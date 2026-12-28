param(
    [string]$PublicConfigPath = ''
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot

function Find-Tool([string]$exe, [string[]]$fallbacks) {
    $cmd = Get-Command $exe -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    foreach ($p in $fallbacks) {
        if (Test-Path -LiteralPath $p) { return $p }
    }
    throw "$exe bulunamadi. PATH veya Android Studio / Flutter kurulumunu kontrol edin."
}

$flutter = Find-Tool 'flutter.bat' @('C:\flutter\bin\flutter.bat')
$dart = Find-Tool 'dart.bat' @('C:\flutter\bin\dart.bat')
$jdkFallbacks = @(
    'C:\Program Files\Android\Android Studio\jbr\bin',
    'C:\Program Files\Android\Android Studio\jre\bin'
)
if ($env:JAVA_HOME) { $jdkFallbacks = @((Join-Path $env:JAVA_HOME 'bin')) + $jdkFallbacks }
$keytool = Find-Tool 'keytool.exe' ($jdkFallbacks | ForEach-Object { Join-Path $_ 'keytool.exe' })
$jarsigner = Find-Tool 'jarsigner.exe' ($jdkFallbacks | ForEach-Object { Join-Path $_ 'jarsigner.exe' })

$keyPropsPath = Join-Path $root 'android\key.properties'
$signingDir = Join-Path $env:LOCALAPPDATA 'QuiZapp\Signing'
$defaultKeystore = Join-Path $signingDir 'quizapp-upload.jks'

Write-Host "`n=== 1/5 Android Imzalama Anahtari Kontrolu ===" -ForegroundColor Cyan
if (-not (Test-Path -LiteralPath $keyPropsPath)) {
    New-Item -ItemType Directory -Force -Path $signingDir | Out-Null
    if (-not (Test-Path -LiteralPath $defaultKeystore)) {
        Write-Host "Yükleme anahtari (Upload Keystore) bulunamadi. Yeni bir anahtar olusturulacak:" -ForegroundColor Yellow
        Write-Host "Konum: $defaultKeystore" -ForegroundColor Gray
        $sec1 = Read-Host "Yeni keystore parolasi belirleyin (en az 8 karakter)" -AsSecureString
        $sec2 = Read-Host "Parolayi tekrar girin" -AsSecureString
        $pw1 = ([pscredential]::new('k', $sec1)).GetNetworkCredential().Password
        $pw2 = ([pscredential]::new('k', $sec2)).GetNetworkCredential().Password
        if ($pw1.Length -lt 8 -or $pw1 -ne $pw2) {
            throw "Parolalar eslesmiyor veya 8 karakterden kisa."
        }
        & $keytool -genkeypair -v `
            -keystore $defaultKeystore `
            -storetype JKS `
            -keyalg RSA -keysize 2048 -validity 10000 `
            -alias upload `
            -dname "CN=Emre ASDARCI, O=QuiZapp, C=TR" `
            -storepass $pw1 -keypass $pw1
        if ($LASTEXITCODE -ne 0) { throw "keytool basarisiz oldu." }
    } else {
        Write-Host "Mevcut keystore bulundu: $defaultKeystore" -ForegroundColor Green
        $sec1 = Read-Host "Mevcut keystore parolasini girin" -AsSecureString
        $pw1 = ([pscredential]::new('k', $sec1)).GetNetworkCredential().Password
    }

    $normalizedPath = $defaultKeystore -replace '\\', '/'
    $propsContent = @(
        "storeFile=$normalizedPath",
        "storePassword=$pw1",
        "keyAlias=upload",
        "keyPassword=$pw1"
    ) -join "`n"
    [System.IO.File]::WriteAllText($keyPropsPath, $propsContent, (New-Object System.Text.UTF8Encoding($false)))
    Write-Host "android/key.properties olusturuldu (.gitignore tarafindan korunuyor)." -ForegroundColor Green
    Write-Host "ONEMLI: $defaultKeystore dosyasini ve parolanizi guvenli bir yere yedekleyin!" -ForegroundColor Yellow
} else {
    Write-Host "android/key.properties mevcut." -ForegroundColor Green
}

Push-Location -LiteralPath $root
try {
    Write-Host "`n=== 2/5 KVKK HTML Senkronizasyonu ===" -ForegroundColor Cyan
    & $dart tool/render_privacy.dart
    if ($LASTEXITCODE -ne 0) { throw "render_privacy.dart hatasi." }

    Write-Host "`n=== 3/5 Flutter Analyze & Testler ===" -ForegroundColor Cyan
    & $flutter analyze
    if ($LASTEXITCODE -ne 0) { throw "flutter analyze hatasi." }
    & $flutter test
    if ($LASTEXITCODE -ne 0) { throw "flutter test hatasi." }

    Write-Host "`n=== 4/5 Release App Bundle (.aab) Derlemesi ===" -ForegroundColor Cyan
    $buildArgs = @('build', 'appbundle', '--release')
    $defaultPublicJson = Join-Path (Split-Path -Parent $root) 'quiz-public.json'
    if ($PublicConfigPath -and (Test-Path -LiteralPath $PublicConfigPath)) {
        $buildArgs += "--dart-define-from-file=$PublicConfigPath"
        Write-Host "Canli sunucu tanimi kullaniliyor: $PublicConfigPath" -ForegroundColor Gray
    } elseif (Test-Path -LiteralPath $defaultPublicJson) {
        $buildArgs += "--dart-define-from-file=$defaultPublicJson"
        Write-Host "Canli sunucu tanimi kullaniliyor: $defaultPublicJson" -ForegroundColor Gray
    } else {
        Write-Host "Not: quiz-public.json verilmedi; cevrimdisi mod + Supabase hesaplari aktif olarak derleniyor." -ForegroundColor Gray
    }

    & $flutter @buildArgs
    if ($LASTEXITCODE -ne 0) { throw "flutter build appbundle basarisiz oldu." }

    $aabSrc = Join-Path $root 'build\app\outputs\bundle\release\app-release.aab'
    if (-not (Test-Path -LiteralPath $aabSrc)) { throw "AAB ciktisi bulunamadi: $aabSrc" }

    Write-Host "`n=== 5/5 Dijital Imza Dogrulamasi ===" -ForegroundColor Cyan
    $verifyOut = & $jarsigner -verify -verbose -certs $aabSrc 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0 -or $verifyOut -notmatch 'jar verified') {
        throw "AAB imzasi dogrulanamadi!`n$verifyOut"
    }
    if ($verifyOut -match 'CN=Android Debug') {
        throw "HATA: AAB debug anahtari ile imzalanmis! android/key.properties ayarlarini kontrol edin."
    }

    $outDir = Join-Path $root 'store\google-play'
    New-Item -ItemType Directory -Force -Path $outDir | Out-Null
    $pubspecText = Get-Content -Raw -LiteralPath (Join-Path $root 'pubspec.yaml')
    $appVersion = '1.0.1+2'
    if ($pubspecText -match '(?m)^version:\s*([^\s#]+)') {
        $appVersion = $Matches[1].Trim()
    }
    $aabDst = Join-Path $outDir "QuiZapp-$appVersion-release.aab"
    Copy-Item -LiteralPath $aabSrc -Destination $aabDst -Force
    $sizeMb = [math]::Round(((Get-Item $aabDst).Length / 1MB), 1)

    Write-Host "`nBASARILI! Google Play Console'a yuklemeye hazir imzali AAB:" -ForegroundColor Green
    Write-Host " -> $aabDst ($sizeMb MB)" -ForegroundColor White
} finally {
    Pop-Location
}
