@echo off
:: Starts the game, closes what it does not need, then closes itself.
:: Steam: right-click the game, Properties, Launch options:
::     C:\Tools\game-start.bat %command%
:: Other launch options go after %command%.
::
:: Closed: the WinRust search (rs-launcher, rs) and the Xbox services GamingServices, GamingServicesNet and
:: GameInputRedistService. They stay closed after the game; whatever still starts with Windows is back after a restart.
:: Closing them needs administrator rights, which Steam may not have. So a scheduled task does it: run
:: "Setup game-start.bat" as administrator once to add it. The game starts even without the task.
setlocal DisableDelayedExpansion
title game-start

:: No command after the .bat (a double-click): only close things.
if not "%~1"=="" start "" %*

schtasks /run /tn "gamer11 close for games" >nul 2>&1
if errorlevel 1 (
    echo The game starts, but nothing was closed: run "Setup game-start.bat" as administrator once.
    ping -n 6 127.0.0.1 >nul
    exit /b 1
)

:: Wait until all of them are gone, about 15 seconds at most.
for /l %%I in (1,1,13) do (
    call :Left
    if not defined LEFT exit /b 0
    ping -n 2 127.0.0.1 >nul
)
echo Still running:%LEFT%
ping -n 4 127.0.0.1 >nul
exit /b 1

:Left
set "LEFT="
for %%P in (rs-launcher.exe rs.exe gamingservices.exe gamingservicesnet.exe GameInputRedistService.exe) do (
    tasklist /fi "imagename eq %%P" /nh /fo csv 2>nul | find /i "%%P" >nul && call set "LEFT=%%LEFT%% %%P"
)
exit /b
