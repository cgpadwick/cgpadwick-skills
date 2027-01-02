param(
  [string]$TempRoot = [System.IO.Path]::GetTempPath()
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'helpers.ps1')
$RepoDir = Split-Path -Parent $PSScriptRoot
$Installer = Join-Path $RepoDir 'install.ps1'

if (-not (Test-Path $Installer)) {
  throw "PowerShell installer is missing: $Installer"
}

$Temp = Join-Path $TempRoot ("cgpadwick-skills-test-" + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $Temp -Force | Out-Null

try {
  $Destination = Join-Path $Temp 'skills'
  & $Installer -Dest $Destination -Copy

  $Skills = Get-ChildItem (Join-Path $RepoDir 'skills') -Directory |
    Where-Object { Test-Path (Join-Path $_.FullName 'SKILL.md') }
  foreach ($Skill in $Skills) {
    $Marker = Join-Path $Destination "$($Skill.Name)/.installed-by-cgpadwick-skills"
    if (-not (Test-Path $Marker)) {
      throw "Missing copied skill marker for $($Skill.Name): $Marker"
    }
  }
  Write-Output 'PowerShell copy install test passed.'
}
finally {
  Remove-PSTestTree -Path $Temp
}
