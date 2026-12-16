param(
  [Parameter(Mandatory = $true)][string]$Repo,
  [Parameter(Mandatory = $true)][string]$Label
)

$ErrorActionPreference = 'Stop'

# Mirrors the release-zip layout in build-lavvideo.yml (official 0.83 files +
# patched LAVVideo.ax + LICENSE/README/install.cmd/uninstall.cmd).
$officialFiles = @(
  'LAVAudio.ax',
  'LAVSplitter.ax',
  'avcodec-lav-63.dll',
  'avfilter-lav-12.dll',
  'avformat-lav-63.dll',
  'avutil-lav-61.dll',
  'swresample-lav-7.dll',
  'swscale-lav-10.dll',
  'libbluray.dll',
  'IntelQuickSyncDecoder.dll',
  'LAVFilters.Dependencies.manifest'
)

$archs = @(
  @{ Arch = 'x86'; BinDir = 'bin_Win32' },
  @{ Arch = 'x64'; BinDir = 'bin_x64' }
)

$work = Join-Path $env:RUNNER_TEMP 'lavfilters-pkg'
if (Test-Path $work) { Remove-Item -Recurse -Force $work }
New-Item -ItemType Directory -Force -Path $work | Out-Null

function Write-CrLf([string]$Path, [string]$Text) {
  $crlf = $Text.Replace("`r`n", "`n").Replace("`n", "`r`n")
  if (-not $crlf.EndsWith("`r`n")) { $crlf += "`r`n" }
  [System.IO.File]::WriteAllText($Path, $crlf, [System.Text.UTF8Encoding]::new($false))
}

foreach ($item in $archs) {
  $arch = $item.Arch
  $binDir = $item.BinDir
  $official = Join-Path $work "official-$arch"
  $zip = Join-Path $work "official-$arch.zip"

  Invoke-WebRequest -UseBasicParsing -Uri "https://github.com/Nevcairiel/LAVFilters/releases/download/0.83/LAVFilters-0.83-$arch.zip" -OutFile $zip
  Expand-Archive -Path $zip -DestinationPath $official -Force

  if (Test-Path $binDir) { Remove-Item -Recurse -Force $binDir }
  New-Item -ItemType Directory -Force -Path $binDir | Out-Null

  foreach ($name in $officialFiles) {
    $found = Get-ChildItem -Path $official -Recurse -File -Filter $name | Select-Object -First 1
    if (-not $found) { throw "Missing official file: $name ($arch)" }
    Copy-Item -LiteralPath $found.FullName -Destination (Join-Path $binDir $name)
  }

  $ax = Join-Path 'artifacts' "LAVVideo-$arch\LAVVideo.ax"
  if (-not (Test-Path -LiteralPath $ax)) { throw "Missing built LAVVideo.ax ($arch): $ax" }
  Copy-Item -LiteralPath $ax -Destination (Join-Path $binDir 'LAVVideo.ax')

  Copy-Item -LiteralPath 'COPYING' -Destination (Join-Path $binDir 'LICENSE')

  $readme = @"
LAVFilters 0.83 (tvtest-seek-fix) - $arch
============================================

Base: Nevcairiel/LAVFilters 0.83 (FFmpeg submodule 599d3a14)
Ref / Tag: $Label
Source (fork): https://github.com/$Repo

Version note: The installer and LAVVideo.ax report 0.83.0 because CI builds from a shallow clone without tags (LAV_VERSION_BUILD = 0).

Changes:
- Applied tvtest-seek-fix patch (aab883b equivalent in LAVVideo.cpp/.h).
- Only LAVVideo.ax is built by CI from the patched source.
- The other 11 runtime files are taken unmodified from official LAVFilters 0.83 ($arch).

Notice:
- Experimental build (use at your own risk / 自己責任でご利用ください).
- Binaries are UNSIGNED (no Authenticode code signature).
- Licensed under GNU GPL v2 (see LICENSE).

BFRC 併用時: インストーラ実行後は BlueskyFRCUtil で「グローバルモードを有効にする」を再適用してください。
再適用したくない場合は zip を手動で差し替えてください（登録は維持されます）。

Install / Uninstall:
- 管理者として install.cmd を実行してください (Run install.cmd as Administrator).
- アンインストールは uninstall.cmd を管理者として実行してください (Run uninstall.cmd as Administrator).
"@
  Write-CrLf (Join-Path $binDir 'README-tvtest-seek-fix.txt') $readme

  if ($arch -eq 'x64') {
    $regCmd = 'regsvr32.exe'
  } else {
    $regCmd = '%WINDIR%\SysWOW64\regsvr32.exe'
  }

  $install = @"
@echo off
setlocal
for %%F in (LAVSplitter.ax LAVAudio.ax LAVVideo.ax) do (
  "$regCmd" /s "%~dp0%%F"
  if errorlevel 1 (
    echo Failed to register %%F. Please run as Administrator.
    pause
    exit /b 1
  )
)
echo Registered LAV Filters ($arch).
pause
"@
  Write-CrLf (Join-Path $binDir 'install.cmd') $install

  $uninstall = @"
@echo off
setlocal
for %%F in (LAVVideo.ax LAVAudio.ax LAVSplitter.ax) do (
  "$regCmd" /u /s "%~dp0%%F"
  if errorlevel 1 (
    echo Failed to unregister %%F. Please run as Administrator.
    pause
    exit /b 1
  )
)
echo Unregistered LAV Filters ($arch).
pause
"@
  Write-CrLf (Join-Path $binDir 'uninstall.cmd') $uninstall
}
