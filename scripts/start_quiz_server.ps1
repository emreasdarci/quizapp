$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$vault = Join-Path $env:LOCALAPPDATA 'QuiZapp\Supabase'
$config = Get-Content -Raw -LiteralPath (Join-Path $vault 'public.json') | ConvertFrom-Json
if ($config.SUPABASE_URL -ne 'https://oeudnurtkhxxjivmmowj.supabase.co') {
    throw 'Unexpected Supabase project.'
}
if (!$env:QUIZ_CERT -or !$env:QUIZ_KEY -or !$env:QUIZ_PRIVATE_DIR -or $env:QUIZ_LOCAL_TEST) {
    throw 'Configure QUIZ_CERT, QUIZ_KEY and QUIZ_PRIVATE_DIR and unset QUIZ_LOCAL_TEST.'
}
$secret = Get-Content -LiteralPath (Join-Path $vault 'server.dpapi') | ConvertTo-SecureString
$prior = @{}
Push-Location -LiteralPath $root
try {
    foreach ($name in 'SUPABASE_URL','SUPABASE_PUBLISHABLE_KEY','SUPABASE_SECRET_KEY') {
        $prior[$name] = [Environment]::GetEnvironmentVariable($name)
    }
    $env:SUPABASE_URL = $config.SUPABASE_URL
    $env:SUPABASE_PUBLISHABLE_KEY = $config.SUPABASE_PUBLISHABLE_KEY
    $env:SUPABASE_SECRET_KEY = ([pscredential]::new('relay',$secret)).GetNetworkCredential().Password
    $dart = if (Get-Command dart -ErrorAction SilentlyContinue) { 'dart' } else { 'C:\flutter\bin\dart.bat' }
    & $dart server/live.dart
} finally {
    foreach ($name in $prior.Keys) {
        [Environment]::SetEnvironmentVariable($name, $prior[$name])
    }
    Pop-Location
}
