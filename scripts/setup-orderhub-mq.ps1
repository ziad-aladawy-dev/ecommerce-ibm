param([switch]$ReuseExistingQueueManager)

$ErrorActionPreference = 'Stop'
$mqBin = Join-Path $env:ProgramFiles 'IBM\MQ\bin64'
$name = 'OrderHubQM'
$principal = [Security.Principal.WindowsPrincipal]::new(
    [Security.Principal.WindowsIdentity]::GetCurrent()
)
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Open PowerShell with Run as administrator. Creating an IBM MQ queue manager requires elevation.'
}
foreach ($tool in @('dspmq.exe', 'crtmqm.exe', 'strmqm.exe', 'runmqsc.exe')) {
    if (-not (Test-Path (Join-Path $mqBin $tool))) { throw "IBM MQ tool missing: $tool" }
}

$managers = & (Join-Path $mqBin 'dspmq.exe')
if ($LASTEXITCODE -ne 0) { throw 'Cannot list local IBM MQ queue managers.' }
$existing = @($managers | Where-Object { $_ -match "^QMNAME\($name\)\s+STATUS\(([^)]+)\)" })
if ($existing.Count -gt 0 -and -not $ReuseExistingQueueManager) {
    throw "$name already exists. Nothing changed. Use -ReuseExistingQueueManager to add missing queues without replacing existing objects."
}
if ($existing.Count -eq 0) {
    # Do NOT use -q: that would change this machine's default queue manager.
    & (Join-Path $mqBin 'crtmqm.exe') $name
    if ($LASTEXITCODE -ne 0) { throw "Could not create $name; Playground was not modified." }
}
if ($existing.Count -eq 0 -or $existing[0] -notmatch 'STATUS\(Running\)') {
    & (Join-Path $mqBin 'strmqm.exe') $name
    if ($LASTEXITCODE -ne 0) { throw "Could not start $name." }
}

function Invoke-Mqsc([string]$statement) {
    $result = @($statement | & (Join-Path $mqBin 'runmqsc.exe') $name 2>&1)
    if ($LASTEXITCODE -ne 0 -or ($result | Where-Object { $_ -match 'AMQ\d+E:' })) {
        throw "MQSC failed: $statement`n$($result -join "`n")"
    }
    return $result
}

# Inspect each object before defining it. Never use DEFINE ... REPLACE on a
# queue that could hold messages from a previous test or partial setup.
$objects = @(
    @{ Type = 'QLOCAL'; Name = 'ORDER.EVENTS.IN'; Definition = "DEFINE QLOCAL('ORDER.EVENTS.IN') DESCR('Order status change events') MAXDEPTH(50000) MAXMSGL(4194304) DEFPSIST(YES)" },
    @{ Type = 'QLOCAL'; Name = 'ORDER.AUDIT.Q'; Definition = "DEFINE QLOCAL('ORDER.AUDIT.Q') DESCR('Order audit and inventory reply archive') MAXDEPTH(50000) MAXMSGL(4194304) DEFPSIST(YES)" },
    @{ Type = 'QLOCAL'; Name = 'ORDER.DLQ'; Definition = "DEFINE QLOCAL('ORDER.DLQ') DESCR('Order hub dead-letter queue') MAXDEPTH(50000) MAXMSGL(4194304) DEFPSIST(YES)" },
    @{ Type = 'QALIAS'; Name = 'ORDER.EVENTS.ALIAS'; Definition = "DEFINE QALIAS('ORDER.EVENTS.ALIAS') TARGQ('ORDER.EVENTS.IN') DESCR('Order event alias for local tests')" }
)
foreach ($object in $objects) {
    $query = "DISPLAY $($object.Type)('$($object.Name)')"
    $display = @($query | & (Join-Path $mqBin 'runmqsc.exe') $name 2>&1)
    if ($LASTEXITCODE -ne 0) { throw "Could not inspect $($object.Name): $($display -join "`n")" }
    if ($display | Where-Object { $_ -match 'AMQ8147E:' }) {
        Invoke-Mqsc $object.Definition | Out-Null
        Write-Host "Created $($object.Type) $($object.Name)"
    } elseif ($display | Where-Object { $_ -match 'AMQ\d+E:' }) {
        throw "Could not inspect $($object.Name): $($display -join "`n")"
    } else {
        Write-Host "Kept existing $($object.Type) $($object.Name)"
    }
}
Invoke-Mqsc "ALTER QMGR DEADQ('ORDER.DLQ')" | Out-Null
foreach ($object in $objects) {
    $attribute = if ($object.Type -eq 'QALIAS') { 'TARGQ' } else { 'CURDEPTH' }
    $result = Invoke-Mqsc "DISPLAY $($object.Type)('$($object.Name)') $attribute"
    $result | Where-Object { $_ -match 'ORDER\.|CURDEPTH|TARGQ' } | ForEach-Object { Write-Host $_ }
}
Write-Host 'OrderHubQM ready. Playground and its queues were not changed.'
