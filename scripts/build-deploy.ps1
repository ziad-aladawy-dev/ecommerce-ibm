param(
    [string]$AceHome = 'C:\Program Files\IBM\ACE\12.0.3.0',
    [string]$WorkDirectory = '',
    [switch]$SkipPackage
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
if (-not $WorkDirectory) {
    $WorkDirectory = Join-Path $root 'ace-runtime\HUBServer'
}
$workspace = Join-Path $root 'ace-workspace'
$profile = Join-Path $AceHome 'server\bin\mqsiprofile.cmd'
$build = Join-Path $root 'build'
if (-not (Test-Path $profile)) {
    throw "ACE profile not found: $profile"
}
New-Item -ItemType Directory -Path $build -Force | Out-Null

if (-not (Test-Path (Join-Path $WorkDirectory 'server.conf.yaml'))) {
    $create = "call `"$profile`" && mqsicreateworkdir `"$WorkDirectory`""
    cmd.exe /d /c $create
    if ($LASTEXITCODE -ne 0) { throw 'mqsicreateworkdir failed' }
}

# Keep site-specific settings in overrides; do not overwrite a local server.conf.yaml.
$override = Join-Path $WorkDirectory 'overrides\server.conf.yaml'
if (-not (Test-Path $override)) {
    New-Item -ItemType Directory -Path (Split-Path $override) -Force | Out-Null
    Copy-Item (Join-Path $PSScriptRoot 'server.override.yaml') $override
    Write-Host "Created $override"
}

# Dependency order matters: a REST API cannot resolve shared subflows until
# the shared library is deployed and referenced in restapi.descriptor.
foreach ($project in @('Common_SharedLib', 'FulfillmentEngine_App', 'OrderHub_API')) {
    if (-not $SkipPackage) {
        $bar = Join-Path $build "$project.bar"
        $package = "call `"$profile`" && ibmint package --input-path `"$workspace`" --project $project --output-bar-file `"$bar`""
        cmd.exe /d /c $package
        if ($LASTEXITCODE -ne 0) { throw "Packaging failed: $project" }
    }

    $deploy = "call `"$profile`" && ibmint deploy --input-path `"$workspace`" --project $project --output-work-directory `"$WorkDirectory`""
    cmd.exe /d /c $deploy
    if ($LASTEXITCODE -ne 0) { throw "Deployment failed: $project" }
}

# ibmint deploy unpacks on top of existing resources. An obsolete descriptor
# from an earlier deployment would prevent the REST API from loading (BIP1386E).
$stale = Join-Path $WorkDirectory 'run\OrderHub_API\application.descriptor'
if (Test-Path $stale) {
    Remove-Item $stale
    Write-Host "Removed obsolete REST application descriptor: $stale"
}
Write-Host 'All three ACE artifacts packaged and deployed.'
