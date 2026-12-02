# Hardening + Defender + VBS. Defaults keep Windows' security features ON; anything that lowers security is
# behind an explicit profile option (Defender=Removed, VBS=Off, DeviceEncryption=Prevent).
@{
Registry = @(
    # --- Network name-resolution hardening (network/disable-netbios-mdns-llmnr.md, network/disable-wpad.md)
    @{ Id='net.llmnr';            Hive='SOFTWARE'; Key='Policies\Microsoft\Windows NT\DNSClient'; Name='EnableMulticast'; Type='DWord'; Data=0; Source='network/disable-netbios-mdns-llmnr.md' }
    @{ Id='net.netbios';          Hive='SOFTWARE'; Key='Policies\Microsoft\Windows NT\DNSClient'; Name='EnableNetbios'; Type='DWord'; Data=0; Source='network/disable-netbios-mdns-llmnr.md' }
    @{ Id='net.smartnameres';     Hive='SOFTWARE'; Key='Policies\Microsoft\Windows NT\DNSClient'; Name='DisableSmartNameResolution'; Type='DWord'; Data=1; Source='network/disable-netbios-mdns-llmnr.md' }
    @{ Id='net.wpad';             Hive='SOFTWARE'; Key='Microsoft\Windows\CurrentVersion\Internet Settings\WinHttp'; Name='DisableWpad'; Type='DWord'; Data=1; Source='network/disable-wpad.md' }
    # --- Remote access off (privacy/disable-remote-desktop.md)
    @{ Id='ra.solicited';         Hive='SOFTWARE'; Key='Policies\Microsoft\Windows NT\Terminal Services'; Name='fAllowToGetHelp'; Type='DWord'; Data=0; Source='privacy/disable-remote-desktop.md' }
    @{ Id='ra.unsolicited';       Hive='SOFTWARE'; Key='Policies\Microsoft\Windows NT\Terminal Services'; Name='fAllowUnsolicited'; Type='DWord'; Data=0; Source='privacy/disable-remote-desktop.md' }
    @{ Id='rdp.deny';             Hive='SYSTEM';   Key='CurrentControlSet\Control\Terminal Server'; Name='fDenyTSConnections'; Type='DWord'; Data=1; Source='privacy/disable-remote-desktop.md' }
    @{ Id='ra.control';           Hive='SYSTEM';   Key='CurrentControlSet\Control\Remote Assistance'; Name='fAllowToGetHelp'; Type='DWord'; Data=0; Source='privacy/disable-remote-desktop.md' }
    # --- AutoRun / AutoPlay off (peripheral/disable-autoplay-autorun.md)
    @{ Id='autorun.types';        Hive='SOFTWARE'; Key='Microsoft\Windows\CurrentVersion\Policies\Explorer'; Name='NoDriveTypeAutoRun'; Type='DWord'; Data=255; Source='peripheral/disable-autoplay-autorun.md' }
    @{ Id='autorun.noautorun';    Hive='SOFTWARE'; Key='Microsoft\Windows\CurrentVersion\Policies\Explorer'; Name='NoAutorun'; Type='DWord'; Data=1; Source='peripheral/disable-autoplay-autorun.md' }
    @{ Id='autoplay.user';        Hive='NTUSER';   Key='Software\Microsoft\Windows\CurrentVersion\Explorer\AutoplayHandlers'; Name='DisableAutoplay'; Type='DWord'; Data=1; Source='peripheral/disable-autoplay-autorun.md' }
    # --- Credential UI (security/disable-password-reveal.md)
    @{ Id='cred.reveal';          Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\CredUI'; Name='DisablePasswordReveal'; Type='DWord'; Data=1; Source='security/disable-password-reveal.md' }
    # --- SMB client: no insecure guest logons, require signing (network/smb.md)
    @{ Id='smb.guest';            Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\LanmanWorkstation'; Name='AllowInsecureGuestAuth'; Type='DWord'; Data=0; Source='network/smb.md' }
    # --- Delivery Optimization: HTTP only, no P2P upload (security/disable-p2p-updates.md). DoSvc stays on.
    @{ Id='do.mode';              Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\DeliveryOptimization'; Name='DODownloadMode'; Type='DWord'; Data=0; Source='security/disable-p2p-updates.md' }

    # --- Device encryption (security/disable-bitlocker-efs.md). Only auto device encryption; EFS is never touched
    #     (NtfsDisableEncryption=1 breaks Xbox game installs with 0x8007177E).
    @{ Id='bitlocker.autoenc';    Hive='SYSTEM';   Key='CurrentControlSet\Control\BitLocker'; Name='PreventDeviceEncryption'; Type='DWord'; Data=1; When=@{ DeviceEncryption='Prevent' }; Source='security/disable-bitlocker-efs.md' }

    # --- Defender "Configured" privacy preset (security/windows-defender.md): AV stays on, cloud/reporting off.
    #     Tamper Protection can ignore some of these on a live system; verified per build in the VM test.
    @{ Id='wd.spynet';            Hive='SOFTWARE'; Key='Policies\Microsoft\Windows Defender\Spynet'; Name='SpynetReporting'; Type='DWord'; Data=0; When=@{ Defender='Configured' }; Source='security/windows-defender.md' }
    @{ Id='wd.samples';           Hive='SOFTWARE'; Key='Policies\Microsoft\Windows Defender\Spynet'; Name='SubmitSamplesConsent'; Type='DWord'; Data=2; When=@{ Defender='Configured' }; Source='security/windows-defender.md' }
    @{ Id='wd.bafs';              Hive='SOFTWARE'; Key='Policies\Microsoft\Windows Defender\Spynet'; Name='DisableBlockAtFirstSeen'; Type='DWord'; Data=1; When=@{ Defender='Configured' }; Source='security/windows-defender.md' }
    @{ Id='wd.pua';               Hive='SOFTWARE'; Key='Policies\Microsoft\Windows Defender'; Name='PUAProtection'; Type='DWord'; Data=1; When=@{ Defender='Configured' }; Source='security/windows-defender.md' }
    @{ Id='wd.coretel';           Hive='SOFTWARE'; Key='Policies\Microsoft\Windows Defender\Features'; Name='DisableCoreService1DSTelemetry'; Type='DWord'; Data=1; When=@{ Defender='Configured' }; Source='security/windows-defender.md' }
    @{ Id='wd.coreecs';           Hive='SOFTWARE'; Key='Policies\Microsoft\Windows Defender\Features'; Name='DisableCoreServiceECSIntegration'; Type='DWord'; Data=1; When=@{ Defender='Configured' }; Source='security/windows-defender.md' }
    @{ Id='wd.enhnotif';          Hive='SOFTWARE'; Key='Policies\Microsoft\Windows Defender\Reporting'; Name='DisableEnhancedNotifications'; Type='DWord'; Data=1; When=@{ Defender='Configured' }; Source='security/windows-defender.md' }
    @{ Id='mrt.report';           Hive='SOFTWARE'; Key='Policies\Microsoft\MRT'; Name='DontReportInfectionInformation'; Type='DWord'; Data=1; Source='security/windows-update.md' }

    # --- Defender removal (opt-in, Gaming=Off only): policy off + services disabled + files removed (Paths).
    @{ Id='wd.rm.policy';         Hive='SOFTWARE'; Key='Policies\Microsoft\Windows Defender'; Name='DisableAntiSpyware'; Type='DWord'; Data=1; When=@{ Defender='Removed'; Gaming='Off' }; Source='security/windows-defender.md' }
    @{ Id='wd.rm.rtp';            Hive='SOFTWARE'; Key='Policies\Microsoft\Windows Defender\Real-Time Protection'; Name='DisableRealtimeMonitoring'; Type='DWord'; Data=1; When=@{ Defender='Removed'; Gaming='Off' }; Source='security/windows-defender.md' }
    @{ Id='wd.rm.smartscreen';    Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\System'; Name='EnableSmartScreen'; Type='DWord'; Data=0; When=@{ Defender='Removed'; Gaming='Off' }; Source='security/windows-defender.md' }
    @{ Id='wd.rm.notif';          Hive='SOFTWARE'; Key='Policies\Microsoft\Windows Defender Security Center\Notifications'; Name='DisableNotifications'; Type='DWord'; Data=1; When=@{ Defender='Removed'; Gaming='Off' }; Source='security/windows-defender.md' }
    @{ Id='wd.rm.systray';        Hive='SOFTWARE'; Key='Microsoft\Windows\CurrentVersion\Run'; Name='SecurityHealth'; DeleteValue=$true; When=@{ Defender='Removed'; Gaming='Off' }; Source='security/windows-defender.md' }

    # --- VBS / HVCI off (opt-in). All three values are needed: VBS also starts with the hypervisor unless opted out.
    @{ Id='vbs.enable';           Hive='SYSTEM';   Key='CurrentControlSet\Control\DeviceGuard'; Name='EnableVirtualizationBasedSecurity'; Type='DWord'; Data=0; When=@{ VBS='Off' }; Source='security/disable-vbs-hvci.md' }
    @{ Id='vbs.optout';           Hive='SYSTEM';   Key='CurrentControlSet\Control\DeviceGuard'; Name='HyperVVirtualizationBasedSecurityOptOut'; Type='DWord'; Data=1; When=@{ VBS='Off' }; Source='security/disable-vbs-hvci.md' }
    @{ Id='vbs.hvci';             Hive='SYSTEM';   Key='CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity'; Name='Enabled'; Type='DWord'; Data=0; When=@{ VBS='Off' }; Source='security/disable-vbs-hvci.md' }
)

Services = @(
    # Remote / legacy surfaces nobody on a gaming PC needs.
    @{ Id='svc.remoteregistry';   Name='RemoteRegistry'; Start=4; Source='system/disable-services-drivers.md' }
    @{ Id='svc.fax';              Name='Fax';            Start=4; Source='nano11builder.ps1' }
    @{ Id='svc.wpcmon';           Name='WpcMonSvc';      Start=4; Source='system/disable-services-drivers.md (Parental Control)' }
    # Defender removal (opt-in, Gaming=Off only)
    @{ Id='svc.wd.windefend';     Name='WinDefend';      Start=4; When=@{ Defender='Removed'; Gaming='Off' }; Source='security/windows-defender.md' }
    @{ Id='svc.wd.wdboot';        Name='WdBoot';         Start=4; When=@{ Defender='Removed'; Gaming='Off' }; Source='security/windows-defender.md' }
    @{ Id='svc.wd.wdfilter';      Name='WdFilter';       Start=4; When=@{ Defender='Removed'; Gaming='Off' }; Source='security/windows-defender.md' }
    @{ Id='svc.wd.wdnissvc';      Name='WdNisSvc';       Start=4; When=@{ Defender='Removed'; Gaming='Off' }; Source='security/windows-defender.md' }
    @{ Id='svc.wd.wdnisdrv';      Name='WdNisDrv';       Start=4; When=@{ Defender='Removed'; Gaming='Off' }; Source='security/windows-defender.md' }
    @{ Id='svc.wd.sense';         Name='Sense';          Start=4; When=@{ Defender='Removed'; Gaming='Off' }; Source='security/windows-defender.md' }
    @{ Id='svc.wd.mdcore';        Name='MDCoreSvc';      Start=4; When=@{ Defender='Removed'; Gaming='Off' }; Source='security/windows-defender.md' }
    @{ Id='svc.wd.health';        Name='SecurityHealthService'; Start=4; When=@{ Defender='Removed'; Gaming='Off' }; Source='security/windows-defender.md' }
    @{ Id='svc.wd.wtd';           Name='webthreatdefsvc'; Start=4; When=@{ Defender='Removed'; Gaming='Off' }; Source='security/windows-defender.md' }
)

Paths = @(
    # Defender removal file list from security/windows-defender.md ("Remove Defender from Image").
    @{ Id='wd.rm.files.health';   Path='Windows\System32\SecurityHealth*'; When=@{ Defender='Removed'; Gaming='Off' }; Source='security/windows-defender.md' }
    @{ Id='wd.rm.files.nisdrv';   Path='Windows\System32\drivers\WdNisDrv.sys'; When=@{ Defender='Removed'; Gaming='Off' }; Source='security/windows-defender.md' }
    @{ Id='wd.rm.files.pf';       Path='Program Files\Windows Defender'; When=@{ Defender='Removed'; Gaming='Off' }; Source='security/windows-defender.md' }
    @{ Id='wd.rm.files.pfatp';    Path='Program Files\Windows Defender Advanced Threat Protection'; When=@{ Defender='Removed'; Gaming='Off' }; Source='security/windows-defender.md' }
    @{ Id='wd.rm.files.pf86';     Path='Program Files (x86)\Windows Defender'; When=@{ Defender='Removed'; Gaming='Off' }; Source='security/windows-defender.md' }
    @{ Id='wd.rm.files.pd';       Path='ProgramData\Microsoft\Windows Defender'; When=@{ Defender='Removed'; Gaming='Off' }; Source='security/windows-defender.md' }
    @{ Id='wd.rm.files.pdatp';    Path='ProgramData\Microsoft\Windows Defender Advanced Threat Protection'; When=@{ Defender='Removed'; Gaming='Off' }; Source='security/windows-defender.md' }
    @{ Id='wd.rm.files.pdhealth'; Path='ProgramData\Microsoft\Windows Security Health'; When=@{ Defender='Removed'; Gaming='Off' }; Source='security/windows-defender.md' }
    @{ Id='wd.rm.files.ss';       Path='Windows\System32\smartscreen*'; When=@{ Defender='Removed'; Gaming='Off' }; Source='security/windows-defender.md' }
)

Specialize = @(
    @{ Id='wd.rm.tasks'; When=@{ Defender='Removed'; Gaming='Off' }; Source='security/windows-defender.md'; Note='remove Defender scheduled task leftovers'
       Script='Get-ScheduledTask -TaskPath ''\Microsoft\Windows\Windows Defender\'' -ErrorAction SilentlyContinue | Unregister-ScheduledTask -Confirm:$false' }
    @{ Id='sec.guest'; Source='security/guest-account.md'; Note='make sure the Guest account is disabled'
       Script='Get-LocalUser | Where-Object { $_.SID.Value -like ''*-501'' } | Disable-LocalUser' }
)
}
