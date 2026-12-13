@echo off
rem SPDX-License-Identifier: CC-BY-NC-4.0
rem Package the Windows release build as dist\apx-flight-manager-<version>-windows-x64.zip
rem   tool\package_windows.cmd [-Build]
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0package_windows.ps1" %*
exit /b %ERRORLEVEL%
