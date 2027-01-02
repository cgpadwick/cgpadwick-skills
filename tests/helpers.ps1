function Test-PSTestReparsePoint {
  param([System.Management.Automation.PSObject]$Item)

  return $null -ne $Item -and (
    $null -ne $Item.LinkType -or
    ($Item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0
  )
}

function Remove-PSTestReparsePoint {
  param([System.Management.Automation.PSObject]$Item)

  if ($Item.PSIsContainer) {
    [System.IO.Directory]::Delete($Item.FullName, $false)
  }
  else {
    [System.IO.File]::Delete($Item.FullName)
  }
}

function Remove-PSTestTree {
  param([string]$Path)

  $Item = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
  if ($null -eq $Item) { return }

  if (Test-PSTestReparsePoint $Item) {
    Remove-PSTestReparsePoint $Item
    return
  }

  if ($Item.PSIsContainer) {
    foreach ($Child in Get-ChildItem -LiteralPath $Path -Force) {
      Remove-PSTestTree -Path $Child.FullName
    }
    [System.IO.Directory]::Delete($Path, $false)
  }
  else {
    [System.IO.File]::Delete($Path)
  }
}
