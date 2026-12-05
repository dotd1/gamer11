@ECHO OFF
TITLE Kill Steam WebHelper
COLOR 0E

ECHO ================================================
ECHO   Steam WebHelper Killer
ECHO   Terminates all steamwebhelper.exe processes
ECHO   to free up RAM and GPU memory.
ECHO ================================================
ECHO.

REM -- Check if WebHelper is running --
tasklist /fi "imagename eq steamwebhelper.exe" 2>nul | find /i "steamwebhelper.exe" >nul
IF ERRORLEVEL 1 GOTO :notrunning

ECHO [*] steamwebhelper.exe found. Terminating...
taskkill /f /t /im steamwebhelper.exe >nul 2>&1

REM -- give Windows a moment, then verify --
timeout /t 1 /nobreak >nul
tasklist /fi "imagename eq steamwebhelper.exe" 2>nul | find /i "steamwebhelper.exe" >nul
IF ERRORLEVEL 1 (
    ECHO [+] Steam WebHelper successfully killed.
    ECHO     Store, Community, and Library tabs will no
    ECHO     longer load inside the Steam client.
    ECHO     Note: Steam may relaunch it when you open its window.
) ELSE (
    ECHO [-] steamwebhelper.exe is still running.
    ECHO     Steam may have restarted it, or this script
    ECHO     needs to be run as Administrator.
)
GOTO :end

:notrunning
ECHO [!] Steam WebHelper is not currently running.

:end
ECHO.
timeout /t 4 /nobreak >nul
exit /b
