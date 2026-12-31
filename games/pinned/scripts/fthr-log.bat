@echo off
setlocal
title FTHR Clips (logging)

rem Runs FTHRclips.exe and saves everything it prints to a new log per run.
rem Optional: drag a different FTHRclips.exe onto this file to use that one.
set "EXE=%USERPROFILE%\Downloads\FTHR-Engine-v5-perf-win64\FTHR-Engine-v5-perf-win64\FTHRclips.exe"
if not "%~1"=="" set "EXE=%~1"
set "LOGS=%USERPROFILE%\.fthr\logs"

if not exist "%EXE%" (
    echo Not found: "%EXE%"
    pause
    exit /b 1
)
if not exist "%LOGS%" mkdir "%LOGS%"
for /f %%t in ('powershell -nop -c "Get-Date -Format yyyy-MM-dd_HH-mm-ss"') do set "STAMP=%%t"
set "LOG=%LOGS%\engine_%STAMP%.log"

echo FTHR is running. Log: "%LOG%"
echo Stop it with tray icon ^> Exit. Closing this window stops it too.

> "%LOG%" echo Started %STAMP%
>>"%LOG%" echo Exe: "%EXE%"
"%EXE%" >>"%LOG%" 2>&1
set "CODE=%ERRORLEVEL%"

rem The restart hotkey (Ctrl+Alt+Shift+F1) starts a new engine that keeps
rem writing to this log, so wait until the log is free before finishing.
set "NOTE="
:finish
2>nul (>>"%LOG%" echo Exited %DATE% %TIME% with code %CODE%%NOTE%) && goto finished
if not defined NOTE echo FTHR restarted. Still logging to the same file.
set "NOTE= from the first engine, restarted since"
ping -n 6 127.0.0.1 >nul
goto finish
:finished

if not "%CODE%"=="0" (
    echo.
    echo FTHR stopped with code %CODE%. Last lines of the log:
    powershell -nop -c "Get-Content -LiteralPath $env:LOG -Tail 15"
    pause
)
exit /b %CODE%