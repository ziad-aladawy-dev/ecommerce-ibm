param([string]$AceHome = 'C:\Program Files\IBM\ACE\12.0.3.0')

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$toolkit = Join-Path $AceHome 'tools\eclipse.exe'
$toolkitWorkspace = Join-Path $root 'ace-toolkit-workspace'
if (-not (Test-Path $toolkit)) { throw "ACE Toolkit not found: $toolkit" }
New-Item -ItemType Directory -Path $toolkitWorkspace -Force | Out-Null
Start-Process -FilePath $toolkit -ArgumentList @('-data', "`"$toolkitWorkspace`"")
Write-Host "Toolkit opened with workspace $toolkitWorkspace"
Write-Host "Import the three existing projects from $root\ace-workspace (do not copy them)."
