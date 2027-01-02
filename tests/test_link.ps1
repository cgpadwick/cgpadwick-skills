param(
  [string]$TempRoot = [System.IO.Path]::GetTempPath()
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'helpers.ps1')
$RepoDir = Split-Path -Parent $PSScriptRoot
$Installer = Join-Path $RepoDir 'install.ps1'
$Temp = Join-Path $TempRoot ("cgpadwick-skills-link-test-" + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $Temp -Force | Out-Null

try {
  $Destination = Join-Path $Temp 'skills'
  $SourceSkill = Join-Path $RepoDir 'skills/issue-planner'
  $Output = & $Installer -Dest $Destination -Link
  $Target = Join-Path $Destination 'issue-planner'
  $Item = Get-Item $Target -Force
  if (-not $Item.LinkType) {
    $Text = $Output -join "`n"
    if ($Text -notmatch 'link unavailable') {
      throw 'Link mode was ignored instead of creating a link or reporting a copy fallback.'
    }
    $Marker = Join-Path $Target '.installed-by-cgpadwick-skills'
    if (-not (Test-Path $Marker)) {
      throw "Copy fallback did not create a marker: $Marker"
    }
  }
  if (-not (Test-Path (Join-Path $SourceSkill 'SKILL.md'))) {
    throw 'Link install removed or damaged the repository source skill.'
  }

  & $Installer -Uninstall -Dest $Destination
  if (Test-Path $Target) {
    throw "Uninstall left the linked or copied skill behind: $Target"
  }
  if (-not (Test-Path (Join-Path $SourceSkill 'SKILL.md'))) {
    throw 'Uninstall removed or damaged the repository source skill.'
  }
  Write-Output 'PowerShell link and cleanup test passed.'
}
finally {
  Remove-PSTestTree -Path $Temp
}
