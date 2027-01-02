[CmdletBinding()]
param(
  [string]$Dest,
  [switch]$Copy,
  [switch]$Link,
  [switch]$List,
  [switch]$Uninstall,
  [switch]$Force,
  [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
$RepoDir = $PSScriptRoot
$Source = Join-Path $RepoDir 'skills'
$Marker = '.installed-by-cgpadwick-skills'

if ($Copy -and $Link) {
  throw 'Choose either -Copy or -Link, not both.'
}
if ($List -and ($Uninstall -or $Copy -or $Link -or $Force)) {
  throw 'Choose only one action; -List cannot be combined with install or uninstall switches.'
}
if ($Uninstall -and ($Copy -or $Link)) {
  throw '-Uninstall cannot be combined with -Copy or -Link.'
}

function Get-AgentDestination {
  param([string]$Agent)
  $UserHome = if ($env:HOME) { $env:HOME } else { [Environment]::GetFolderPath('UserProfile') }
  switch ($Agent) {
    'claude' {
      $Base = if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $UserHome '.claude' }
      return Join-Path $Base 'skills'
    }
    'omp' { return Join-Path (Join-Path (Join-Path $UserHome '.omp') 'agent') 'skills' }
    'codex' {
      $Base = if ($env:CODEX_HOME) { $env:CODEX_HOME } else { Join-Path $UserHome '.codex' }
      return Join-Path $Base 'skills'
    }
    'opencode' {
      $Base = if ($env:XDG_CONFIG_HOME) { $env:XDG_CONFIG_HOME } else { Join-Path $UserHome '.config' }
      return Join-Path (Join-Path $Base 'opencode') 'skills'
    }
    'hermes' {
      $Base = if ($env:HERMES_HOME) { $env:HERMES_HOME } else { Join-Path $UserHome '.hermes' }
      return Join-Path $Base 'skills'
    }
    default { throw "Unknown agent: $Agent" }
  }
}

function Get-InstallerItem {
  param([string]$Path)
  return Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
}

function Test-InstallerReparsePoint {
  param([System.Management.Automation.PSObject]$Item)
  return $null -ne $Item -and (
    $null -ne $Item.LinkType -or
    ($Item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0
  )
}

function Test-InstallerPathEquals {
  param([string]$First, [string]$Second)
  try {
    $FirstFull = [System.IO.Path]::GetFullPath($First).TrimEnd([char[]]@('\', '/'))
    $SecondFull = [System.IO.Path]::GetFullPath($Second).TrimEnd([char[]]@('\', '/'))
    $Comparison = if ($env:OS -eq 'Windows_NT') {
      [System.StringComparison]::OrdinalIgnoreCase
    }
    else {
      [System.StringComparison]::Ordinal
    }
    return [string]::Equals($FirstFull, $SecondFull, $Comparison)
  }
  catch {
    return $false
  }
}

function Test-InstallerManagedLink {
  param(
    [System.Management.Automation.PSObject]$Item,
    [string]$Source
  )
  if (-not (Test-InstallerReparsePoint $Item)) { return $false }
  $Targets = @($Item.Target)
  if ($Targets.Count -ne 1 -or [string]::IsNullOrWhiteSpace([string]$Targets[0])) {
    return $false
  }
  return Test-InstallerPathEquals -First ([string]$Targets[0]) -Second $Source
}

function Test-InstallerManagedCopy {
  param(
    [string]$MarkerPath,
    [string]$Source
  )
  if (-not (Test-Path -LiteralPath $MarkerPath -PathType Leaf)) { return $false }
  try {
    $SourceLines = @(Get-Content -LiteralPath $MarkerPath |
      Where-Object { $_ -like 'source: *' })
  }
  catch {
    return $false
  }
  if ($SourceLines.Count -ne 1) { return $false }
  $RecordedSource = $SourceLines[0].Substring(8)
  return Test-InstallerPathEquals -First $RecordedSource -Second $Source
}

function Get-InstallerState {
  param(
    [System.Management.Automation.PSObject]$Item,
    [string]$Source,
    [string]$MarkerPath
  )
  if ($null -eq $Item) { return 'missing' }
  if (Test-InstallerReparsePoint $Item) {
    if (Test-InstallerManagedLink $Item $Source) { return 'linked' }
    return 'other'
  }
  if ($Item.PSIsContainer -and (Test-InstallerManagedCopy $MarkerPath $Source)) { return 'copied' }
  return 'other'
}

function Remove-InstallerReparsePoint {
  param([System.Management.Automation.PSObject]$Item)
  if ($Item.PSIsContainer) {
    [System.IO.Directory]::Delete($Item.FullName, $false)
  }
  else {
    [System.IO.File]::Delete($Item.FullName)
  }
}

function Remove-InstallerTree {
  param([System.Management.Automation.PSObject]$Item)
  if (Test-InstallerReparsePoint $Item) {
    Remove-InstallerReparsePoint $Item
    return
  }
  if ($Item.PSIsContainer) {
    foreach ($Child in Get-ChildItem -LiteralPath $Item.FullName -Force) {
      Remove-InstallerTree $Child
    }
    [System.IO.Directory]::Delete($Item.FullName, $false)
  }
  else {
    [System.IO.File]::Delete($Item.FullName)
  }
}

if (-not $Dest) {
  $Detected = @()
  foreach ($Agent in 'claude', 'omp', 'codex', 'opencode', 'hermes') {
    if (Get-Command $Agent -ErrorAction SilentlyContinue) {
      $Detected += [PSCustomObject]@{
        Name = $Agent
        Dest = Get-AgentDestination $Agent
      }
    }
  }
  if ($Detected.Count -gt 0) {
    foreach ($Item in $Detected) {
      $Params = @{
        Dest = $Item.Dest
        Copy = $Copy
        Link = $Link
        List = $List
        Uninstall = $Uninstall
        Force = $Force
        DryRun = $DryRun
      }
      & (Join-Path $PSScriptRoot 'install.ps1') @Params
    }
    return
  }
  Write-Output 'No supported agent CLI found on PATH; defaulting to Claude Code.'
  $Dest = Get-AgentDestination 'claude'
}

$Skills = Get-ChildItem $Source -Directory |
  Where-Object { Test-Path (Join-Path $_.FullName 'SKILL.md') }
if ($Skills.Count -eq 0) {
  throw "No skills found under $Source"
}

if ($DryRun) {
  foreach ($Skill in $Skills) {
    $Target = Join-Path $Dest $Skill.Name
    if ($Uninstall) {
      Write-Output "- $($Skill.Name) -> $Target (dry run)"
    }
    elseif ($List) {
      Write-Output "$($Skill.Name) -> $Target (dry run; list only)"
    }
    else {
      Write-Output "  + $($Skill.Name) -> $Target (dry run)"
    }
  }
  return
}

if ($List) {
  if (-not $Dest) { throw 'A destination is required for -List.' }
  foreach ($Skill in $Skills) {
    $SkillDir = Join-Path $Dest $Skill.Name
    $Item = Get-InstallerItem $SkillDir
    $MarkerPath = Join-Path $SkillDir $Marker
    $ItemState = Get-InstallerState $Item $Skill.FullName $MarkerPath
    $State = if ($ItemState -eq 'linked' -or $ItemState -eq 'copied') { 'installed' } else { 'not installed' }
    Write-Output "$($Skill.Name): $State"
  }
  return
}

if ($Uninstall) {
  if (-not $Dest) { throw 'A destination is required for -Uninstall.' }
  foreach ($Skill in $Skills) {
    $SkillDir = Join-Path $Dest $Skill.Name
    $MarkerPath = Join-Path $SkillDir $Marker
    $Item = Get-InstallerItem $SkillDir
    $ItemState = Get-InstallerState $Item $Skill.FullName $MarkerPath
    if ($ItemState -eq 'linked' -or $ItemState -eq 'copied') {
      Remove-InstallerTree $Item
      $Kind = if ($ItemState -eq 'linked') { 'link' } else { 'copy' }
      Write-Output "- $($Skill.Name) (removed $Kind)"
    }
    elseif ($ItemState -eq 'other' -and $Force -and (Test-InstallerReparsePoint $Item)) {
      # An explicit force removes only the foreign reparse point, never its target.
      Remove-InstallerReparsePoint $Item
      Write-Output "- $($Skill.Name) (removed foreign link; forced)"
    }
    elseif ($null -ne $Item) {
      Write-Output "- $($Skill.Name) (skipped; not managed by this installer)"
    }
  }
  return
}

$Commit = 'unknown'
try {
  $Result = & git -C $RepoDir rev-parse --short HEAD 2>$null
  if ($Result) { $Commit = ($Result | Out-String).Trim() }
}
catch {
}

$UseLink = $Link -or -not $Copy

New-Item -ItemType Directory -Path $Dest -Force | Out-Null
foreach ($Skill in $Skills) {
  $Target = Join-Path $Dest $Skill.Name
  $Existing = Get-InstallerItem $Target
  if ($null -ne $Existing) {
    $MarkerPath = Join-Path $Target $Marker
    $ItemState = Get-InstallerState $Existing $Skill.FullName $MarkerPath
    if ($UseLink -and $ItemState -eq 'linked') {
      Write-Output "  = $($Skill.Name) (already linked)"
      continue
    }
    if ($ItemState -eq 'copied' -or ($ItemState -eq 'linked' -and -not $UseLink)) {
      Remove-InstallerTree $Existing
    }
    else {
      if (-not $Force) {
        throw "Destination already exists: $Target"
      }
      Remove-InstallerTree $Existing
    }
  }

  $Linked = $false
  if ($UseLink) {
    try {
      if ($env:OS -eq 'Windows_NT') {
        New-Item -ItemType Junction -Path $Target -Target $Skill.FullName -ErrorAction Stop | Out-Null
      }
      else {
        New-Item -ItemType SymbolicLink -Path $Target -Target $Skill.FullName -ErrorAction Stop | Out-Null
      }
      $Linked = $true
    }
    catch {
      $Partial = Get-InstallerItem $Target
      if ($null -ne $Partial) {
        Remove-InstallerTree $Partial
      }
    }
  }

  if ($Linked) {
    Write-Output "  + $($Skill.Name) -> $($Skill.FullName)"
    continue
  }

  Copy-Item -Path $Skill.FullName -Destination $Target -Recurse
  $Lines = @(
    "source: $($Skill.FullName)"
    "commit: $Commit"
    "installed: $(Get-Date -Date ([DateTime]::UtcNow) -Format 'yyyy-MM-ddTHH:mm:ssZ')"
  )
  $Lines | Set-Content -Path (Join-Path $Target $Marker) -Encoding utf8
  if ($UseLink) {
    Write-Output "  + $($Skill.Name) (copied; link unavailable)"
  }
  else {
    Write-Output "  + $($Skill.Name) (copied)"
  }
}
