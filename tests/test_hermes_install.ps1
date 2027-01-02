param(
  [string]$TempRoot = [System.IO.Path]::GetTempPath()
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'helpers.ps1')
$RepoDir = Split-Path -Parent $PSScriptRoot
$Installer = Join-Path $RepoDir 'install.ps1'
$Temp = Join-Path $TempRoot ("cgpadwick-skills-hermes-test-" + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $Temp -Force | Out-Null

try {
  $Bin = Join-Path $Temp 'bin'
  New-Item -ItemType Directory -Path $Bin -Force | Out-Null
  $FakeHermes = Join-Path $Bin 'hermes.cmd'
  Set-Content -Path $FakeHermes -Value "@echo off`r`nexit /b 0`r`n"

  $env:PATH = "$Bin;$env:PATH"
  $env:HOME = $Temp
  $env:CLAUDE_CONFIG_DIR = Join-Path $Temp 'claude-config'
  $env:CODEX_HOME = Join-Path $Temp 'codex-home'
  $env:XDG_CONFIG_HOME = Join-Path $Temp 'xdg-config'
  $env:HERMES_HOME = Join-Path $Temp 'hermes-home'

  & $Installer -Copy
  $Marker = Join-Path $env:HERMES_HOME 'skills/issue-planner/.installed-by-cgpadwick-skills'
  if (-not (Test-Path $Marker)) {
    throw "Hermes copy install did not create $Marker"
  }
  Write-Output 'PowerShell Hermes detection test passed.'
}
finally {
  Remove-PSTestTree -Path $Temp
}
