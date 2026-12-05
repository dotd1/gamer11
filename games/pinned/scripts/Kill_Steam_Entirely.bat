@ECHO OFF
SETLOCAL ENABLEDELAYEDEXPANSION
TITLE Kill Steam Entirely
COLOR 0C

ECHO ================================================
ECHO   Steam Full Shutdown
ECHO   Terminates Steam and all related processes.
ECHO ================================================
ECHO.

REM -- List of all known Steam-related processes --
SET PROCS=steam.exe steamwebhelper.exe steamservice.exe gameoverlayui.exe streaming_client.exe

ECHO [*] Shutting down Steam processes...
ECHO.

FOR %%P IN (%PROCS%) DO (
    tasklist /fi "imagename eq %%P" 2>nul | find /i "%%P" >nul
    IF !ERRORLEVEL!==0 (
        taskkill /f /im %%P >nul 2>&1
        ECHO [+] Killed: %%P
    ) ELSE (
        ECHO [-] Not running: %%P
    )
)

ECHO.
ECHO [*] Verifying no Steam processes remain...
tasklist /fi "imagename eq steam.exe" 2>nul | find /i "steam.exe" >nul
IF %ERRORLEVEL%==0 (
    ECHO [!] steam.exe still running. Trying again...
    taskkill /f /t /im steam.exe >nul 2>&1
) ELSE (
    ECHO [+] Steam fully terminated.
)

ECHO.
timeout /t 4 /nobreak >nul