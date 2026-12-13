# SPDX-License-Identifier: CC-BY-NC-4.0
# Copyright (c) 2026 Savita Pawar <savitapawar0402@gmail.com>
# Author: Savita Pawar (SVPR94)
# Created: 2026
<#
.SYNOPSIS
    Package the APX Flight Manager Windows release build as a zip for a
    GitHub release.

.DESCRIPTION
    Takes apps\flight_manager\build\windows\x64\runner\Release (build it first
    with tool\setup_windows_env.cmd -Build, or pass -Build), adds the Visual C++
    runtime DLLs from the installed Visual Studio redistributable folder (so the
    app starts on PCs without the VC++ redistributable) and writes
        dist\apx-flight-manager-<version>-windows-x64.zip
        dist\apx-flight-manager-<version>-windows-x64.zip.sha256
    <version> is the pubspec version without the build number. The zip holds
    one top-level folder; unzip anywhere and run apx_flight_manager.exe.

.PARAMETER Build  Run tool\setup_windows_env.ps1 -Build first.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File tool\package_windows.ps1
#>
[CmdletBinding()]
param([switch]$Build)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 3

$RepoRoot   = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$AppDir     = Join-Path $RepoRoot 'apps\flight_manager'
$ReleaseDir = Join-Path $AppDir 'build\windows\x64\runner\Release'
$DistDir    = Join-Path $RepoRoot 'dist'

function Write-Log([string]$m) { Write-Host "[APX package] $m" -ForegroundColor Cyan }

if ($Build) {
    & (Join-Path $PSScriptRoot 'setup_windows_env.ps1') -Build -NoPersist
    if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { throw "Release build failed ($LASTEXITCODE)" }
}
$exe = Join-Path $ReleaseDir 'apx_flight_manager.exe'
if (-not (Test-Path $exe)) { throw "No release build at $ReleaseDir. Run:  tool\setup_windows_env.cmd -Build" }

$line = Select-String -Path (Join-Path $AppDir 'pubspec.yaml') -Pattern '^version:\s*([0-9][^+\s]*)' | Select-Object -First 1
if (-not $line) { throw 'No version: in apps\flight_manager\pubspec.yaml' }
$version = $line.Matches[0].Groups[1].Value
$name = "apx-flight-manager-$version-windows-x64"

# Visual C++ runtime (app-local copies of the redistributable DLLs).
$crt = $null
$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
if (Test-Path $vswhere) {
    $vs = & $vswhere -latest -products * -property installationPath
    if ($vs) {
        $crt = Get-ChildItem (Join-Path $vs 'VC\Redist\MSVC') -Directory -ErrorAction SilentlyContinue |
               Where-Object { $_.Name -match '^\d+\.\d+\.\d+$' } | Sort-Object { [version]$_.Name } -Descending |
               ForEach-Object { Get-ChildItem (Join-Path $_.FullName 'x64') -Directory -Filter 'Microsoft.VC*.CRT' -ErrorAction SilentlyContinue } |
               Select-Object -First 1
    }
}
if (-not $crt) { throw 'Visual C++ redistributable DLLs not found (Visual Studio Build Tools with the C++ workload).' }

$stage = Join-Path $DistDir $name
$zip   = Join-Path $DistDir "$name.zip"
Remove-Item -Recurse -Force $stage, $zip, "$zip.sha256" -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path $stage | Out-Null

Write-Log "Staging $name ..."
Copy-Item -Recurse -Path (Join-Path $ReleaseDir '*') -Destination $stage
Copy-Item -Path (Join-Path $crt.FullName 'msvcp140*.dll'), (Join-Path $crt.FullName 'vcruntime140*.dll') -Destination $stage
Copy-Item -Path (Join-Path $RepoRoot 'LICENSE') -Destination $stage

Write-Log "Writing $zip ..."
Push-Location $DistDir
try {
    & tar.exe -a -c -f "$name.zip" $name
    if ($LASTEXITCODE -ne 0) { throw 'tar failed to create the zip' }
} finally { Pop-Location }
Remove-Item -Recurse -Force $stage

$hash = (Get-FileHash -Algorithm SHA256 $zip).Hash.ToLowerInvariant()
Set-Content -Encoding ASCII -Path "$zip.sha256" -Value "$hash  $name.zip"
Write-Log ("Done: {0} ({1:N1} MB)" -f $zip, ((Get-Item $zip).Length / 1MB))
Write-Host "    sha256 $hash"
