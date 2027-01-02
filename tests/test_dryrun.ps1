param(
  [string]$TempRoot = [System.IO.Path]::GetTempPath()
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'helpers.ps1')
$RepoDir = Split-Path -Parent $PSScriptRoot
$Installer = Join-Path $RepoDir 'install.ps1'
$Temp = Join-Path $TempRoot ("cgpadwick-skills-dry-run-test-" + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $Temp -Force | Out-Null

try {
  $Destination = Join-Path $Temp 'skills'
  & $Installer -Dest $Destination -Copy -DryRun
  if (Test-Path $Destination) {
    throw "Dry run created destination: $Destination"
  }
  & $Installer -Dest $Destination -Copy
  $SkillDir = Join-Path $Destination 'issue-planner'
  $Marker = Join-Path $SkillDir '.installed-by-cgpadwick-skills'
  $Before = Get-Content -LiteralPath $Marker -Raw

  & $Installer -Dest $Destination -Uninstall -DryRun
  if (-not (Test-Path -LiteralPath $Marker)) {
    throw 'Uninstall dry run removed a managed copy marker.'
  }
  if ((Get-Content -LiteralPath $Marker -Raw) -cne $Before) {
    throw 'Uninstall dry run changed a managed copy marker.'
  }

  $InvalidSwitches = @(
    @('-List', '-Uninstall'),
    @('-Copy', '-Link', '-DryRun')
  )
  foreach ($Switches in $InvalidSwitches) {
    $Failed = $false
    try {
      & $Installer -Dest $Destination @Switches
    }
    catch {
      $Failed = $true
    }
    if (-not $Failed) {
      throw "Invalid action switches were accepted: $Switches"
    }
  }
  if (-not (Test-Path -LiteralPath $Marker)) {
    throw 'Invalid action validation changed the managed copy.'
  }

  Write-Output 'PowerShell dry-run and action validation test passed.'
}
finally {
  Remove-PSTestTree -Path $Temp
}
