param(
  [string]$TempRoot = [System.IO.Path]::GetTempPath()
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'helpers.ps1')
$RepoDir = Split-Path -Parent $PSScriptRoot
$Installer = Join-Path $RepoDir 'install.ps1'
$Temp = Join-Path $TempRoot ("cgpadwick-skills-ownership-test-" + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $Temp -Force | Out-Null

try {
  $Destination = Join-Path $Temp 'skills'
  $SkillDir = Join-Path $Destination 'issue-planner'
  $SkillFile = Join-Path $SkillDir 'SKILL.md'
  $Marker = Join-Path $SkillDir '.installed-by-cgpadwick-skills'
  New-Item -ItemType Directory -Path $SkillDir -Force | Out-Null
  Set-Content -LiteralPath $SkillFile -Value 'foreign marker'
  $ForeignSource = Join-Path $Temp 'foreign-source'
  @("source: $ForeignSource", 'commit: foreign', 'installed: 2027-01-01T00:00:00Z') |
    Set-Content -LiteralPath $Marker -Encoding utf8

  $Failed = $false
  try {
    & $Installer -Dest $Destination -Copy
  }
  catch {
    $Failed = $true
  }
  if (-not $Failed) { throw 'A marker for another source authorized replacement without -Force.' }
  if ((Get-Content -LiteralPath $SkillFile -Raw).Trim() -ne 'foreign marker') {
    throw 'A failed install changed the foreign marked directory.'
  }

  $Output = & $Installer -List -Dest $Destination
  $Text = $Output -join "`n"
  if ($Text -notmatch '(?m)^issue-planner: not installed\r?$') {
    throw "List treated another source marker as installed: $Text"
  }

  & $Installer -Uninstall -Dest $Destination
  if (-not (Test-Path -LiteralPath $SkillFile)) {
    throw 'Uninstall removed a foreign marked directory without -Force.'
  }
  if ((Get-Content -LiteralPath $SkillFile -Raw).Trim() -ne 'foreign marker') {
    throw 'Uninstall changed the foreign marked directory.'
  }

  & $Installer -Dest $Destination -Copy -Force
  if (-not (Test-Path -LiteralPath $Marker)) {
    throw 'Forced install did not replace the foreign marked directory.'
  }
  $Output = & $Installer -List -Dest $Destination
  $Text = $Output -join "`n"
  if ($Text -notmatch '(?m)^issue-planner: installed\r?$') {
    throw "List did not recognize a marker for the expected source: $Text"
  }
  & $Installer -Uninstall -Dest $Destination
  if (Test-Path -LiteralPath $SkillDir) {
    throw 'Uninstall left the managed copy with a verified marker.'
  }

  Write-Output 'PowerShell marker source ownership test passed.'
}
finally {
  Remove-PSTestTree -Path $Temp
}
