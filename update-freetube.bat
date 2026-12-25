<# :
@echo off
rem Updates this portable folder to the latest build. Your data folder is not touched.
title Update FreeTube
set "HERE=%~dp0"
set "SELF=%~f0"
rem The update also replaces this file, so everything has to be in one block, as that is read completely before it runs
(
  powershell -NoProfile -ExecutionPolicy Bypass -Command "Invoke-Expression (Get-Content -Raw -LiteralPath $env:SELF)"
  rem 2 means that FreeTube was started again
  if not errorlevel 2 pause
  exit
)
#>
$ErrorActionPreference = 'Stop'
# Not just the names, as other programs like Git bring their own versions
$curl = Join-Path $env:SystemRoot 'System32\curl.exe'
$tar = Join-Path $env:SystemRoot 'System32\tar.exe'
$page = 'https://hattdroid.github.io/Freetube-portable-touch/'
$releases = 'https://github.com/HattDroid/Freetube-portable-touch/releases/download/'
$work = Join-Path $env:HERE "update.partial-$PID"
$old = Join-Path $work 'old'
$last = Join-Path $env:HERE 'last-update.txt'
$replaced = New-Object System.Collections.ArrayList
$added = New-Object System.Collections.ArrayList
$keepWork = $false
$result = 1

# The update button in FreeTube sets this
$restart = $env:FREETUBE_RESTART -eq '1'
$env:FREETUBE_RESTART = $null

function Test-Running {
  [bool](Get-Process FreeTube -ErrorAction SilentlyContinue | Where-Object { -not $_.Path -or $_.Path.StartsWith($env:HERE, [StringComparison]::OrdinalIgnoreCase) })
}

try {
  Write-Host ''
  Write-Host 'UPDATE FREETUBE' -ForegroundColor Cyan
  Write-Host ''
  if (-not (Test-Path -LiteralPath (Join-Path $env:HERE 'FreeTube.exe'))) { throw 'FreeTube.exe is not in this folder. Put this file next to FreeTube.exe and run it again.' }

  # The registry has the real type of the PC, also when this runs in emulation
  $machine = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Environment').PROCESSOR_ARCHITECTURE
  $arch = if ($machine -eq 'ARM64') { 'arm64' } else { 'x64' }

  Write-Host "[1/3] Looking for the latest build for Windows $arch..."
  $html = (& $curl -fsSL --retry 2 $page) -join "`n"
  if ($LASTEXITCODE -ne 0) { throw "The download page could not be opened (curl code $LASTEXITCODE). Check your internet connection." }
  $match = [regex]::Match($html, 'href="(' + [regex]::Escape($releases) + '[^"]+)" data-file="win-' + $arch + '-portable-touch\.zip"')
  if (-not $match.Success) { throw "No Windows $arch build was found on $page" }
  $url = $match.Groups[1].Value
  $name = $url.Split('/')[-1]
  Write-Host "      $name"

  if ((Test-Path -LiteralPath $last) -and ((Get-Content -Raw -LiteralPath $last).Trim() -eq $url)) {
    Write-Host ''
    Write-Host 'You already have the latest build.' -ForegroundColor Green
    $result = 0
    return
  }
  if ($restart) {
    for ($i = 0; $i -lt 60 -and (Test-Running); $i++) { Start-Sleep -Milliseconds 500 }
  }
  if (Test-Running) { throw 'FreeTube is still running. Close it, then run this file again.' }

  Write-Host '[2/3] Downloading...'
  $new = Join-Path $work 'new'
  New-Item -ItemType Directory -Path $new, $old | Out-Null
  $zip = Join-Path $work 'new.zip'
  & $curl -fL --retry 2 --progress-bar -o $zip $url
  if ($LASTEXITCODE -ne 0) { throw "The download failed (curl code $LASTEXITCODE)." }
  & $tar -xf $zip -C $new
  if ($LASTEXITCODE -ne 0) { throw 'The downloaded file could not be extracted.' }
  $exe = @(Get-ChildItem -LiteralPath $new -Recurse -File -Filter 'FreeTube.exe')
  if ($exe.Count -ne 1) { throw 'The downloaded file does not contain FreeTube.' }

  # Move the old files away instead of overwriting them, so that they can be put back if something fails
  Write-Host '[3/3] Replacing the old files...'
  if (Test-Running) { throw 'FreeTube was started during the update. Close it, then run this file again.' }
  foreach ($item in Get-ChildItem -LiteralPath $exe[0].DirectoryName -Force) {
    if ('data', 'portable.txt', 'last-update.txt' -contains $item.Name) { continue }
    $target = Join-Path $env:HERE $item.Name
    if (Test-Path -LiteralPath $target) {
      Move-Item -LiteralPath $target -Destination (Join-Path $old $item.Name)
      [void]$replaced.Add($item.Name)
    }
    [void]$added.Add($item.Name)
    Move-Item -LiteralPath $item.FullName -Destination $target
  }
  Set-Content -LiteralPath $last -Value $url -Encoding ASCII

  Write-Host ''
  Write-Host 'DONE. FreeTube is up to date, and your data was not touched.' -ForegroundColor Green
  $result = 0
} catch {
  $reason = "$_"
  try {
    foreach ($name in $added) {
      $target = Join-Path $env:HERE $name
      if (Test-Path -LiteralPath $target) { Remove-Item -LiteralPath $target -Recurse -Force }
    }
    foreach ($name in $replaced) { Move-Item -LiteralPath (Join-Path $old $name) -Destination (Join-Path $env:HERE $name) }
  } catch { $keepWork = $true }
  Write-Host ''
  Write-Host 'THE UPDATE DID NOT FINISH' -ForegroundColor Red
  Write-Host $reason -ForegroundColor Red
  if ($keepWork) { Write-Host "Some old files could not be put back. They are in $old" -ForegroundColor Red }
  else { Write-Host 'Your current version and your data were not changed.' }
} finally {
  if (-not $keepWork -and (Test-Path -LiteralPath $work)) { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
  Write-Host ''
  if ($restart -and -not $keepWork -and -not (Test-Running)) {
    # FreeTube would cover the reason
    if ($result -ne 0) { [void](Read-Host 'Press Enter to start FreeTube again') }
    Start-Process -FilePath (Join-Path $env:HERE 'FreeTube.exe') -WorkingDirectory $env:HERE
    $result = 2
  }
  exit $result
}
