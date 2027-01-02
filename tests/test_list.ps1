param(
  [string]$TempRoot = [System.IO.Path]::GetTempPath()
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'helpers.ps1')
$RepoDir = Split-Path -Parent $PSScriptRoot
$Installer = Join-Path $RepoDir 'install.ps1'
$Temp = Join-Path $TempRoot ("cgpadwick-skills-list-test-" + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $Temp -Force | Out-Null

try {
  $Destination = Join-Path $Temp 'skills'
  & $Installer -Dest $Destination -Copy
  $Output = & $Installer -List -Dest $Destination
  $Text = $Output -join "`n"
  if ($Text -notmatch '(?m)^issue-planner: installed\r?$') {
    throw "List output did not describe the copied skill as installed: $Text"
  }

  & $Installer -Uninstall -Dest $Destination
  & $Installer -Dest $Destination -Link
  $Output = & $Installer -List -Dest $Destination
  $Text = $Output -join "`n"
  if ($Text -notmatch '(?m)^issue-planner: installed\r?$') {
    throw "List output did not describe the linked skill as installed: $Text"
  }
  Write-Output 'PowerShell list test passed.'
}
finally {
  Remove-PSTestTree -Path $Temp
}
