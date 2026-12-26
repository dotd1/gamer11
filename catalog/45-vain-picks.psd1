# Picks from the Vain Playbook v2.0.0 (05-services, 06-performance, 07-scheduled-tasks, 08-tweaks, 11-system):
# background clutter, desktop power saving, input, Game DVR, merged service hosts and (desktops) the ACPI WMI driver
# that RGB / motherboard tools use. Nothing here touches what FACEIT AC needs: TPM, Secure Boot,
# IOMMU / DMA protection (DmaRemappingCompatible), virtualization, VBS or Hyper-V.
# Also left alone on purpose: anything on the Gaming=On protected list, SysMain, Themes, audio, Windows Update.
# .\Apply-ToThisPC.ps1 applies this file to a PC that is already installed.
@{
Registry = @(
    # --- Game DVR off (Game Bar itself stays, so Gaming=On still works).
    @{ Id='vp.dvr.policy';     Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\GameDVR'; Name='AllowGameDVR'; Type='DWord'; Data=0; Source='Vain-Playbook 06-performance.yml (Disable Gamebar)' }
    @{ Id='vp.dvr.appcapture'; Hive='NTUSER';   Key='Software\Microsoft\Windows\CurrentVersion\GameDVR'; Name='AppCaptureEnabled'; Type='DWord'; Data=0; Source='Vain-Playbook 06-performance.yml' }
    # The playbook sets this to 1 under "Disable Gamebar" (a bug); 0 is off.
    @{ Id='vp.dvr.enabled';    Hive='NTUSER';   Key='System\GameConfigStore'; Name='GameDVR_Enabled'; Type='DWord'; Data=0; Source='Vain-Playbook 06-performance.yml (corrected)' }

    # --- Mouse: no acceleration ("Enhance pointer precision" off).
    @{ Id='vp.mouse.speed';    Hive='NTUSER'; Key='Control Panel\Mouse'; Name='MouseSpeed'; Type='String'; Data='0'; Source='Vain-Playbook 08-tweaks.yml' }
    @{ Id='vp.mouse.thr1';     Hive='NTUSER'; Key='Control Panel\Mouse'; Name='MouseThreshold1'; Type='String'; Data='0'; Source='Vain-Playbook 08-tweaks.yml' }
    @{ Id='vp.mouse.thr2';     Hive='NTUSER'; Key='Control Panel\Mouse'; Name='MouseThreshold2'; Type='String'; Data='0'; Source='Vain-Playbook 08-tweaks.yml' }
    # --- Background raw-mouse throttling forced on: windows in the background get raw mouse input every 20 ms.
    #     The foreground game is not affected.
    @{ Id='vp.mouse.thrEnabled';  Hive='NTUSER'; Key='Control Panel\Mouse'; Name='RawMouseThrottleEnabled'; Type='DWord'; Data=1; Source='Vain-Playbook 06-performance.yml' }
    @{ Id='vp.mouse.thrForced';   Hive='NTUSER'; Key='Control Panel\Mouse'; Name='RawMouseThrottleForced'; Type='DWord'; Data=1; Source='Vain-Playbook 06-performance.yml' }
    @{ Id='vp.mouse.thrDuration'; Hive='NTUSER'; Key='Control Panel\Mouse'; Name='RawMouseThrottleDuration'; Type='DWord'; Data=20; Source='Vain-Playbook 06-performance.yml' }
    @{ Id='vp.mouse.thrLeeway';   Hive='NTUSER'; Key='Control Panel\Mouse'; Name='RawMouseThrottleLeeway'; Type='DWord'; Data=0; Source='Vain-Playbook 06-performance.yml' }

    # --- Smaller items: HAGS on, flip-model upgrade for windowed / borderless games.
    @{ Id='vp.hags';           Hive='SYSTEM'; Key='CurrentControlSet\Control\GraphicsDrivers'; Name='HwSchMode'; Type='DWord'; Data=2; Source='Vain-Playbook 08-tweaks.yml (Enable HAGS)' }
    @{ Id='vp.windowedopt';    Hive='NTUSER'; Key='Software\Microsoft\DirectX\UserGpuPreferences'; Name='DirectXUserGlobalSettings'; Type='String'; Data='SwapEffectUpgradeEnable=1;'; Source='Vain-Playbook 08-tweaks.yml (Optimizations for Windowed Games)' }

    # --- Service hosts merged: above this much RAM Windows gives most services their own svchost.exe. Max value =
    #     never split, so services share a few svchost processes again (fewer processes; a crash in one service
    #     can take the others in its host down with it). Needs a reboot.
    @{ Id='vp.svchostmerge';   Hive='SYSTEM'; Key='CurrentControlSet\Control'; Name='SvcHostSplitThresholdInKB'; Type='DWord'; Data=0xFFFFFFFF; Source='Vain-Playbook 08-tweaks.yml (Disable Service Host Split)' }

    # --- Logger trimming: telemetry / diagnostic ETW autologgers off at boot. Kept: Defender, TPM, kernel
    #     context, ReadyBoot, NTFS, UBPM and the event logs.
    @{ Id='vp.log.cellcore';   Hive='SYSTEM'; Key='CurrentControlSet\Control\WMI\Autologger\Cellcore'; Name='Start'; Type='DWord'; Data=0; Source='Vain-Playbook 08-tweaks.yml' }
    @{ Id='vp.log.oobe';       Hive='SYSTEM'; Key='CurrentControlSet\Control\WMI\Autologger\CloudExperienceHostOOBE'; Name='Start'; Type='DWord'; Data=0; Source='Vain-Playbook 08-tweaks.yml' }
    @{ Id='vp.log.diaglog';    Hive='SYSTEM'; Key='CurrentControlSet\Control\WMI\Autologger\Diaglog'; Name='Start'; Type='DWord'; Data=0; Source='Vain-Playbook 08-tweaks.yml' }
    @{ Id='vp.log.diagtrack';  Hive='SYSTEM'; Key='CurrentControlSet\Control\WMI\Autologger\Diagtrack-Listener'; Name='Start'; Type='DWord'; Data=0; Source='Vain-Playbook 08-tweaks.yml' }
    @{ Id='vp.log.lwtnet';     Hive='SYSTEM'; Key='CurrentControlSet\Control\WMI\Autologger\LwtNetLog'; Name='Start'; Type='DWord'; Data=0; Source='Vain-Playbook 08-tweaks.yml' }
    @{ Id='vp.log.rdpidd';     Hive='SYSTEM'; Key='CurrentControlSet\Control\WMI\Autologger\Microsoft-Windows-Rdp-Graphics-RdpIdd-Trace'; Name='Start'; Type='DWord'; Data=0; Source='Vain-Playbook 08-tweaks.yml' }
    @{ Id='vp.log.nbsm';       Hive='SYSTEM'; Key='CurrentControlSet\Control\WMI\Autologger\NBSMLOGGER'; Name='Start'; Type='DWord'; Data=0; Source='Vain-Playbook 08-tweaks.yml' }
    @{ Id='vp.log.netcore';    Hive='SYSTEM'; Key='CurrentControlSet\Control\WMI\Autologger\NetCore'; Name='Start'; Type='DWord'; Data=0; Source='Vain-Playbook 08-tweaks.yml' }
    @{ Id='vp.log.radiomgr';   Hive='SYSTEM'; Key='CurrentControlSet\Control\WMI\Autologger\RadioMgr'; Name='Start'; Type='DWord'; Data=0; Source='Vain-Playbook 08-tweaks.yml' }
    @{ Id='vp.log.rdr';        Hive='SYSTEM'; Key='CurrentControlSet\Control\WMI\Autologger\RdrLog'; Name='Start'; Type='DWord'; Data=0; Source='Vain-Playbook 08-tweaks.yml' }
    @{ Id='vp.log.setuptel';   Hive='SYSTEM'; Key='CurrentControlSet\Control\WMI\Autologger\SetupPlatformTel'; Name='Start'; Type='DWord'; Data=0; Source='Vain-Playbook 08-tweaks.yml' }
    @{ Id='vp.log.spooler';    Hive='SYSTEM'; Key='CurrentControlSet\Control\WMI\Autologger\SpoolerLogger'; Name='Start'; Type='DWord'; Data=0; Source='Vain-Playbook 08-tweaks.yml' }
    @{ Id='vp.log.sqm';        Hive='SYSTEM'; Key='CurrentControlSet\Control\WMI\Autologger\SQMLogger'; Name='Start'; Type='DWord'; Data=0; Source='Vain-Playbook 08-tweaks.yml' }
    @{ Id='vp.log.tcpip';      Hive='SYSTEM'; Key='CurrentControlSet\Control\WMI\Autologger\TCPIPLOGGER'; Name='Start'; Type='DWord'; Data=0; Source='Vain-Playbook 08-tweaks.yml' }
    @{ Id='vp.log.tilestore';  Hive='SYSTEM'; Key='CurrentControlSet\Control\WMI\Autologger\TileStore'; Name='Start'; Type='DWord'; Data=0; Source='Vain-Playbook 08-tweaks.yml' }
    @{ Id='vp.log.wdicontext'; Hive='SYSTEM'; Key='CurrentControlSet\Control\WMI\Autologger\WdiContextLog'; Name='Start'; Type='DWord'; Data=0; Source='Vain-Playbook 08-tweaks.yml' }
    @{ Id='vp.log.wifi';       Hive='SYSTEM'; Key='CurrentControlSet\Control\WMI\Autologger\WiFiSession'; Name='Start'; Type='DWord'; Data=0; Source='Vain-Playbook 08-tweaks.yml' }

    # --- WebView2=Remove: EdgeUpdate policy that blocks installing the WebView2 runtime again ({F3017226-...} is
    #     the runtime's app id). Apps that need WebView2 must bring a fixed-version runtime.
    @{ Id='wv2.noinstall';     Hive='SOFTWARE'; Key='Policies\Microsoft\EdgeUpdate'; Name='Install{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}'; Type='DWord'; Data=0; When=@{ WebView2='Remove' }; Source='Microsoft Edge Update policies (Install{AppID})' }
)

Services = @(
    # --- Background clutter: diagnostics / troubleshooting / reporting.
    @{ Id='vp.svc.wdisys';     Name='WdiSystemHost';      Start=4; Source='Vain-Playbook 05-services.yml (Telemetry / Reporting)' }
    @{ Id='vp.svc.wdisvc';     Name='WdiServiceHost';     Start=4; Source='Vain-Playbook 05-services.yml' }
    @{ Id='vp.svc.dps';        Name='DPS';                Start=4; Source='Vain-Playbook 05-services.yml'; Note='Diagnostic Policy Service; the network troubleshooters stop working' }
    @{ Id='vp.svc.troubleshoot'; Name='TroubleshootingSvc'; Start=4; Source='Vain-Playbook 05-services.yml' }
    @{ Id='vp.svc.diaghub';    Name='diagnosticshub.standardcollector.service'; Start=4; Source='Vain-Playbook 05-services.yml' }
    @{ Id='vp.svc.diagsvc';    Name='diagsvc';            Start=4; Source='Vain-Playbook 05-services.yml' }
    @{ Id='vp.svc.pca';        Name='PcaSvc';             Start=4; Source='Vain-Playbook 05-services.yml' }
    @{ Id='vp.svc.wercpl';     Name='wercplsupport';      Start=4; Source='Vain-Playbook 05-services.yml' }
    @{ Id='vp.svc.inventory';  Name='InventorySvc';       Start=4; Source='d1dash.bat option 5 (diagnostics)' }
    @{ Id='vp.svc.whesvc';     Name='whesvc';             Start=4; Source='d1dash.bat option 5 (diagnostics)' }
    # --- Background clutter: features this PC doesn't use.
    @{ Id='vp.svc.fhsvc';      Name='fhsvc';              Start=4; Source='Vain-Playbook 05-services.yml (File History)' }
    @{ Id='vp.svc.wisvc';      Name='wisvc';              Start=4; Source='Vain-Playbook 05-services.yml (Windows Insider)' }
    @{ Id='vp.svc.semgr';      Name='SEMgrSvc';           Start=4; Source='Vain-Playbook 05-services.yml (Payments and NFC)' }
    @{ Id='vp.svc.spooler';    Name='Spooler';            Start=4; Source='Vain-Playbook 05-services.yml (Printing)'; Note='printing off; set Spooler back to Automatic to print' }
    @{ Id='vp.svc.printnotify'; Name='PrintNotify';       Start=4; Source='Vain-Playbook 05-services.yml (Printing)' }
    @{ Id='vp.svc.printdevcfg'; Name='PrintDeviceConfigurationService'; Start=4; Source='BlitzStock 1.3.1 (Printing)'; Note='newer Windows 11 builds only; set it back to Manual to print' }
    # --- RGB / motherboard utilities off: the ACPI WMI driver is how vendor tools (RGB, fan, OC utilities such as
    #     AMD's AOD interface for Ryzen Master) talk to the firmware. Desktop only: laptops need it for hotkeys,
    #     brightness and battery features. Needs a reboot.
    @{ Id='vp.svc.wmiacpi';    Name='WmiAcpi'; Start=4; When=@{ Power='Desktop' }; Source='Vain-Playbook 11-system.yml (desktop: Microsoft Windows Management Interface for ACPI)' }
    # --- WebView2=Remove: EdgeUpdate off, so nothing reinstalls the runtime.
    @{ Id='wv2.svc.edgeupdate';  Name='edgeupdate';  Start=4; When=@{ WebView2='Remove' }; Source='Vain-Playbook 04-debloat.yml (Microsoft Edge)' }
    @{ Id='wv2.svc.edgeupdatem'; Name='edgeupdatem'; Start=4; When=@{ WebView2='Remove' }; Source='Vain-Playbook 04-debloat.yml (Microsoft Edge)' }
    @{ Id='wv2.svc.elevation';   Name='MicrosoftEdgeElevationService'; Start=4; When=@{ WebView2='Remove' }; Source='Vain-Playbook 04-debloat.yml (Microsoft Edge)' }
)

Paths = @(
    # --- WebView2=Remove (needs Edge=Remove). The System32 copy is a Windows component: a cumulative update can put it
    #     back; run Apply-ToThisPC.ps1 -Override @{ WebView2 = 'Remove' } again after one.
    @{ Id='wv2.files.runtime';  Path='Program Files (x86)\Microsoft\EdgeWebView'; When=@{ WebView2='Remove' }; Source='Vain-Playbook 04-debloat.yml (Microsoft Edge)' }
    @{ Id='wv2.files.update';   Path='Program Files (x86)\Microsoft\EdgeUpdate'; When=@{ WebView2='Remove' }; Source='Vain-Playbook 04-debloat.yml (Microsoft Edge)' }
    @{ Id='wv2.files.system';   Path='Windows\System32\Microsoft-Edge-Webview'; When=@{ WebView2='Remove' }; Source='gamer11 (inbox WebView2 copy)' }
)

Tasks = @(
    # --- Telemetry / diagnostics / usage reporting. Update, disk-integrity, TRIM, recovery and BitLocker tasks stay.
    @{ Id='vp.task.marebackup';   Path='\Microsoft\Windows\Application Experience\'; Name='MareBackup'; Source='Vain-Playbook 07-scheduled-tasks.yml' }
    @{ Id='vp.task.troublescan';  Path='\Microsoft\Windows\Diagnosis\'; Name='RecommendedTroubleshootingScanner'; Source='Vain-Playbook 07-scheduled-tasks.yml' }
    @{ Id='vp.task.diagsched';    Path='\Microsoft\Windows\Diagnosis\'; Name='Scheduled'; Source='Vain-Playbook 07-scheduled-tasks.yml' }
    @{ Id='vp.task.diskresolver'; Path='\Microsoft\Windows\DiskDiagnostic\'; Name='Microsoft-Windows-DiskDiagnosticResolver'; Source='Vain-Playbook 07-scheduled-tasks.yml' }
    @{ Id='vp.task.footprint';    Path='\Microsoft\Windows\DiskFootprint\'; Name='Diagnostics'; Source='Vain-Playbook 07-scheduled-tasks.yml' }
    @{ Id='vp.task.usagereport';  Path='\Microsoft\Windows\Flighting\FeatureConfig\'; Name='UsageDataReporting'; Source='Vain-Playbook 07-scheduled-tasks.yml' }
    @{ Id='vp.task.usageflush';   Path='\Microsoft\Windows\Flighting\FeatureConfig\'; Name='UsageDataFlushing'; Source='Vain-Playbook 07-scheduled-tasks.yml' }
    @{ Id='vp.task.usagerecv';    Path='\Microsoft\Windows\Flighting\FeatureConfig\'; Name='UsageDataReceiver'; Source='Vain-Playbook 07-scheduled-tasks.yml' }
    @{ Id='vp.task.usageboot';    Path='\Microsoft\Windows\Flighting\FeatureConfig\'; Name='BootstrapUsageDataReporting'; Source='Vain-Playbook 07-scheduled-tasks.yml' }
    @{ Id='vp.task.onesettings';  Path='\Microsoft\Windows\Flighting\OneSettings\'; Name='RefreshCache'; Source='Vain-Playbook 07-scheduled-tasks.yml' }
    @{ Id='vp.task.winsat';       Path='\Microsoft\Windows\Maintenance\'; Name='WinSAT'; Source='Vain-Playbook 07-scheduled-tasks.yml' }
    @{ Id='vp.task.nettrace';     Path='\Microsoft\Windows\NetTrace\'; Name='GatherNetworkInfo'; Source='Vain-Playbook 07-scheduled-tasks.yml' }
    @{ Id='vp.task.sqm';          Path='\Microsoft\Windows\PI\'; Name='Sqm-Tasks'; Source='Vain-Playbook 07-scheduled-tasks.yml' }
    @{ Id='vp.task.perftrace';    Path='\Microsoft\Windows\PerformanceTrace\'; Name='RequestTrace'; Source='Vain-Playbook 07-scheduled-tasks.yml' }
    @{ Id='vp.task.sustaintel';   Path='\Microsoft\Windows\Sustainability\'; Name='SustainabilityTelemetry'; Source='Vain-Playbook 07-scheduled-tasks.yml' }
    @{ Id='vp.task.powergrid';    Path='\Microsoft\Windows\Sustainability\'; Name='PowerGridForecastTask'; Source='Vain-Playbook 07-scheduled-tasks.yml' }
    @{ Id='vp.task.familymon';    Path='\Microsoft\Windows\Shell\'; Name='FamilySafetyMonitor'; Source='Vain-Playbook 07-scheduled-tasks.yml' }
    @{ Id='vp.task.familyref';    Path='\Microsoft\Windows\Shell\'; Name='FamilySafetyRefreshTask'; Source='Vain-Playbook 07-scheduled-tasks.yml' }
    @{ Id='vp.task.speechmodel';  Path='\Microsoft\Windows\Speech\'; Name='SpeechModelDownloadTask'; Source='Vain-Playbook 07-scheduled-tasks.yml' }
    @{ Id='vp.task.powereff';     Path='\Microsoft\Windows\Power Efficiency Diagnostics\'; Name='AnalyzeSystem'; Source='Vain-Playbook 08-tweaks.yml (Sleep Study)' }
)

FirstLogon = @(
    @{ Id='wv2.tasks'; When=@{ WebView2='Remove' }; Source='Vain-Playbook 07-scheduled-tasks.yml (MicrosoftEdgeUpdateTaskMachine*)'
       Note='EdgeUpdate scheduled tasks disabled (their names end in a per-PC GUID)'
       Script=@'
Get-ScheduledTask -TaskPath '\' -TaskName 'MicrosoftEdgeUpdate*' -ErrorAction SilentlyContinue | Disable-ScheduledTask | ForEach-Object { "disabled $($_.TaskName)" }
'@ }

    @{ Id='vp.log.sleepstudy'; Source='Vain-Playbook 08-tweaks.yml (Disable Sleep Study)'; Note='Sleep Study and power diagnostic event channels off'
       Script=@'
foreach ($ch in 'Microsoft-Windows-SleepStudy/Diagnostic', 'Microsoft-Windows-Kernel-Processor-Power/Diagnostic', 'Microsoft-Windows-UserModePowerService/Diagnostic') {
    & wevtutil.exe set-log $ch /e:false 2>&1 | Out-Null
}
'@ }

    # --- Desktop power saving off. Device settings only exist once drivers are installed, so these run at first
    #     logon; run Apply-ToThisPC.ps1 again after installing new hardware or drivers.
    @{ Id='vp.pwr.devices'; When=@{ Power='Desktop' }; Source='Vain-Playbook 06-performance.yml'
       Note='device idle / selective suspend / D3cold off, "allow the computer to turn off this device" off'
       Script=@'
Get-CimInstance -Namespace root\wmi -ClassName MSPower_DeviceEnable -ErrorAction SilentlyContinue | ForEach-Object {
    if ($_.Enable) { Set-CimInstance -InputObject $_ -Property @{ Enable = $false } -ErrorAction SilentlyContinue }
}
$zero = 'EnhancedPowerManagementEnabled','AllowIdleIrpInD3','EnableSelectiveSuspend','SelectiveSuspendEnabled','SelectiveSuspendOn',
        'DeviceSelectiveSuspended','EnableIdlePowerManagement','IdleInWorkingState','WdfDefaultIdleInWorkingState','D3ColdSupported',
        'EnableHIPM','EnableDIPM','EnableHDDParking'
$one  = 'DisableIdlePowerManagement','DisableRuntimePowerManagement','DisableD3Cold'
$n = 0
Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Enum' -Recurse -ErrorAction SilentlyContinue | ForEach-Object {
    $k = $_
    foreach ($name in $k.GetValueNames()) {
        $want = if ($zero -contains $name) { 0 } elseif ($one -contains $name) { 1 } else { continue }
        if ($k.GetValue($name) -ne $want) {
            try { Set-ItemProperty -LiteralPath $k.PSPath -Name $name -Value $want -Type DWord -ErrorAction Stop; $n++ } catch { }
        }
    }
}
"$n device power values changed"
'@ }
    @{ Id='vp.pwr.audio'; When=@{ Power='Desktop' }; Source='Vain-Playbook 06-performance.yml'; Note='audio devices never idle'
       Script=@'
$v = [byte[]](0,0,0,0)
Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e96c-e325-11ce-bfc1-08002be10318}' -ErrorAction SilentlyContinue |
    Get-ChildItem -Include 'PowerSettings' -ErrorAction SilentlyContinue | ForEach-Object {
        foreach ($name in 'IdlePowerState','PerformanceIdleTime','ConservationIdleTime') {
            Set-ItemProperty -LiteralPath $_.PSPath -Name $name -Value $v -Type Binary -ErrorAction SilentlyContinue
        }
    }
'@ }
    @{ Id='vp.pwr.nic'; When=@{ Power='Desktop' }; Source='Vain-Playbook 13-network.yml'
       Note='network card power-saving properties off (only the ones the driver has; RSS, interrupt moderation and offloads are not touched)'
       Script=@'
$keys = '*EEE','EEELinkAdvertisement','EeePhyEnable','AdvancedEEE','EEEPlus','EnableGreenEthernet','GigaLite','PowerSavingMode','ULPMode',
        '*SelectiveSuspend','AutoPowerSaveModeEnabled','*DeviceSleepOnDisconnect','*NicAutoPowerSaver','PowerDownPll',
        'ReduceSpeedOnPowerDown','SavePowerNowEnabled','EnableSavePowerNow','EnablePowerManagement','*EnableDynamicPowerGating',
        'EnableD3ColdInS0','AllowAllSpeedsLPLU','AutoDisableGigabit'
foreach ($a in Get-NetAdapter -Physical -ErrorAction SilentlyContinue) {
    foreach ($p in Get-NetAdapterAdvancedProperty -Name $a.Name -AllProperties -ErrorAction SilentlyContinue) {
        if ($keys -contains $p.RegistryKeyword -and "$($p.RegistryValue)" -ne '0') {
            Set-NetAdapterAdvancedProperty -Name $a.Name -RegistryKeyword $p.RegistryKeyword -RegistryValue 0 -NoRestart -ErrorAction SilentlyContinue
            "$($a.Name): $($p.RegistryKeyword) -> 0"
        }
    }
}
'@ }
)
}
