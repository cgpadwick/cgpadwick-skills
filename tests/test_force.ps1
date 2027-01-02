param(
  [string]$TempRoot = [System.IO.Path]::GetTempPath()
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'helpers.ps1')
$RepoDir = Split-Path -Parent $PSScriptRoot
$Installer = Join-Path $RepoDir 'install.ps1'
$Temp = Join-Path $TempRoot ("cgpadwick-skills-force-test-" + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $Temp -Force | Out-Null

try {
  $Destination = Join-Path $Temp 'skills'
  $SkillDir = Join-Path $Destination 'issue-planner'
  $SkillFile = Join-Path $SkillDir 'SKILL.md'
  $Marker = Join-Path $SkillDir '.installed-by-cgpadwick-skills'

  & $Installer -Dest $Destination -Copy
  Add-Content -Path $SkillFile -Value "local change`r`n"
  & $Installer -Dest $Destination -Copy
  $Content = Get-Content -Path $SkillFile -Raw
  if ($Content -match 'local change') {
    throw 'A managed copy was not reinstalled without -Force.'
  }

  $MarkerText = Get-Content -LiteralPath $Marker -Raw
  $TimestampLine = $MarkerText -split '\r?\n' |
    Where-Object { $_ -like 'installed: *' } | Select-Object -First 1
  if ($null -eq $TimestampLine) { throw 'The marker has no installed timestamp.' }
  $Timestamp = $TimestampLine.Substring(11).Trim()
  $Parsed = [DateTimeOffset]::MinValue
  $Valid = [DateTimeOffset]::TryParse(
    $Timestamp,
    [Globalization.CultureInfo]::InvariantCulture,
    [Globalization.DateTimeStyles]::AssumeUniversal,
    [ref]$Parsed
  )
  if (-not $Valid) { throw "The marker timestamp is not valid UTC: $Timestamp" }
  $Age = [DateTimeOffset]::UtcNow - $Parsed
  if ($Age.TotalMinutes -gt 5 -or $Age.TotalMinutes -lt -5) {
    throw "The marker timestamp is not actual UTC: $Timestamp"
  }

  & $Installer -Uninstall -Dest $Destination
  New-Item -ItemType Directory -Path $SkillDir | Out-Null
  Set-Content -LiteralPath $SkillFile -Value 'foreign skill'
  $Failed = $false
  try {
    & $Installer -Dest $Destination -Copy
  }
  catch {
    $Failed = $true
  }
  if (-not $Failed) { throw 'A foreign skill was replaced without -Force.' }
  if ((Get-Content -LiteralPath $SkillFile -Raw).Trim() -ne 'foreign skill') {
    throw 'A failed install changed the foreign skill.'
  }

  & $Installer -Dest $Destination -Copy -Force
  if (-not (Test-Path -LiteralPath $Marker)) {
    throw 'Forced copy install did not replace the foreign skill.'
  }
  if ((Get-Content -LiteralPath $SkillFile -Raw) -match 'foreign skill') {
    throw 'Forced copy install did not replace the foreign skill content.'
  }

  & $Installer -Uninstall -Dest $Destination
  $ForeignTarget = Join-Path $Temp 'foreign-target'
  New-Item -ItemType Directory -Path $ForeignTarget | Out-Null
  $KeepFile = Join-Path $ForeignTarget 'keep.txt'
  Set-Content -LiteralPath $KeepFile -Value 'foreign data'
  $LinkType = if ($env:OS -eq 'Windows_NT') { 'Junction' } else { 'SymbolicLink' }
  New-Item -ItemType $LinkType -Path $SkillDir -Target $ForeignTarget | Out-Null

  & $Installer -Dest $Destination -Link -Force
  if (-not (Test-Path -LiteralPath $KeepFile)) {
    throw 'Forced replacement recursively removed the foreign link target.'
  }
  if (-not (Test-Path -LiteralPath (Join-Path $RepoDir 'skills/issue-planner/SKILL.md'))) {
    throw 'Forced replacement damaged the repository source skill.'
  }
  $Replacement = Get-Item -LiteralPath $SkillDir -Force
  if (-not $Replacement.LinkType) { throw 'Forced link install did not create a replacement link.' }

  Write-Output 'PowerShell force, managed-copy reinstall, and UTC marker test passed.'
}
finally {
  Remove-PSTestTree -Path $Temp
}
