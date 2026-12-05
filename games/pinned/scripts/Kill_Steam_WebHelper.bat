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

IF %ERRORLEVEL%==0 (
    ECHO [*] steamwebhelper.exe found. Terminating...
    taskkill /f /im steamwebhelper.exe >nul 2>&1
    IF %ERRORLEVEL%==0 (
        ECHO [+] Steam WebHelper successfully killed.
        ECHO     Store, Community, and Library tabs will no
        ECHO     longer load inside the Steam client.
    ) ELSE (
        ECHO [-] Failed to kill Steam WebHelper.
        ECHO     Try running this script as Administrator.
    )
) ELSE (
    ECHO [!] Steam WebHelper is not currently running.
)

ECHO.
timeout /t 4 /nobreak >nul
exit