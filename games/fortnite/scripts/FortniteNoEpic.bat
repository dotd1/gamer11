@echo off
setlocal EnableDelayedExpansion
rem Start NoEpicWebHelper + Epic Games Launcher (WebView2 fix) and launch Fortnite.
rem
rem Because netprofm/NlaSvc are disabled on this PC, the Epic launcher often thinks it is offline and
rem launches Fortnite without a login token (game closes after ~5s). Firing Play right after a fresh
rem launcher start avoids that, and this script retries automatically if it still happens.

rem Use AimMod's fixed WebView2 runtime only if it is installed (a missing folder would break the launcher UI)
if exist "%LOCALAPPDATA%\AimMod\webview2-fixed\msedgewebview2.exe" set "WEBVIEW2_BROWSER_EXECUTABLE_FOLDER=%LOCALAPPDATA%\AimMod\webview2-fixed"
rem New Epic Games Launcher: a per-user install (the old Program Files launcher was removed)
set "EGL=%LOCALAPPDATA%\Epic Games\Launcher\EpicGamesLauncher.exe"
set "CPUJOB=C:\Tools\NoEpicWebHelper\StartInCpuJob.ps1"
set "FNURI=com.epicgames.launcher://apps/fn%%3A4fe75bbc5a674f4f9b356b5c90567da5%%3AFortnite?action=launch&silent=true"
set "SETRES=D:\reschange\nvcpl-reschange\nvclp-reschange\NV-SetRes.ps1"
rem Stretched resolution while playing, and the native one to go back to afterwards
set "GAME_W=1920" & set "GAME_H=1440" & set "GAME_HZ=360"
set "DESK_W=2560" & set "DESK_H=1440" & set "DESK_HZ=360"

rem NoEpicWebHelper: freezes the launcher's WebView2 UI while Fortnite runs (only one copy ever runs)
start "" "C:\Tools\NoEpicWebHelper\NoEpicWebHelper.exe"

tasklist /fi "imagename eq FortniteClient-Win64-Shipping.exe" | find /i "FortniteClient" >nul && (
    echo Fortnite is already running.
    goto :eof
)

rem Switch the desktop to the stretched resolution (temporary: a reboot/crash always comes back to native)
echo Switching to !GAME_W!x!GAME_H! @ !GAME_HZ!Hz ...
call :setres !GAME_W! !GAME_H! !GAME_HZ!

set TRY=0
:attempt
set /a TRY+=1
echo Launch attempt !TRY! ...
taskkill /f /im EpicGamesLauncher.exe >nul 2>&1
taskkill /f /im EpicWebHelper.exe >nul 2>&1
rem Start the launcher inside a job object limited to CPUs 1-7 (mask FE); Fortnite inherits it.
rem If that fails for any reason, fall back to a normal start.
powershell -NoProfile -ExecutionPolicy Bypass -File "%CPUJOB%" "%EGL%" 0xFE || start "" "%EGL%"
ping -n 4 127.0.0.1 >nul
start "" "%FNURI%"

rem Fortnite either starts (FortniteClient-Win64-Shipping*) or the bootstrapper quits within ~5s
ping -n 16 127.0.0.1 >nul
tasklist /fi "imagename eq FortniteClient-Win64-Shipping.exe" | find /i "FortniteClient" >nul && goto :ok

rem Only retry if the launcher's newest log shows the known "offline, no login token" failure.
rem Anything else (e.g. a Fortnite update downloading, slow EAC start) -> leave the launcher alone.
powershell -NoProfile -Command "$l = Get-ChildItem \"$env:LOCALAPPDATA\com.epicgames.eglv2\",\"$env:LOCALAPPDATA\Epic Games\Launcher\",\"$env:LOCALAPPDATA\EpicGamesLauncher\Saved\Logs\" -Recurse -Filter 'EpicGamesLauncher*.log' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime | Select-Object -Last 1; if ($l -and (Select-String -Path $l.FullName -Pattern 'ExchangeCodeSkippedOffline' -Quiet)) { exit 1 } else { exit 0 }"
if errorlevel 1 (
    if !TRY! lss 4 (
        echo Launcher thought it was offline - retrying...
        goto attempt
    )
    echo Fortnite did not start after !TRY! attempts. Open the launcher and press Play manually.
    call :setres !DESK_W! !DESK_H! !DESK_HZ!
    pause
    goto :eof
)
echo Fortnite hasn't started yet, but the launcher didn't report an error.
echo It may be updating or still loading - check the Epic Games Launcher window.
echo Resolution stays at !GAME_W!x!GAME_H!. Press a key to switch back to !DESK_W!x!DESK_H!.
pause
call :setres !DESK_W! !DESK_H! !DESK_HZ!
goto :eof

:ok
echo Fortnite started. NoEpicWebHelper will freeze the launcher UI shortly.
echo Leave this window open - it switches back to !DESK_W!x!DESK_H! when Fortnite closes.

:waitexit
ping -n 6 127.0.0.1 >nul
tasklist /fi "imagename eq FortniteClient-Win64-Shipping.exe" | find /i "FortniteClient" >nul && goto waitexit

echo Fortnite closed - switching back to !DESK_W!x!DESK_H! @ !DESK_HZ!Hz ...
call :setres !DESK_W! !DESK_H! !DESK_HZ!
goto :eof

rem ---- :setres W H HZ  - runs NV-SetRes.ps1 elevated (no prompt on this PC) and waits for it
:setres
powershell -NoProfile -Command "Start-Process powershell -Verb RunAs -Wait -WindowStyle Hidden -ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-File','\"%SETRES%\"','%1','%2','%3','-Temporary'"
exit /b
