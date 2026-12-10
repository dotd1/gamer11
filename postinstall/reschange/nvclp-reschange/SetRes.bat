@echo off
setlocal
:: Usage:
::   SetRes.bat 1920 1080          (keeps current refresh rate if it exists at that res)
::   SetRes.bat 2560 1440 165
::   SetRes.bat 1920 1080 60 -Display \\.\DISPLAY2
::   SetRes.bat -List
:: NV-SetRes.ps1 must be in the same folder as this .bat

if "%~1"=="" goto :help
if /i "%~1"=="-h"     goto :help
if /i "%~1"=="-help"  goto :help
if /i "%~1"=="--help" goto :help
if    "%~1"=="/?"     goto :help

if /i "%~1"=="-List" (
  powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0NV-SetRes.ps1" -List
  exit /b
)

:: Self-elevate: starting the NVIDIA services needs admin
net session >nul 2>&1
if errorlevel 1 (
  powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -ArgumentList '%*' -Verb RunAs"
  exit /b
)

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0NV-SetRes.ps1" %*
if errorlevel 1 pause
exit /b %errorlevel%

:help
echo(
echo  SetRes - switch display resolution (NVIDIA services are started and restored)
echo(
echo  Usage:
echo    %~nx0 WIDTH HEIGHT [REFRESH] [options]
echo    %~nx0 -List
echo    %~nx0 -h ^| -help
echo(
echo  Arguments:
echo    WIDTH HEIGHT    Resolution to set, e.g. 1920 1080
echo    REFRESH         Refresh rate in Hz. If omitted, keeps the current rate
echo                    if available at that resolution, otherwise the highest.
echo(
echo  Options:
echo    -Display NAME   Target monitor, e.g. \\.\DISPLAY2 (default: primary)
echo    -Temporary      Don't save the mode; reverts on reboot/logoff
echo    -KeepServices   Leave the NVIDIA services running afterwards
echo    -List           Show monitors and all supported modes
echo    -h, -help       Show this help
echo(
echo  Examples:
echo    %~nx0 1920 1080 240
echo    %~nx0 1280 960 240 -Display \\.\DISPLAY1 -Temporary
echo    %~nx0 1920 1080 60 -Display \\.\DISPLAY2
echo(
echo  Notes: needs admin (prompts automatically). NV-SetRes.ps1 must be in
echo         the same folder as this .bat.
echo(
exit /b 0
