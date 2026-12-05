@echo off
setlocal ENABLEDELAYEDEXPANSION
 
:: ---- Admin check / self-elevate (VBScript UAC method, no loop) ----
>nul 2>&1 "%SYSTEMROOT%\system32\cacls.exe" "%SYSTEMROOT%\system32\config\system"
if '%errorlevel%' NEQ '0' (
    echo Requesting administrative privileges...
    goto UACPrompt
) else (
    goto gotAdmin
)
 
:UACPrompt
    echo Set UAC = CreateObject^("Shell.Application"^) > "%temp%\getadmin.vbs"
    echo UAC.ShellExecute "%~s0", "", "", "runas", 1 >> "%temp%\getadmin.vbs"
    "%temp%\getadmin.vbs"
    exit /B
 
:gotAdmin
    if exist "%temp%\getadmin.vbs" del "%temp%\getadmin.vbs"
    pushd "%CD%"
    CD /D "%~dp0"
:: ---------------------------------------------------------------------
 
:menu
cls
echo =====================================================================
echo [1] no [2] yes [3] Browser [4] Files [5](bloat) [6]22 sec [7]30 min [8]xmplay [9]killmusic
echo =====================================================================
set /p input=^>
if /i %input% == 1 goto DISABLE
if /i %input% == 2 goto ENABLE
if /i %input% == 3 goto Helium
if /i %input% == 4 goto Everything
if /i %input% == 5 goto Kill_Steam_WebHelper
if /i %input% == 6 goto Timer
if /i %input% == 7 goto Tajmer
if /i %input% == 8 goto 1by1
if /i %input% == 9 goto nomusic
 
:DISABLE
taskkill /im explorer.exe /f >nul 2>&1
taskkill /im runtimebroker.exe /f >nul 2>&1
taskkill /im SearchUI.exe /f >nul 2>&1
taskkill /im SearchApp.exe /f >nul 2>&1
taskkill /im SearchHost.exe /f >nul 2>&1
taskkill /im StartMenuExperienceHost.exe /f >nul 2>&1
taskkill /im ShellExperienceHost.exe /f >nul 2>&1
taskkill /im WmiPrvSE.exe /f >nul 2>&1
taskkill /im MSIAfterburner.exe /f >nul 2>&1
taskkill /im RetroBar.exe /f >nul 2>&1
taskkill /im StartMenu.exe /f >nul 2>&1
net stop postgresql-x64-18 /y >nul 2>&1
taskkill /im postgres.exe /f >nul 2>&1
taskkill /im pg_ctl.exe /f >nul 2>&1
powershell -NoProfile -Command "Get-Service -Name 'WpnUserService_*' -ErrorAction SilentlyContinue | Stop-Service -Force"
goto :menu
 
:ENABLE
start explorer.exe >nul 2>&1
goto :menu
 
:Helium
start C:\Users\Administrator\AppData\Local\imput\Helium\Application\chrome.exe >nul 2>&1
goto :menu
 
:Everything
start C:\Program Files\Everything\Everything.exe >nul 2>&1
goto :menu

:Kill_Steam_WebHelper
start D:\blit\Kill_Steam_WebHelper.bat >nul 2>&1
start D:\short\niche\memdrain.bat >nul 2>&1
taskkill /im pg_ctl.exe /f >nul 2>&1
taskkill /im postgres.exe /f >nul 2>&1
for %%S in (GraphicsPerfSvc LanmanServer iphlpsvc seclogon StorSvc) do (
    net stop %%S /y >nul 2>&1
    sc config %%S start= disabled >nul 2>&1
)
reg add "HKLM\SYSTEM\CurrentControlSet\Services\NPSMSvc" /v Start /t REG_DWORD /d 4 /f >nul 2>&1
powershell -NoProfile -Command "Get-Service -Name 'NPSMSvc_*' -ErrorAction SilentlyContinue | Stop-Service -Force"
:: VM / Hyper-V / container services: stop AND disable (VMs not used anymore)
:: To restore later: sc config <name> start= demand  (vmms/CoworkVMService: start= auto)
:: EasyAntiCheat_EOS and FACEITService are intentionally NOT touched
for %%S in (vmms vmcompute HNS nvagent HvHost CoworkVMService SharedAccess) do (
    net stop %%S /y >nul 2>&1
    sc config %%S start= disabled >nul 2>&1
)
:: Background services useless during CS2: stop only (Windows restarts them on demand)
::  AppMgmt=GPO app installs, AppXSvc/ClipSVC/LicenseManager=Store installs/licensing,
::  UsoSvc=Windows Update scans, sppsvc=activation checks, midisrv=MIDI devices,
::  ShellHWDetection=AutoPlay, smphost=Storage Spaces, LanmanWorkstation=SMB/network shares,
::  WinHttpAutoProxySvc=proxy auto-detect
for %%S in (AppMgmt AppXSvc ClipSVC LicenseManager UsoSvc sppsvc midisrv ShellHWDetection smphost LanmanWorkstation WinHttpAutoProxySvc) do (
    net stop %%S /y >nul 2>&1
)
:: Per-user services: Connected Devices (phone link/sync), push notifications, SmartScreen web-threat
powershell -NoProfile -Command "Get-Service -Name 'CDPUserSvc_*','WpnUserService_*','webthreatdefusersvc_*' -ErrorAction SilentlyContinue | Stop-Service -Force -ErrorAction SilentlyContinue"
:: Epic launcher + its WebView2 + Fortnite crash reporter (not needed while playing CS2)
taskkill /im EpicGamesLauncher.exe /t /f >nul 2>&1
taskkill /im msedgewebview2.exe /f >nul 2>&1
taskkill /im CrashReportClient.exe /f >nul 2>&1
taskkill /im WmiPrvSE.exe /f >nul 2>&1
goto :menu

:Timer
start D:\short\docs\tajmer\22seconds.bat >nul 2>&1
goto :menu

:Tajmer
start D:\short\docs\tajmer\15minutes.bat >nul 2>&1
goto :menu

:1by1
start D:\short\xmplay41\xmplay.exe >nul 2>&1
goto :menu

:nomusic
taskkill /im xmplay.exe /f >nul 2>&1
goto :menu

