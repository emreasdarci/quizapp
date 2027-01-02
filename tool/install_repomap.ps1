# Rebuild the project-local MCP server with the upstream dependency lockfile.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$repo = Join-Path $root 'output/repomap-mcp'
$revision = 'f0edb03454e0a5d280a3708e61c7c871d3fcc237'
$url = 'https://github.com/fl0w1nd/repomap-mcp.git'

if (-not (Test-Path -LiteralPath $repo)) {
    git init --quiet $repo
    if ($LASTEXITCODE) { throw 'Could not initialize RepoMap.' }
    git -C $repo remote add origin $url
    if ($LASTEXITCODE) { throw 'Could not configure RepoMap origin.' }
    git -C $repo fetch --depth 1 origin $revision
    if ($LASTEXITCODE) { throw 'Could not fetch RepoMap.' }
    git -C $repo checkout --quiet --detach $revision
    if ($LASTEXITCODE) { throw 'Could not check out RepoMap.' }
}

if ((git -C $repo rev-parse HEAD) -ne $revision) {
    throw "Unexpected revision in $repo. Leaving the existing checkout intact."
}
pnpm.cmd --dir $repo install --ignore-scripts --frozen-lockfile
if ($LASTEXITCODE) { throw 'RepoMap dependency installation failed.' }
pnpm.cmd --dir $repo exec tsc
if ($LASTEXITCODE) { throw 'RepoMap build failed.' }
