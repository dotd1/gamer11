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
echo [c] crash checks off  [r] crash checks back on  [f] file sharing off  [s] file sharing on
echo [v] antivirus off      [b] antivirus back on     [u] updates off       [w] updates on
echo =====================================================================
set /p input=^>
if /i %input% == c goto CrashChecksOff
if /i %input% == r goto CrashChecksOn
if /i %input% == f goto SharingOff
if /i %input% == s goto SharingOn
if /i %input% == v goto AvOff
if /i %input% == b goto AvOn
if /i %input% == u goto UpdatesOff
if /i %input% == w goto UpdatesOn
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
:: Everything in option 5 is STOP ONLY: start types are never changed, so all services are back after a reboot
for %%S in (GraphicsPerfSvc LanmanServer iphlpsvc seclogon StorSvc) do (
    net stop %%S /y >nul 2>&1
)
powershell -NoProfile -Command "Get-Service -Name 'NPSMSvc_*' -ErrorAction SilentlyContinue | Stop-Service -Force"
:: VM / Hyper-V / container services (HvHost only reports VM perf counters, VBS for FACEIT keeps working)
:: EasyAntiCheat_EOS and FACEITService are intentionally NOT touched
for %%S in (vmms vmcompute HNS nvagent HvHost CoworkVMService SharedAccess) do (
    net stop %%S /y >nul 2>&1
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
:: Optional / non-gaming services: STOP ONLY, start type untouched, so they are all back after a reboot
::  Diagnostics/telemetry: DPS WdiSystemHost WdiServiceHost diagsvc TroubleshootingSvc InventorySvc PcaSvc whesvc wuqisvc
::  Updates/Store/Edge:    wuauserv BITS WaaSMedicSvc InstallService PushToInstall edgeupdate edgeupdatem MicrosoftEdgeElevationService
::  Search/indexing/AI:    WSearch WSAIFabricSvc TrkWks
::  Connected devices:     CDPSvc NcbService DeviceAssociationService wlidsvc RmSvc
::  Network discovery:     lmhosts SSDPSRV fdPHost FDResPub upnphost lltdsvc
::  Printing/backup:       Spooler PrintNotify VSS swprv SDRSVC
::  Camera/scanner:        StiSvc FrameServer FrameServerMonitor
::  NOT touched on purpose: network core, audio, NVIDIA, FACEIT/anti-cheat, Defender, GameInputSvc,
::  Xbox controller (XboxGipSvc), camsvc (mic permissions for Discord), Themes, SysMain (memory compression)
for %%S in (DPS WdiSystemHost WdiServiceHost diagsvc TroubleshootingSvc InventorySvc PcaSvc whesvc wuqisvc wuauserv BITS WaaSMedicSvc InstallService PushToInstall edgeupdate edgeupdatem MicrosoftEdgeElevationService WSearch WSAIFabricSvc TrkWks CDPSvc NcbService DeviceAssociationService wlidsvc RmSvc lmhosts SSDPSRV fdPHost FDResPub upnphost lltdsvc Spooler PrintNotify VSS swprv SDRSVC StiSvc FrameServer FrameServerMonitor) do (
    net stop %%S /y >nul 2>&1
)
:: Per-user optional services: clipboard history, sync/contacts/messages, capture, printing, pen
powershell -NoProfile -Command "Get-Service -Name 'cbdhsvc_*','UnistoreSvc_*','UserDataSvc_*','PimIndexMaintenanceSvc_*','MessagingService_*','CaptureService_*','BcastDVRUserService_*','PrintWorkflowUserSvc_*','DevicesFlowUserSvc_*','DevicePickerUserSvc_*','CloudBackupRestoreSvc_*','PenService_*','P9RdrService_*' -ErrorAction SilentlyContinue | Stop-Service -Force -ErrorAction SilentlyContinue"
:: Epic launcher + its WebView2 + Fortnite crash reporter (not needed while playing CS2)
taskkill /im EpicGamesLauncher.exe /t /f >nul 2>&1
taskkill /im msedgewebview2.exe /f >nul 2>&1
taskkill /im CrashReportClient.exe /f >nul 2>&1
taskkill /im WmiPrvSE.exe /f >nul 2>&1
goto :menu

:: Crash checks (watchdogs + bugcheck recovery). NOT stop-only: these are registry values Windows reads at boot,
:: so they stay set and take effect after the next reboot. A hung driver then freezes the PC instead of
:: blue-screening with a crash dump. [r] puts back this PC's original values (most were absent; the two
:: Session Manager\Power timeouts were 120 and 300) and also needs a reboot.
:CrashChecksOff
set "PWR=HKLM\SYSTEM\CurrentControlSet\Control\Power"
set "SMP=HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Power"
set "NDIS=HKLM\SYSTEM\CurrentControlSet\Services\NDIS\Parameters"
for %%V in (PowerWatchdogRequestQueueTimeoutMsec PowerWatchdogPoCalloutTimeoutMsec PowerWatchdogPowerOnGdiTimeoutMsec PowerWatchdogDwmSyncFlushTimeoutMsec PowerWatchdogDrvSetMonitorTimeoutMsec) do (
    reg add "%PWR%" /v %%V /t REG_DWORD /d 0 /f >nul
)
for %%V in (WatchdogResumeTimeout WatchdogSleepTimeout Win32CalloutWatchdogBugcheckEnabled) do (
    reg add "%SMP%" /v %%V /t REG_DWORD /d 0 /f >nul
)
reg add "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\kernel" /v ForceBugcheckForDpcWatchdog /t REG_DWORD /d 0 /f >nul
reg add "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Configuration Manager" /v BugcheckRecoveryEnabled /t REG_DWORD /d 0 /f >nul
for %%V in (DisableNDISWatchDog DisableWDIWatchdogForceBugcheck DisableReenumerationTimeoutBugcheck) do (
    reg add "%NDIS%" /v %%V /t REG_DWORD /d 1 /f >nul
)
echo Crash checks off. Reboot for it to take effect. & pause
goto :menu

:CrashChecksOn
set "PWR=HKLM\SYSTEM\CurrentControlSet\Control\Power"
set "SMP=HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Power"
set "NDIS=HKLM\SYSTEM\CurrentControlSet\Services\NDIS\Parameters"
for %%V in (PowerWatchdogRequestQueueTimeoutMsec PowerWatchdogPoCalloutTimeoutMsec PowerWatchdogPowerOnGdiTimeoutMsec PowerWatchdogDwmSyncFlushTimeoutMsec PowerWatchdogDrvSetMonitorTimeoutMsec) do (
    reg delete "%PWR%" /v %%V /f >nul 2>&1
)
reg add "%SMP%" /v WatchdogResumeTimeout /t REG_DWORD /d 120 /f >nul
reg add "%SMP%" /v WatchdogSleepTimeout /t REG_DWORD /d 300 /f >nul
reg delete "%SMP%" /v Win32CalloutWatchdogBugcheckEnabled /f >nul 2>&1
reg delete "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\kernel" /v ForceBugcheckForDpcWatchdog /f >nul 2>&1
reg delete "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Configuration Manager" /v BugcheckRecoveryEnabled /f >nul 2>&1
for %%V in (DisableNDISWatchDog DisableWDIWatchdogForceBugcheck DisableReenumerationTimeoutBugcheck) do (
    reg delete "%NDIS%" /v %%V /f >nul 2>&1
)
echo Crash checks back to the original values. Reboot for it to take effect. & pause
goto :menu

:: File sharing: unbinds the SMB client and server from every network adapter. Stays off across reboots until [s].
:: Option 5 still only stops LanmanServer/LanmanWorkstation for the session.
:SharingOff
powershell -NoProfile -Command "Disable-NetAdapterBinding -Name '*' -ComponentID ms_server,ms_msclient -ErrorAction SilentlyContinue"
echo File sharing off (SMB client and server unbound). & pause
goto :menu

:SharingOn
powershell -NoProfile -Command "Enable-NetAdapterBinding -Name '*' -ComponentID ms_server,ms_msclient -ErrorAction SilentlyContinue"
echo File sharing back on. & pause
goto :menu

:: Antivirus: on Windows 11 Defender guards itself. Scripting the disable (Set-MpPreference -Disable*, or the
:: Real-Time Protection\Disable* policy values) is itself detected as an attack: AMSI flags the command text
:: (Trojan:Win32/PowExcEnv) and Tamper Protection reverts the policy keys (VirTool:...DefenderTampering), which is
:: the "Access is denied" you saw. The only quiet off-switch is the manual toggle in Windows Security, and it needs
:: Tamper Protection off first. So [v]/[b] just open that page; you flip "Real-time protection" there.
:AvOff
echo Opening Windows Security. To turn the antivirus off:
echo   1. Tamper Protection OFF   (needed first; cannot be scripted by design)
echo   2. Real-time protection OFF
echo Defender stays installed; both come back on by themselves after a reboot.
start "" windowsdefender://threatsettings
echo. & pause
powershell -NoProfile -Command "Start-Sleep 1; 'Real-time protection on: ' + (Get-MpComputerStatus).RealTimeProtectionEnabled"
pause
goto :menu

:AvOn
echo Opening Windows Security. Turn "Real-time protection" back ON (and Tamper Protection, if you want it).
start "" windowsdefender://threatsettings
echo. & pause
powershell -NoProfile -Command "Start-Sleep 1; 'Real-time protection on: ' + (Get-MpComputerStatus).RealTimeProtectionEnabled"
pause
goto :menu

:: Windows Update: the update services are disabled (Medic too, or it turns Windows Update back on) and automatic
:: updates are off by policy. Stays off across reboots until [w]. While off, Microsoft Store / Game Pass / Xbox app
:: downloads and installs fail too: turn updates on first. [w] puts back this PC's original start types
:: (wuauserv and WaaSMedicSvc Manual, UsoSvc Automatic delayed) and lets the gamer11 SecurityOnly policy work again.
:UpdatesOff
for %%S in (wuauserv UsoSvc WaaSMedicSvc) do (
    reg add "HKLM\SYSTEM\CurrentControlSet\Services\%%S" /v Start /t REG_DWORD /d 4 /f >nul
    net stop %%S /y >nul 2>&1
)
reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" /v NoAutoUpdate /t REG_DWORD /d 1 /f >nul
echo Windows Update off. Store and Game Pass installs need it on: [w]. & pause
goto :menu

:UpdatesOn
reg add "HKLM\SYSTEM\CurrentControlSet\Services\wuauserv" /v Start /t REG_DWORD /d 3 /f >nul
reg add "HKLM\SYSTEM\CurrentControlSet\Services\WaaSMedicSvc" /v Start /t REG_DWORD /d 3 /f >nul
reg add "HKLM\SYSTEM\CurrentControlSet\Services\UsoSvc" /v Start /t REG_DWORD /d 2 /f >nul
reg add "HKLM\SYSTEM\CurrentControlSet\Services\UsoSvc" /v DelayedAutostart /t REG_DWORD /d 1 /f >nul
reg delete "HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" /v NoAutoUpdate /f >nul 2>&1
net start UsoSvc >nul 2>&1
echo Windows Update on. Settings, Windows Update, "Check for updates" to install now. & pause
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

