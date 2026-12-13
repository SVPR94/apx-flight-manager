# SPDX-License-Identifier: CC-BY-NC-4.0
# Copyright (c) 2026 Savita Pawar <savitapawar0402@gmail.com>
# Author: Savita Pawar (SVPR94)
# Created: 2026
<#
.SYNOPSIS
    Windows build environment for APX Flight Manager (Flutter desktop),
    and optionally the release build. Counterpart of tool/setup_linux_env.sh.

.DESCRIPTION
    Each step is skipped when already satisfied:
      1. Git (portable, into .tools\git) when git is not on PATH.
      2. Flutter (pinned version) into .tools\flutter, unless a flutter of
         that version is already on PATH.
      3. Visual Studio 2022 Build Tools with the C++ desktop workload
         (needs administrator rights: Windows asks for approval once).
      4. Developer Mode (Flutter plugins need symlinks) and Win32 long paths
         (plugin build logs exceed 260 characters); administrator rights,
         one Windows approval for both.
      5. flutter pub get, flutter doctor.
      6. .tools\env.ps1 / .tools\env.cmd for the current shell and, unless
         -NoPersist, Flutter and Git on the user PATH.
      7. With -Build: flutter build windows --release, and checks the .exe.

    All paths are derived from this script's location or from Windows'
    own environment variables; nothing machine-specific is hard-coded.

.PARAMETER Build
    Also build the release .exe and verify it.
.PARAMETER NoPersist
    Do not modify the user PATH.
.PARAMETER SkipAdmin
    Never request elevation; only report what is missing.

.EXAMPLE
    tool\setup_windows_env.cmd -Build
#>
[CmdletBinding()]
param(
    [switch]$Build,
    [switch]$NoPersist,
    [switch]$SkipAdmin
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 3

# Pinned versions (bump deliberately; keep in step with the README).
$FlutterVersion = '3.47.9'
$FlutterSha256  = 'd8e2b5977e09082c6440f89dc1aa887b94c8fbcc3b39222797046295a3f68a9e'
$GitVersion     = '2.56.1.2'
$GitTag         = 'v2.56.1.windows.2'
$NuGetVersion   = 'v6.14.0'      # flutter_tts' Windows CMake needs nuget.exe on PATH

$RepoRoot  = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$AppDir    = Join-Path $RepoRoot 'apps\flight_manager'
$ToolsDir  = Join-Path $RepoRoot '.tools'
$CacheDir  = Join-Path $ToolsDir 'downloads'
$ExeRel    = 'build\windows\x64\runner\Release\apx_flight_manager.exe'

function Write-Log([string]$m)  { Write-Host "[APX FM setup] $m" -ForegroundColor Cyan }
function Write-Warn([string]$m) { Write-Host "[APX FM setup] WARNING: $m" -ForegroundColor Yellow }
function Assert-Ok([string]$what) { if ($LASTEXITCODE -ne 0) { throw "$what failed (exit $LASTEXITCODE)" } }

function Invoke-Download([string]$url, [string]$dest) {
    if (Test-Path $dest) { return }
    New-Item -ItemType Directory -Force -Path (Split-Path $dest) | Out-Null
    $part = "$dest.part"
    $curl = Get-Command curl.exe -ErrorAction SilentlyContinue
    if ($curl) {
        & $curl.Source -fL --retry 3 --retry-delay 2 -o $part $url
        if ($LASTEXITCODE -ne 0) { throw "Download failed ($LASTEXITCODE): $url" }
    } else {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $old = $ProgressPreference; $ProgressPreference = 'SilentlyContinue'
        try { Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $part } finally { $ProgressPreference = $old }
    }
    Move-Item -Force $part $dest
}

function Test-Admin {
    ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
        [Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Invoke-Elevated([string]$exe, [string[]]$argv, [string]$why) {
    if (Test-Admin) {
        $p = Start-Process -FilePath $exe -ArgumentList $argv -Wait -PassThru
    } elseif ($SkipAdmin) {
        throw "$why needs administrator rights (re-run without -SkipAdmin, or do it by hand)."
    } else {
        Write-Log "$why needs administrator rights: approve the Windows prompt."
        try {
            $p = Start-Process -FilePath $exe -ArgumentList $argv -Verb RunAs -Wait -PassThru
        } catch {
            throw "$why was not approved (the Windows prompt was cancelled). Re-run to be asked again, or do it by hand."
        }
    }
    return $p.ExitCode
}

# --------------------------------------------------------------------- Git
function Initialize-Git {
    $g = Get-Command git.exe -ErrorAction SilentlyContinue
    if ($g) {
        Write-Log 'Using Git from PATH.'
        # Keep our own portable Git (inside this repo) on the user PATH on re-runs.
        $d = Split-Path -Parent $g.Source
        if ($d.StartsWith($RepoRoot + '\', [StringComparison]::OrdinalIgnoreCase)) { return $d }
        return $null
    }
    $dir = Join-Path $ToolsDir 'git'
    if (-not (Test-Path (Join-Path $dir 'cmd\git.exe'))) {
        $name = "PortableGit-$GitVersion-64-bit.7z.exe"
        $sfx = Join-Path $CacheDir $name
        Write-Log "Installing portable Git $GitVersion into .tools\git ..."
        Invoke-Download "https://github.com/git-for-windows/git/releases/download/$GitTag/$name" $sfx
        $p = Start-Process -FilePath $sfx -Wait -PassThru -ArgumentList @("-o`"$dir`"", '-y')
        if ($p.ExitCode -ne 0) { throw "PortableGit extraction failed ($($p.ExitCode))" }
    }
    return (Join-Path $dir 'cmd')
}

# ------------------------------------------------------------------- NuGet
function Initialize-NuGet {
    # flutter_tts' windows/CMakeLists.txt runs find_program(nuget) to fetch
    # C++/WinRT; Visual Studio Build Tools do not ship nuget.exe.
    $n = Get-Command nuget.exe -ErrorAction SilentlyContinue
    if ($n) {
        $d = Split-Path -Parent $n.Source
        if ($d.StartsWith($RepoRoot + '\', [StringComparison]::OrdinalIgnoreCase)) { return $d }
        Write-Log 'Using NuGet from PATH.'; return $null
    }
    $dir = Join-Path $ToolsDir 'nuget'
    $exe = Join-Path $dir 'nuget.exe'
    if (-not (Test-Path $exe)) {
        Write-Log "Installing nuget.exe $NuGetVersion into .tools\nuget ..."
        Invoke-Download "https://dist.nuget.org/win-x86-commandline/$NuGetVersion/nuget.exe" $exe
    }
    return $dir
}

# ----------------------------------------------------------------- Flutter
function Get-FlutterVersion([string]$flutterBat) {
    # bin\cache\flutter.version.json is written by the SDK itself; reading
    # it avoids running the (slow) tool just to learn the version.
    $root = Split-Path -Parent (Split-Path -Parent $flutterBat)
    $vj = Join-Path $root 'bin\cache\flutter.version.json'
    if (Test-Path $vj) { try { return (Get-Content -Raw $vj | ConvertFrom-Json).frameworkVersion } catch { } }
    $vf = Join-Path $root 'version'
    if (Test-Path $vf) { return (Get-Content $vf -TotalCount 1).Trim() }
    return $null
}

function Initialize-Flutter {
    $onPath = Get-Command flutter.bat -ErrorAction SilentlyContinue
    if ($onPath -and -not $onPath.Source.StartsWith($ToolsDir, [StringComparison]::OrdinalIgnoreCase)) {
        $v = Get-FlutterVersion $onPath.Source
        if ($v -eq $FlutterVersion) { Write-Log "Using Flutter $v from PATH."; return (Split-Path $onPath.Source) }
        Write-Warn "Flutter on PATH is $v, this project pins ${FlutterVersion}: installing the pinned one into .tools\flutter."
    }
    $dir = Join-Path $ToolsDir 'flutter'
    $bat = Join-Path $dir 'bin\flutter.bat'
    if ((Test-Path $bat) -and (Get-FlutterVersion $bat) -eq $FlutterVersion) { return (Split-Path $bat) }

    $name = "flutter_windows_$FlutterVersion-stable.zip"
    $zip = Join-Path $CacheDir $name
    Write-Log "Downloading Flutter $FlutterVersion (~1 GB)..."
    Invoke-Download "https://storage.googleapis.com/flutter_infra_release/releases/stable/windows/$name" $zip
    $hash = (Get-FileHash -Algorithm SHA256 $zip).Hash.ToLowerInvariant()
    if ($hash -ne $FlutterSha256) {
        Remove-Item -Force $zip
        throw "Flutter archive checksum mismatch ($hash); download removed, re-run to retry."
    }
    Write-Log 'Extracting Flutter into .tools\flutter ...'
    Remove-Item -Recurse -Force $dir -ErrorAction SilentlyContinue
    $tar = Get-Command tar.exe -ErrorAction SilentlyContinue
    if ($tar) { & $tar.Source -xf $zip -C $ToolsDir; Assert-Ok 'tar' }    # archive top level is flutter\
    else      { Expand-Archive -Path $zip -DestinationPath $ToolsDir -Force }
    if (-not (Test-Path $bat)) { throw "Flutter extraction did not produce $bat" }
    return (Split-Path $bat)
}

# ---------------------------------------------------------- Visual Studio
function Get-VsWhere {
    $pf86 = [Environment]::GetFolderPath('ProgramFilesX86')
    $vswhere = Join-Path $pf86 'Microsoft Visual Studio\Installer\vswhere.exe'
    if (Test-Path $vswhere) { return $vswhere }
    return $null
}

function Test-VisualStudioCpp {
    $vswhere = Get-VsWhere
    if (-not $vswhere) { return $false }
    $path = & $vswhere -products * -latest -prerelease -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 `
        Microsoft.VisualStudio.Component.VC.CMake.Project -property installationPath
    return [bool]$path
}

function Initialize-VisualStudio {
    if (Test-VisualStudioCpp) { Write-Log 'Visual Studio with the C++ desktop tools found.'; return }
    $boot = Join-Path $CacheDir 'vs_BuildTools.exe'
    Invoke-Download 'https://aka.ms/vs/17/release/vs_BuildTools.exe' $boot
    Write-Log 'Installing Visual Studio 2022 Build Tools (C++ desktop workload, several GB; 10-30 min)...'
    $argv = @('--passive', '--wait', '--norestart', '--nocache',
              '--add', 'Microsoft.VisualStudio.Workload.VCTools',
              '--add', 'Microsoft.VisualStudio.Component.VC.Tools.x86.x64',
              '--add', 'Microsoft.VisualStudio.Component.VC.CMake.Project',
              '--add', 'Microsoft.VisualStudio.Component.Windows11SDK.22621',
              '--includeRecommended')
    $rc = Invoke-Elevated $boot $argv 'Installing Visual Studio Build Tools'
    # 3010 = success, reboot recommended.
    if ($rc -ne 0 -and $rc -ne 3010) { throw "Visual Studio Build Tools installer failed (exit $rc)" }
    if ($rc -eq 3010) { Write-Warn 'Visual Studio asks for a reboot; the build usually works before it.' }
    if (-not (Test-VisualStudioCpp)) { throw 'Visual Studio C++ tools still not detected after install.' }
}

# ------------------------------------------------ Windows system settings
# Two machine-wide switches the Windows build needs:
#   Developer Mode - Flutter links plugins into the build with symlinks.
#   Long paths     - media_kit's MSBuild logs under build\ exceed 260 chars.
$SystemSettings = @(
    @{ Name = 'Developer Mode (symlinks for Flutter plugins)'
       Key = 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock'
       Value = 'AllowDevelopmentWithoutDevLicense'
       Manual = 'Settings > For developers > Developer Mode' },
    @{ Name = 'Win32 long paths (paths over 260 characters)'
       Key = 'HKLM\SYSTEM\CurrentControlSet\Control\FileSystem'
       Value = 'LongPathsEnabled'
       Manual = 'gpedit: Computer Configuration > Administrative Templates > System > Filesystem > Enable Win32 long paths' }
)

function Test-SystemSetting($s) {
    $v = Get-ItemProperty -Path ('Registry::' + $s.Key) -ErrorAction SilentlyContinue
    return ($v -and ($v.PSObject.Properties.Name -contains $s.Value) -and $v.($s.Value) -eq 1)
}

function Initialize-SystemSettings {
    $missing = @($SystemSettings | Where-Object { -not (Test-SystemSetting $_) })
    foreach ($s in $SystemSettings) { if ($missing -notcontains $s) { Write-Log "$($s.Name): on." } }
    if (-not $missing) { return }
    # One elevated cmd for all of them, so Windows asks only once.
    # Unquoted on purpose: cmd /c strips a leading quote pair, and none of
    # the keys contains spaces; reg.exe resolves from System32.
    $cmds = $missing | ForEach-Object { "reg.exe add $($_.Key) /v $($_.Value) /t REG_DWORD /d 1 /f" }
    $cmdExe = Join-Path ([Environment]::SystemDirectory) 'cmd.exe'
    $names = ($missing | ForEach-Object { $_.Name }) -join ' and '
    Invoke-Elevated $cmdExe @('/c', ($cmds -join ' && ')) "Turning on $names" | Out-Null
    foreach ($s in $missing) {
        if (-not (Test-SystemSetting $s)) { throw "Could not turn on $($s.Name). Turn it on by hand ($($s.Manual)), then re-run." }
        Write-Log "$($s.Name): turned on."
    }
}

# -------------------------------------------------------------- PATH/env
function Write-EnvFiles([string[]]$relDirs) {
    $ps = @('# Generated by tool/setup_windows_env.ps1 - dot-source to build APX Flight Manager in this shell:',
            '#   . .tools\env.ps1',
            '$_apxRoot = Split-Path -Parent $PSScriptRoot')
    $cmd = @('@rem Generated by tool/setup_windows_env.ps1 - call to build APX Flight Manager in this shell:',
             '@rem   call .tools\env.cmd',
             '@set "_APX_ROOT=%~dp0.."')
    foreach ($r in $relDirs) {
        $ps  += "`$_d = Join-Path `$_apxRoot '$r'; if ((Test-Path `$_d) -and ((`$env:PATH -split ';') -notcontains `$_d)) { `$env:PATH = `"`$_d;`$env:PATH`" }"
        $cmd += "@if exist `"%_APX_ROOT%\$r`" set `"PATH=%_APX_ROOT%\$r;%PATH%`""
    }
    $ps  += 'Remove-Variable _apxRoot, _d -ErrorAction SilentlyContinue'
    $cmd += '@set "_APX_ROOT="'
    Set-Content -Encoding ASCII -Path (Join-Path $ToolsDir 'env.ps1') -Value $ps
    Set-Content -Encoding ASCII -Path (Join-Path $ToolsDir 'env.cmd') -Value $cmd
}

function Set-UserPath([string[]]$dirs) {
    $cur = [Environment]::GetEnvironmentVariable('Path', 'User')
    $keep = @(($cur -split ';') | Where-Object { $_ -and -not $_.StartsWith($RepoRoot + '\', [StringComparison]::OrdinalIgnoreCase) })
    $new = ($keep + @($dirs | Where-Object { $_ })) -join ';'
    if ($new -ne $cur) {
        [Environment]::SetEnvironmentVariable('Path', $new, 'User')
        Write-Log 'User PATH updated (new terminals pick it up).'
    }
}

# ====================================================================== main
New-Item -ItemType Directory -Force -Path $ToolsDir, $CacheDir | Out-Null

$gitDir = Initialize-Git
$flutterBin = Initialize-Flutter
$nugetDir = Initialize-NuGet
$dirs = @($flutterBin, $gitDir, $nugetDir) | Where-Object { $_ }
foreach ($d in $dirs) { if (($env:PATH -split ';') -notcontains $d) { $env:PATH = "$d;$env:PATH" } }

Initialize-VisualStudio
Initialize-SystemSettings

$local = @($dirs | Where-Object { $_.StartsWith($RepoRoot + '\', [StringComparison]::OrdinalIgnoreCase) })
Write-EnvFiles @($local | ForEach-Object { $_.Substring($RepoRoot.Length).TrimStart('\') })
if (-not $NoPersist) { Set-UserPath $local }

$flutter = Join-Path $flutterBin 'flutter.bat'
Push-Location $RepoRoot
try {
    Write-Log 'flutter pub get (resolves the app and every package)...'
    & $flutter --suppress-analytics pub get; Assert-Ok 'flutter pub get'
    & $flutter --suppress-analytics doctor
} finally { Pop-Location }

if ($Build) {
    Push-Location $AppDir
    try {
        # If an earlier configure failed before the Flutter template set
        # CMAKE_INSTALL_PREFIX (e.g. nuget missing), the cache keeps CMake's
        # default (Program Files) and the install step fails without admin
        # rights. Drop such a stale cache so it is configured afresh.
        $cache = Join-Path $AppDir 'build\windows\x64\CMakeCache.txt'
        if ((Test-Path $cache) -and
            -not (Select-String -Path $cache -SimpleMatch -Quiet -Pattern 'CMAKE_INSTALL_PREFIX:PATH=$<TARGET_FILE_DIR:')) {
            Write-Log 'Removing a stale CMake cache (install folder outside the build tree).'
            Remove-Item -Force $cache
        }
        Write-Log 'flutter build windows --release ...'
        & $flutter --suppress-analytics build windows --release; Assert-Ok 'flutter build windows'
    } finally { Pop-Location }
    $exe = Join-Path $AppDir $ExeRel
    if (-not (Test-Path $exe)) { throw "Build finished but $exe is missing." }
    $info = Get-Item $exe
    Write-Log ("Built {0} ({1:N1} MB, {2})" -f $info.FullName, ($info.Length / 1MB), $info.LastWriteTime)
    Write-Log 'Ship the whole Release folder (DLLs and data\ next to the .exe).'
} else {
    Write-Log 'Done. Build with:  tool\setup_windows_env.cmd -Build'
    Write-Host "    or: cd apps\flight_manager; flutter build windows --release"
}
