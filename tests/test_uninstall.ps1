param(
  [string]$TempRoot = [System.IO.Path]::GetTempPath()
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'helpers.ps1')
$RepoDir = Split-Path -Parent $PSScriptRoot
$Installer = Join-Path $RepoDir 'install.ps1'
$Temp = Join-Path $TempRoot ("cgpadwick-skills-uninstall-test-" + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $Temp -Force | Out-Null

try {
  $Destination = Join-Path $Temp 'skills'
  & $Installer -Dest $Destination -Copy
  & $Installer -Uninstall -Dest $Destination
  $Remaining = Get-ChildItem $Destination -Directory -ErrorAction SilentlyContinue
  if ($Remaining.Count -ne 0) {
    throw "Uninstall left skill directories behind: $($Remaining.Name -join ', ')"
  }

  $ForeignTarget = Join-Path $Temp 'foreign-target'
  New-Item -ItemType Directory -Path $ForeignTarget | Out-Null
  $KeepFile = Join-Path $ForeignTarget 'keep.txt'
  Set-Content -LiteralPath $KeepFile -Value 'foreign data'
  $ForeignLink = Join-Path $Destination 'issue-planner'
  $LinkType = if ($env:OS -eq 'Windows_NT') { 'Junction' } else { 'SymbolicLink' }
  New-Item -ItemType $LinkType -Path $ForeignLink -Target $ForeignTarget | Out-Null

  & $Installer -Uninstall -Dest $Destination
  $ForeignItem = Get-Item -LiteralPath $ForeignLink -Force -ErrorAction SilentlyContinue
  if ($null -eq $ForeignItem) {
    throw 'Uninstall removed a foreign link without -Force.'
  }
  if (-not (Test-Path -LiteralPath $KeepFile)) {
    throw 'Uninstall damaged the foreign link target.'
  }

  & $Installer -Uninstall -Dest $Destination -Force
  $ForeignItem = Get-Item -LiteralPath $ForeignLink -Force -ErrorAction SilentlyContinue
  if ($null -ne $ForeignItem) {
    throw 'Uninstall -Force did not remove the foreign link itself.'
  }
  if (-not (Test-Path -LiteralPath $KeepFile)) {
    throw 'Uninstall -Force recursively removed the foreign link target.'
  }

  Write-Output 'PowerShell uninstall and foreign-link test passed.'
}
finally {
  Remove-PSTestTree -Path $Temp
}
