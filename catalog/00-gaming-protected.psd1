# Things that must survive when Gaming=On. Test-G11GamingSafety fails the build (and the self-test) if any catalog
# entry included for the profile removes/disables one of these. Sources: system/disable-services-drivers.md
# (Microsoft Store, Xbox, Sign-In Assistant, GameInput categories; XboxNetApiSvc dependencies),
# security/disable-bitlocker-efs.md, privacy/microsoft-accounts.md, system/game-mode.md.
@{
GamingProtected = @(
    @{
        Appx = @(
            'Microsoft.WindowsStore', 'Microsoft.StorePurchaseApp', 'Microsoft.DesktopAppInstaller',
            'Microsoft.GamingApp', 'Microsoft.XboxIdentityProvider', 'Microsoft.Xbox.TCUI', 'Microsoft.XboxGamingOverlay',
            'Microsoft.VCLibs.140.00', 'Microsoft.VCLibs.140.00.UWPDesktop', 'Microsoft.UI.Xaml.2.8',
            'Microsoft.NET.Native.Framework.2.2', 'Microsoft.NET.Native.Runtime.2.2', 'Microsoft.WindowsAppRuntime.1.6',
            'Microsoft.SecHealthUI'
        )
        Services = @(
            'wuauserv', 'BITS', 'DoSvc', 'InstallService', 'ClipSVC', 'LicenseManager', 'AppXSvc', 'wlidsvc', 'TokenBroker',
            'XblAuthManager', 'XblGameSave', 'XboxNetApiSvc', 'XboxGipSvc', 'xboxgip', 'GameInputSvc',
            'iphlpsvc', 'BcastDVRUserService', 'CaptureService',
            'mpssvc', 'BFE', 'IKEEXT', 'KeyIso', 'Tcpip6', 'W32Time', 'StateRepository', 'UsoSvc'
        )
        Paths = @(
            'Windows\System32\Microsoft-Edge-Webview', 'Program Files (x86)\Microsoft\EdgeWebView', 'Windows\SystemApps'
        )
        # 'HIVE\Key\Name=forbidden data'
        Registry = @(
            'SYSTEM\CurrentControlSet\Policies\NtfsDisableEncryption=1',
            'SYSTEM\CurrentControlSet\Control\FileSystem\NtfsDisableEncryption=1',
            'SOFTWARE\Policies\Microsoft\MicrosoftAccount\DisableUserAuth=1',
            'SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System\NoConnectedUser=3',
            'SOFTWARE\Policies\Microsoft\Windows\GameDVR\AllowAutoGameMode=0',
            'NTUSER\Software\Microsoft\GameBar\AutoGameModeEnabled=0',
            'SOFTWARE\Policies\Microsoft\WindowsStore\AutoDownload=2',
            'SOFTWARE\Policies\Microsoft\WindowsStore\RemoveWindowsStore=1',
            'SOFTWARE\Policies\Microsoft\Windows\AppPrivacy\LetAppsRunInBackground=2',
            'SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\DoNotConnectToWindowsUpdateInternetLocations=1',
            'SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\DisableWindowsUpdateAccess=1'
        )
        Tasks = @(
            '\Microsoft\XblGameSave\', '\Microsoft\Windows\InstallService\'
        )
    }
)
}
