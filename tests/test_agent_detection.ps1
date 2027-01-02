param(
  [string]$TempRoot = [System.IO.Path]::GetTempPath()
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'helpers.ps1')
if ($env:OS -ne 'Windows_NT') {
  Write-Output 'Skipping Windows agent detection test on this platform.'
  return
}

$RepoDir = Split-Path -Parent $PSScriptRoot
$Installer = Join-Path $RepoDir 'install.ps1'
$Temp = Join-Path $TempRoot ("cgpadwick-skills-agents-test-" + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $Temp -Force | Out-Null

try {
  $Bin = Join-Path $Temp 'bin'
  New-Item -ItemType Directory -Path $Bin -Force | Out-Null
  foreach ($Agent in 'claude', 'omp', 'codex', 'opencode', 'hermes') {
    Set-Content -Path (Join-Path $Bin "$Agent.cmd") -Value "@echo off`r`nexit /b 0`r`n"
  }

  $env:PATH = $Bin
  $env:HOME = Join-Path $Temp 'home'
  $env:CLAUDE_CONFIG_DIR = Join-Path $Temp 'claude-config'
  $env:CODEX_HOME = Join-Path $Temp 'codex-home'
  $env:XDG_CONFIG_HOME = Join-Path $Temp 'xdg-config'
  $env:HERMES_HOME = Join-Path $Temp 'hermes-home'

  & $Installer -Copy

  $Expected = @(
    (Join-Path $env:CLAUDE_CONFIG_DIR 'skills'),
    (Join-Path $env:HOME '.omp/agent/skills'),
    (Join-Path $env:CODEX_HOME 'skills'),
    (Join-Path $env:XDG_CONFIG_HOME 'opencode/skills'),
    (Join-Path $env:HERMES_HOME 'skills')
  )
  foreach ($Destination in $Expected) {
    $Marker = Join-Path $Destination 'issue-planner/.installed-by-cgpadwick-skills'
    if (-not (Test-Path $Marker)) {
      throw "Missing automatic agent install marker: $Marker"
    }
  }
  Write-Output 'PowerShell agent detection test passed.'
}
finally {
  Remove-PSTestTree -Path $Temp
}
