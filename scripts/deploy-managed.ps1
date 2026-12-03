param(
    [string]$AceHome = 'C:\Program Files\IBM\ACE\12.0.3.0',
    [string]$NodeName = 'OrderHubNode',
    [string]$ServerName = 'HUBServer'
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$workspace = Join-Path $root 'ace-workspace'
$barDirectory = Join-Path $root 'build'
$profile = Join-Path $AceHome 'server\bin\mqsiprofile.cmd'
if (-not (Test-Path $profile)) { throw "ACE profile not found: $profile" }
$serverDirectory = Join-Path $env:ProgramData "IBM\MQSI\components\$NodeName\servers\$ServerName"
if (-not (Test-Path $serverDirectory)) {
    throw "Managed server not found: $serverDirectory. Run setup-managed-node.ps1 in elevated PowerShell first."
}
$serverOverride = Join-Path $serverDirectory 'overrides\server.conf.yaml'
if (-not (Test-Path $serverOverride)) {
    throw "Managed server port override missing: $serverOverride. Do not deploy until the 7801/7611 ports are configured."
}
if (-not (Select-String -Path $serverOverride -Pattern "^\s*defaultQueueManager:\s*['""]?OrderHubQM['""]?\s*$" -Quiet)) {
    throw "$serverOverride must point to the dedicated OrderHubQM queue manager."
}
$dspmq = Join-Path $env:ProgramFiles 'IBM\MQ\bin64\dspmq.exe'
if (-not (Test-Path $dspmq)) { throw "IBM MQ tool missing: $dspmq" }
$mqState = & $dspmq
if ($LASTEXITCODE -ne 0 -or -not ($mqState | Where-Object { $_ -match '^QMNAME\(OrderHubQM\)\s+STATUS\(Running\)' })) {
    throw 'OrderHubQM is not running. Run setup-orderhub-mq.ps1 in elevated PowerShell first.'
}
New-Item -ItemType Directory -Path $barDirectory -Force | Out-Null

foreach ($project in @('Common_SharedLib', 'FulfillmentEngine_App', 'OrderHub_API')) {
    $bar = Join-Path $barDirectory "$project.bar"
    $package = "call `"$profile`" && ibmint package --input-path `"$workspace`" --project $project --output-bar-file `"$bar`""
    cmd.exe /d /c $package
    if ($LASTEXITCODE -ne 0) { throw "Packaging failed: $project" }

    # Deploy without --clear: never remove existing resources. The library must
    # precede both applications to resolve their broker-schema subflows.
    $deploy = "call `"$profile`" && mqsideploy $NodeName --integration-server $ServerName --bar-file `"$bar`" --timeout-seconds 180 --detail-level 2"
    cmd.exe /d /c $deploy
    if ($LASTEXITCODE -ne 0) { throw "Managed deployment failed: $project" }
}

$list = "call `"$profile`" && mqsilist $NodeName -r"
cmd.exe /d /c $list
if ($LASTEXITCODE -ne 0) { throw "Cannot list managed server $NodeName / $ServerName" }
Write-Host "Managed ACE deployment complete: $NodeName / $ServerName, HTTP 7801."
