@ECHO OFF
SETLOCAL ENABLEDELAYEDEXPANSION
TITLE Kill Steam Entirely
COLOR 0C

ECHO ================================================
ECHO   Steam Full Shutdown
ECHO   Terminates Steam and all related processes.
ECHO ================================================
ECHO.

REM -- steam.exe first, so it can't respawn its helpers --
SET PROCS=steam.exe steamwebhelper.exe gameoverlayui.exe gameoverlayui64.exe streaming_client.exe steamerrorreporter.exe steamerrorreporter64.exe steamservice.exe

ECHO [*] Shutting down Steam processes...
ECHO.

FOR %%P IN (%PROCS%) DO (
    tasklist /fi "imagename eq %%P" 2>nul | find /i "%%P" >nul
    IF !ERRORLEVEL!==0 (
        taskkill /f /t /im %%P >nul 2>&1
        IF !ERRORLEVEL!==0 (
            ECHO [+] Killed: %%P
        ) ELSE (
            ECHO [!] Could not kill: %%P  ^(try Run as administrator^)
        )
    ) ELSE (
        ECHO [-] Not running: %%P
    )
)

REM -- Steam Client Service runs as SYSTEM; stop it properly if it is up --
sc query "Steam Client Service" 2>nul | find /i "RUNNING" >nul
IF !ERRORLEVEL!==0 (
    net stop "Steam Client Service" >nul 2>&1
    IF !ERRORLEVEL!==0 (
        ECHO [+] Stopped: Steam Client Service
    ) ELSE (
        ECHO [!] Could not stop Steam Client Service  ^(try Run as administrator^)
    )
)

ECHO.
ECHO [*] Verifying no Steam processes remain...
timeout /t 1 /nobreak >nul
SET LEFT=
FOR %%P IN (%PROCS%) DO (
    tasklist /fi "imagename eq %%P" 2>nul | find /i "%%P" >nul
    IF !ERRORLEVEL!==0 (
        taskkill /f /t /im %%P >nul 2>&1
        SET LEFT=!LEFT! %%P
    )
)
IF DEFINED LEFT (
    timeout /t 1 /nobreak >nul
    SET STILL=
    FOR %%P IN (!LEFT!) DO (
        tasklist /fi "imagename eq %%P" 2>nul | find /i "%%P" >nul
        IF !ERRORLEVEL!==0 SET STILL=!STILL! %%P
    )
    IF DEFINED STILL (
        ECHO [!] Still running:!STILL!
        ECHO     Try running this script as Administrator.
    ) ELSE (
        ECHO [+] Steam fully terminated.
    )
) ELSE (
    ECHO [+] Steam fully terminated.
)

ECHO.
timeout /t 4 /nobreak >nul
