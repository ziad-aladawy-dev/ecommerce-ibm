param(
    [string]$AceHome = 'C:\Program Files\IBM\ACE\12.0.3.0',
    [string]$WorkDirectory = '',
    [string]$ServerName = 'HUBServer'
)

$ErrorActionPreference = 'Stop'
if (-not $WorkDirectory) {
    $WorkDirectory = Join-Path (Resolve-Path (Join-Path $PSScriptRoot '..')).Path 'ace-runtime\HUBServer'
}
if (-not (Test-Path (Join-Path $WorkDirectory 'server.conf.yaml'))) {
    throw "ACE work directory not initialized: $WorkDirectory"
}
$profile = Join-Path $AceHome 'server\bin\mqsiprofile.cmd'
$command = "call `"$profile`" && IntegrationServer --work-dir `"$WorkDirectory`" --name $ServerName"
Write-Host "Starting $ServerName; REST: http://localhost:7800/api/v1/health; admin: http://localhost:7600"
cmd.exe /d /c $command
exit $LASTEXITCODE
