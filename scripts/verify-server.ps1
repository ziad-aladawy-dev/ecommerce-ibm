param(
    [string]$WorkDirectory = '',
    [string]$BaseUrl = 'http://localhost:7800/api/v1',
    [switch]$ManagedNode,
    [string]$AceHome = 'C:\Program Files\IBM\ACE\12.0.3.0'
)

$ErrorActionPreference = 'Stop'
if ($ManagedNode) {
    $profile = Join-Path $AceHome 'server\bin\mqsiprofile.cmd'
    if (-not (Test-Path $profile)) { throw "ACE profile not found: $profile" }
    $listing = cmd.exe /d /c "call `"$profile`" && mqsilist OrderHubNode -r"
    if ($LASTEXITCODE -ne 0) { throw 'OrderHubNode is not running or cannot be listed.' }
    if (-not ($listing | Select-String 'HUBServer')) {
        throw 'OrderHubNode is running but HUBServer is not listed.'
    }
    $response = Invoke-RestMethod -Uri "$($BaseUrl.TrimEnd('/'))/health" -TimeoutSec 15
    if ($response.status -ne 'UP' -or $response.database -ne 'UP') {
        throw "Managed server health is not UP: $($response | ConvertTo-Json -Compress)"
    }
    Write-Host 'PASS: managed OrderHubNode/HUBServer listed; managed SQL Server health is UP.'
    return
}
if (-not $WorkDirectory) {
    $WorkDirectory = Join-Path (Resolve-Path (Join-Path $PSScriptRoot '..')).Path 'ace-runtime\HUBServer'
}
$logPath = Join-Path $WorkDirectory 'log\integration_server.HUBServer.events.txt'
if (-not (Test-Path $logPath)) { throw "ACE event log not found: $logPath" }
$lines = @(Get-Content $logPath)
$startup = -1
for ($i = $lines.Count - 1; $i -ge 0; $i--) {
    if ($lines[$i] -match 'BIP1990I: Integration server') { $startup = $i; break }
}
if ($startup -lt 0) { throw 'No ACE server startup entry was found' }
$current = @($lines[$startup..($lines.Count - 1)])
$ready = $current | Where-Object { $_ -match 'BIP1991I: Integration server has finished initialization' }
if (-not $ready) { throw 'ACE has not finished initialization' }
$errors = @($current | Where-Object { $_ -match '\bBIP\d+E:' })
if ($errors.Count -gt 0) { throw "ACE startup errors:`n$($errors -join "`n")" }

foreach ($flow in @('InventoryAsync_Callable', 'PricingAndFraud_Callable',
                   'OrchestrationAsyncResponse', 'OrderEventConsumer', 'gen.OrderHub_API')) {
    if (-not ($current | Where-Object { $_ -match 'BIP2269I:' -and $_ -like "*'$flow'*" })) {
        throw "Expected ACE flow did not start: $flow"
    }
}
$response = Invoke-RestMethod -Uri "$($BaseUrl.TrimEnd('/'))/health" -TimeoutSec 15
if ($response.status -ne 'UP' -or $response.database -ne 'UP') {
    throw "ACE health is not UP: $($response | ConvertTo-Json -Compress)"
}
Write-Host 'PASS: all five ACE flows started without BIP startup errors; SQL Server health is UP.'
