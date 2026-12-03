param(
    [string]$AceHome = 'C:\Program Files\IBM\ACE\12.0.3.0',
    [switch]$ReuseExistingNode
)

$ErrorActionPreference = 'Stop'
$nodeName = 'OrderHubNode'
$serverName = 'HUBServer'
$profile = Join-Path $AceHome 'server\bin\mqsiprofile.cmd'
$components = Join-Path $env:ProgramData 'IBM\MQSI\components'
$nodeDirectory = Join-Path $components $nodeName
$serverDirectory = Join-Path $nodeDirectory "servers\$serverName"

$principal = [Security.Principal.WindowsPrincipal]::new(
    [Security.Principal.WindowsIdentity]::GetCurrent()
)
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Open PowerShell with Run as administrator, then rerun this script. Creating an ACE node and system ODBC DSN requires elevation.'
}
if (-not (Test-Path $profile)) { throw "ACE profile not found: $profile" }
$dspmq = Join-Path $env:ProgramFiles 'IBM\MQ\bin64\dspmq.exe'
if (-not (Test-Path $dspmq)) { throw "IBM MQ tool missing: $dspmq" }
$mqState = & $dspmq
if ($LASTEXITCODE -ne 0 -or -not ($mqState | Where-Object { $_ -match '^QMNAME\(OrderHubQM\)\s+STATUS\(Running\)' })) {
    throw 'OrderHubQM is not running. Run scripts\setup-orderhub-mq.ps1 in elevated PowerShell first.'
}

function Invoke-Ace([string]$command) {
    cmd.exe /d /c "call `"$profile`" && $command"
    if ($LASTEXITCODE -ne 0) { throw "ACE command failed ($LASTEXITCODE): $command" }
}

$nodeExists = Test-Path $nodeDirectory
$serverExisted = Test-Path $serverDirectory
if ($nodeExists -and -not $ReuseExistingNode) {
    throw "$nodeName already exists. This script will not alter it without -ReuseExistingNode."
}
if (-not $nodeExists) {
    foreach ($port in @(7610, 7611, 7801)) {
        if (Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue) {
            throw "Port $port is in use. Managed node needs 7610/7611/7801; independent server remains on 7600/7800."
        }
    }
}

# LocalSystem can see a system DSN, but not the interactive user's DSN.
# Windows integrated authentication requires the SQL Server login
# NT AUTHORITY\SYSTEM to have reader/writer permissions in AceAppDB.
$dsn = Get-OdbcDsn -Name ACEHUBDB -DsnType System -Platform '64-bit' -ErrorAction SilentlyContinue
if (-not $dsn) {
    Add-OdbcDsn -Name ACEHUBDB -DsnType System -Platform '64-bit' `
        -DriverName 'ODBC Driver 17 for SQL Server' -SetPropertyValue @(
            'SERVER=localhost,1433',
            'DATABASE=AceAppDB',
            'Trusted_Connection=Yes',
            'Encrypt=Yes',
            'TrustServerCertificate=Yes'
        )
    Write-Host 'Created system-scope ACEHUBDB DSN for LocalSystem.'
} else {
    Write-Host 'System-scope ACEHUBDB already exists. Verify it targets AceAppDB and uses trusted authentication.'
}

if (-not $nodeExists) {
    # The Windows service-account form of mqsicreatebroker requires a
    # password argument. The YAML form uses the default LocalSystem account
    # without storing a dummy password and sets the admin port at creation.
    $nodeConfig = Join-Path $PSScriptRoot 'managed-node.override.yaml'
    Invoke-Ace "mqsicreatebroker $nodeName --node-conf-yaml `"$nodeConfig`""
    if (-not (Test-Path $nodeDirectory)) {
        throw "Node creation returned success but $nodeDirectory does not exist."
    }
    Invoke-Ace "mqsistart $nodeName"
    Invoke-Ace "mqsicreateexecutiongroup $nodeName --integration-server $serverName"
} elseif (-not $serverExisted) {
    # Reuse mode may be recovering a partially completed first run.
    $list = cmd.exe /d /c "call `"$profile`" && mqsilist"
    if ($LASTEXITCODE -ne 0) { throw 'Could not query local ACE node state.' }
    if ($list | Select-String "Integration node '$nodeName' is stopped") {
        Invoke-Ace "mqsistart $nodeName"
    }
    Invoke-Ace "mqsicreateexecutiongroup $nodeName --integration-server $serverName"
} else {
    $list = cmd.exe /d /c "call `"$profile`" && mqsilist"
    if ($LASTEXITCODE -ne 0) { throw 'Could not query local ACE node state.' }
    if ($list | Select-String "Integration node '$nodeName' is stopped") {
        Invoke-Ace "mqsistart $nodeName"
    }
}

if (-not (Test-Path $serverDirectory)) {
    throw "Integration server $serverName was not created under $nodeName."
}
$serverOverride = Join-Path $serverDirectory 'overrides\server.conf.yaml'
New-Item -ItemType Directory -Path (Split-Path $serverOverride) -Force | Out-Null
if (-not (Test-Path $serverOverride)) {
    Copy-Item (Join-Path $PSScriptRoot 'managed-server.override.yaml') $serverOverride
} elseif ($ReuseExistingNode) {
    Write-Host "Keeping existing override: $serverOverride"
}
if (-not (Select-String -Path $serverOverride -Pattern "^\s*defaultQueueManager:\s*['""]?OrderHubQM['""]?\s*$" -Quiet)) {
    throw "$serverOverride must use defaultQueueManager: 'OrderHubQM'. Existing configuration was not overwritten."
}

# Restart only if this invocation created the server. An existing server
# must not be stopped merely to rerun setup.
if (-not $nodeExists -or -not $serverExisted) {
    Invoke-Ace "mqsistop $nodeName"
    Invoke-Ace "mqsistart $nodeName"
}

Write-Host "Ready: $nodeName / $serverName. Node admin: http://localhost:7610/"
Write-Host 'The existing independent HUBServer on HTTP 7800 / admin 7600 was not changed.'
Write-Host 'Next: run scripts\deploy-managed.ps1 to package and deploy the three ACE projects.'
