# Service start types for the three presets of Set-ServicePreset.ps1.
# Values: Auto, AutoDelayed, Manual, Disabled. Every service has a value in every preset, so switching between
# presets never leaves anything behind. Per-user services are listed by template name (no _1a2b3c ending).
#
#   Steam   = this PC as it was on 25 Dec 2026 (Deadlock, CS2, THE FINALS and KovaaK's installed), plus Gaming Services off
#   Xbox    = Steam, plus what the Xbox app, Game Pass and the Microsoft Store need
#   Default = stock Windows 11 Pro
# Stock values: winhelponline.com/blog/windows-11-default-services-configuration (Windows 11 Pro), then
# learn.microsoft.com/windows/iot/iot-enterprise/optimize/services for services missing there.
# Gaming Services, GameInput Redist and XBOX Input Service: read from their own installers.
@{
Services = @(
    # --- Xbox sign-in, saves, multiplayer, controllers
    @{ Name='XblAuthManager';         Xbox='Manual';   Steam='Disabled'; Default='Manual';      Why='Xbox sign-in' }
    @{ Name='XblGameSave';            Xbox='Manual';   Steam='Disabled'; Default='Manual';      Why='Xbox cloud saves' }
    @{ Name='XboxNetApiSvc';          Xbox='Manual';   Steam='Disabled'; Default='Manual';      Why='Xbox multiplayer' }
    @{ Name='XboxGipSvc';             Xbox='Manual';   Steam='Disabled'; Default='Manual';      Why='Xbox controller accessories' }
    @{ Name='xboxgip';                Xbox='Manual';   Steam='Disabled'; Default='Manual';      Why='Xbox controller driver' }
    @{ Name='XboxService';            Xbox='Auto';     Steam='Disabled'; Default='Auto';        Why='XBOX Input Service' }
    @{ Name='GameInputSvc';           Xbox='Manual';   Steam='Disabled'; Default='Manual';      Why='GameInput' }
    @{ Name='GameInputRedistService'; Xbox='Auto';     Steam='Disabled'; Default='Auto';        Why='GameInput (redistributable)' }
    @{ Name='GamingServices';         Xbox='Auto';     Steam='Disabled'; Default='Auto';        Why='installs and starts Game Pass games' }
    @{ Name='GamingServicesNet';      Xbox='Auto';     Steam='Disabled'; Default='Auto';        Why='installs and starts Game Pass games' }
    @{ Name='iphlpsvc';               Xbox='Auto';     Steam='Disabled'; Default='Auto';        Why='IP Helper: Teredo for Xbox party chat and multiplayer' }
    @{ Name='BcastDVRUserService';    Xbox='Manual';   Steam='Disabled'; Default='Manual';      Why='Game Bar recording' }
    @{ Name='CaptureService';         Xbox='Manual';   Steam='Disabled'; Default='Manual';      Why='Game Bar recording' }

    # --- Microsoft account and Store, needed by the Xbox app
    @{ Name='wlidsvc';                Xbox='Manual';   Steam='Disabled'; Default='Manual';      Why='Microsoft account sign-in' }
    @{ Name='TokenBroker';            Xbox='Manual';   Steam='Disabled'; Default='Manual';      Why='Microsoft account sign-in inside apps' }
    @{ Name='LicenseManager';         Xbox='Manual';   Steam='Disabled'; Default='Manual';      Why='Store app licences' }
    @{ Name='ClipSVC';                Xbox='Manual';   Steam='Manual';   Default='Manual';      Why='Store app licences' }
    @{ Name='AppXSvc';                Xbox='Manual';   Steam='Manual';   Default='Manual';      Why='installs Store apps' }
    @{ Name='InstallService';         Xbox='Manual';   Steam='Manual';   Default='Manual';      Why='Store installs' }
    @{ Name='wuauserv';               Xbox='Manual';   Steam='Disabled'; Default='Manual';      Why='Windows Update: Store and Game Pass downloads go through it' }
    @{ Name='UsoSvc';                 Xbox='Manual';   Steam='Manual';   Default='AutoDelayed'; Why='Windows Update scheduling' }
    @{ Name='DoSvc';                  Xbox='Manual';   Steam='Manual';   Default='AutoDelayed'; Why='Store and Game Pass downloads' }

    # --- Windows features no Steam or Xbox game uses. Off in both gaming presets, back in Default.
    @{ Name='Spooler';                Xbox='Disabled'; Steam='Disabled'; Default='Auto';        Why='printing' }
    @{ Name='PrintNotify';            Xbox='Disabled'; Steam='Disabled'; Default='Manual';      Why='printing' }
    @{ Name='PrintWorkflowUserSvc';   Xbox='Disabled'; Steam='Disabled'; Default='Manual';      Why='printing' }
    @{ Name='DeviceAssociationService'; Xbox='Disabled'; Steam='Disabled'; Default='Manual';    Why='pairing new wireless devices' }
    @{ Name='SSDPSRV';                Xbox='Disabled'; Steam='Disabled'; Default='Manual';      Why='finding devices on the network' }
    @{ Name='upnphost';               Xbox='Disabled'; Steam='Disabled'; Default='Manual';      Why='finding devices on the network' }
    @{ Name='fdPHost';                Xbox='Disabled'; Steam='Disabled'; Default='Manual';      Why='finding devices on the network' }
    @{ Name='FDResPub';               Xbox='Disabled'; Steam='Disabled'; Default='Manual';      Why='finding devices on the network' }
    @{ Name='RasMan';                 Xbox='Disabled'; Steam='Disabled'; Default='Manual';      Why='Windows built-in VPN' }
    @{ Name='SstpSvc';                Xbox='Disabled'; Steam='Disabled'; Default='Manual';      Why='Windows built-in VPN' }
    @{ Name='NcbService';             Xbox='Disabled'; Steam='Disabled'; Default='Manual';      Why='background connections of Store apps' }
    @{ Name='CDPSvc';                 Xbox='Disabled'; Steam='Disabled'; Default='AutoDelayed'; Why='phone link and nearby sharing' }
    @{ Name='CDPUserSvc';             Xbox='Disabled'; Steam='Disabled'; Default='Auto';        Why='phone link and nearby sharing' }
    @{ Name='PhoneSvc';               Xbox='Disabled'; Steam='Disabled'; Default='Manual';      Why='phone calls' }
    @{ Name='WpnService';             Xbox='Disabled'; Steam='Disabled'; Default='Auto';        Why='notifications' }
    @{ Name='WpnUserService';         Xbox='Disabled'; Steam='Disabled'; Default='Auto';        Why='notifications' }
    @{ Name='cbdhsvc';                Xbox='Disabled'; Steam='Disabled'; Default='AutoDelayed'; Why='clipboard history (Win+V)' }
    @{ Name='WSearch';                Xbox='Disabled'; Steam='Disabled'; Default='AutoDelayed'; Why='Windows Search index' }
    @{ Name='SysMain';                Xbox='Disabled'; Steam='Disabled'; Default='Auto';        Why='preloading of often used apps' }
    @{ Name='FontCache';              Xbox='Disabled'; Steam='Disabled'; Default='Auto';        Why='font cache' }
    @{ Name='Themes';                 Xbox='Disabled'; Steam='Disabled'; Default='Auto';        Why='desktop themes' }
    @{ Name='ShellHWDetection';       Xbox='Disabled'; Steam='Disabled'; Default='Auto';        Why='AutoPlay' }
    @{ Name='WPDBusEnum';             Xbox='Disabled'; Steam='Disabled'; Default='Manual';      Why='phones and cameras over USB' }
    @{ Name='TextInputManagementService'; Xbox='Disabled'; Steam='Disabled'; Default='Auto';    Why='touch keyboard and emoji panel' }
    @{ Name='lfsvc';                  Xbox='Disabled'; Steam='Disabled'; Default='Manual';      Why='location' }
    @{ Name='WbioSrvc';               Xbox='Disabled'; Steam='Disabled'; Default='Manual';      Why='fingerprint and face sign-in' }
    @{ Name='NgcSvc';                 Xbox='Disabled'; Steam='Disabled'; Default='Manual';      Why='PIN sign-in' }
    @{ Name='NgcCtnrSvc';             Xbox='Disabled'; Steam='Disabled'; Default='Manual';      Why='PIN sign-in' }
    @{ Name='fhsvc';                  Xbox='Disabled'; Steam='Disabled'; Default='Manual';      Why='File History' }
    @{ Name='TrkWks';                 Xbox='Disabled'; Steam='Disabled'; Default='Auto';        Why='shortcuts to moved files' }

    # --- Rarely used Windows services, same rule
    @{ Name='AppIDSvc'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='Application Identity' }
    @{ Name='autotimesvc'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='Cellular Time' }
    @{ Name='ConsentUxUserSvc'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='ConsentUX User Service' }
    @{ Name='DevicePickerUserSvc'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='DevicePicker' }
    @{ Name='DevicesFlowUserSvc'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='DevicesFlow' }
    @{ Name='dot3svc'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='Wired AutoConfig' }
    @{ Name='DusmSvc'; Xbox='Disabled'; Steam='Disabled'; Default='Auto'; Why='Data Usage' }
    @{ Name='EapHost'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='Extensible Authentication Protocol' }
    @{ Name='MapsBroker'; Xbox='Disabled'; Steam='Disabled'; Default='AutoDelayed'; Why='Downloaded Maps Manager' }
    @{ Name='McpManagementService'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='McpManagementService' }
    @{ Name='MessagingService'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='MessagingService' }
    @{ Name='MSDTC'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='Distributed Transaction Coordinator' }
    @{ Name='MSiSCSI'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='Microsoft iSCSI Initiator Service' }
    @{ Name='NaturalAuthentication'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='Natural Authentication' }
    @{ Name='NcaSvc'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='Network Connectivity Assistant' }
    @{ Name='NcdAutoSetup'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='Network Connected Devices Auto-Setup' }
    @{ Name='PeerDistSvc'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='BranchCache' }
    @{ Name='PenService'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='PenService' }
    @{ Name='PimIndexMaintenanceSvc'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='Contact Data' }
    @{ Name='RetailDemo'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='Retail Demo Service' }
    @{ Name='RmSvc'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='Radio Management Service' }
    @{ Name='SCardSvr'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='Smart Card' }
    @{ Name='ScDeviceEnum'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='Smart Card Device Enumeration Service' }
    @{ Name='SCPolicySvc'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='Smart Card Removal Policy' }
    @{ Name='SEMgrSvc'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='Payments and NFC/SE Manager' }
    @{ Name='SensorDataService'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='Sensor Data Service' }
    @{ Name='SensorService'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='Sensor Service' }
    @{ Name='SensrSvc'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='Sensor Monitoring Service' }
    @{ Name='smphost'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='Microsoft Storage Spaces SMP' }
    @{ Name='SmsRouter'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='Microsoft Windows SMS Router Service.' }
    @{ Name='SNMPTrap'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='SNMP Trap' }
    @{ Name='TapiSrv'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='Telephony' }
    @{ Name='UnistoreSvc'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='User Data Storage' }
    @{ Name='UserDataSvc'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='User Data Access' }
    @{ Name='WalletService'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='WalletService' }
    @{ Name='WarpJITSvc'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='Warp JIT Service' }
    @{ Name='wcncsvc'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='Windows Connect Now - Config Registrar' }
    @{ Name='WEPHOSTSVC'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='Windows Encryption Provider Host Service' }
    @{ Name='wisvc'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='Windows Insider Service' }
    @{ Name='wlpasvc'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='Local Profile Assistant Service' }
    @{ Name='WpcMonSvc'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='Parental Controls' }
    @{ Name='WwanSvc'; Xbox='Disabled'; Steam='Disabled'; Default='Manual'; Why='WWAN AutoConfig' }
)

# What Deadlock and other Steam games run on. The presets never change these; the script only warns when one is disabled.
Needed = @(
    'Steam Client Service',
    'AudioEndpointBuilder', 'Audiosrv',                       # sound and microphone
    'Dhcp', 'Dnscache', 'nsi', 'NlaSvc', 'netprofm', 'Wcmsvc', 'WinHttpAutoProxySvc',   # network
    'BFE', 'mpssvc', 'CryptSvc', 'KeyIso',                    # firewall, certificates
    'hidserv', 'PlugPlay', 'DeviceInstall',                   # mouse, keyboard, controllers
    'Winmgmt', 'EventLog', 'Schedule', 'Power', 'ProfSvc', 'UserManager', 'Appinfo', 'camsvc'
)

# Left out because their drivers are disabled on this PC too, so the service alone would not bring them back:
# Bluetooth, Wi-Fi, shared folders (SMB) and Remote Desktop.

# Never listed above (tests check it): anti-cheat, virtualization, antivirus, GPU driver, Claude.
NeverTouch = @(
    'FACEITService', 'EasyAntiCheat', 'EasyAntiCheat_EOS', 'BEService', 'vgc', 'HvHost', 'CoworkVMService',
    'WinDefend', 'WdNisSvc', 'MDCoreSvc', 'MpDefenderCoreService', 'SecurityHealthService', 'wscsvc', 'Sense',
    'NVDisplay.ContainerLocalSystem'
)
}
