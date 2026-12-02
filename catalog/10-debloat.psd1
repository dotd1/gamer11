# Debloat: provisioned apps, Features-on-Demand capabilities and files. Names verified against
# Windows 11 Pro 26H2 (build 26300.9457) with dism /Get-ProvisionedAppxPackages and /Get-Capabilities.
# Matching is exact for apps (no wildcards like nano11's *Gaming*), prefix for capabilities.
# Kept on purpose: Store + StorePurchaseApp + App Installer (winget), codecs (AV1/HEVC/VP9/HEIF/WebP/Raw/MPEG2 -
# games and launchers use them), Paint, Notepad, Photos, Camera, Calculator, Terminal, Snipping Tool, Media Player,
# Windows Security UI, Wi-Fi/Ethernet driver capabilities, Windows Hello Face, OpenSSH client.
@{
Appx = @(
    @{ Id='appx.clipchamp';      Name='Clipchamp.Clipchamp';                       Source='tiny11maker.ps1' }
    @{ Id='appx.bingnews';       Name='Microsoft.BingNews';                        Source='tiny11maker.ps1' }
    @{ Id='appx.bingsearch';     Name='Microsoft.BingSearch';                      Source='tiny11maker.ps1' }
    @{ Id='appx.bingweather';    Name='Microsoft.BingWeather';                     Source='tiny11maker.ps1' }
    @{ Id='appx.gethelp';        Name='Microsoft.GetHelp';                         Source='tiny11maker.ps1' }
    @{ Id='appx.officehub';      Name='Microsoft.MicrosoftOfficeHub';              Source='tiny11maker.ps1' }
    @{ Id='appx.solitaire';      Name='Microsoft.MicrosoftSolitaireCollection';    Source='tiny11maker.ps1' }
    @{ Id='appx.stickynotes';    Name='Microsoft.MicrosoftStickyNotes';            Source='tiny11maker.ps1' }
    @{ Id='appx.outlook';        Name='Microsoft.OutlookForWindows';               Source='tiny11maker.ps1' }
    @{ Id='appx.powerautomate';  Name='Microsoft.PowerAutomateDesktop';            Source='tiny11maker.ps1' }
    @{ Id='appx.todos';          Name='Microsoft.Todos';                           Source='tiny11maker.ps1' }
    @{ Id='appx.devhome';        Name='Microsoft.Windows.DevHome';                 Source='tiny11maker.ps1' }
    @{ Id='appx.alarms';         Name='Microsoft.WindowsAlarms';                   Source='tiny11maker.ps1' }
    @{ Id='appx.feedbackhub';    Name='Microsoft.WindowsFeedbackHub';              Source='tiny11maker.ps1' }
    @{ Id='appx.soundrecorder';  Name='Microsoft.WindowsSoundRecorder';            Source='tiny11maker.ps1' }
    @{ Id='appx.yourphone';      Name='Microsoft.YourPhone';                       Source='privacy/disable-phone-linking.md' }
    @{ Id='appx.crossdevice';    Name='MicrosoftWindows.CrossDevice';              Source='privacy/disable-cross-device-experiences.md' }
    @{ Id='appx.quickassist';    Name='MicrosoftCorporationII.QuickAssist';        Source='tiny11maker.ps1'; Note='remote-control tool often abused by support scammers' }
    @{ Id='appx.teams';          Name='MSTeams';                                   Source='tiny11maker.ps1' }
    @{ Id='appx.widgets';        Name='MicrosoftWindows.Client.WebExperience';     Source='nano11 autounattend (AllowNewsAndInterests)' }
    @{ Id='appx.copilot';        Name='Microsoft.Copilot';                         Source='privacy/disable-microsoft-copilot.md'; Note='not provisioned in 26300, kept for other builds' }
    @{ Id='appx.copilot2';       Name='Microsoft.Windows.Copilot';                 Source='privacy/disable-microsoft-copilot.md' }
    # Gaming=Off only
    @{ Id='appx.xbox.app';       Name='Microsoft.GamingApp';                       When=@{ Gaming='Off' }; Source='tiny11maker.ps1' }
    @{ Id='appx.xbox.tcui';      Name='Microsoft.Xbox.TCUI';                       When=@{ Gaming='Off' }; Source='tiny11maker.ps1' }
    @{ Id='appx.xbox.overlay';   Name='Microsoft.XboxGamingOverlay';               When=@{ Gaming='Off' }; Source='tiny11maker.ps1' }
    @{ Id='appx.xbox.identity';  Name='Microsoft.XboxIdentityProvider';            When=@{ Gaming='Off' }; Source='tiny11maker.ps1' }
    @{ Id='appx.xbox.stt';       Name='Microsoft.XboxSpeechToTextOverlay';         When=@{ Gaming='Off' }; Source='tiny11maker.ps1' }
    # Defender=Removed only
    @{ Id='appx.sechealthui';    Name='Microsoft.SecHealthUI';                     When=@{ Defender='Removed'; Gaming='Off' }; Source='nano11builder.ps1' }
)

Capabilities = @(
    @{ Id='cap.stepsrecorder';   Name='App.StepsRecorder~';                 Source='nano11builder.ps1' }
    @{ Id='cap.ie';              Name='Browser.InternetExplorer~';          Source='nano11builder.ps1' }
    @{ Id='cap.mathrecognizer';  Name='MathRecognizer~';                    Source='nano11builder.ps1' }
    @{ Id='cap.ise';             Name='Microsoft.Windows.PowerShell.ISE~';  Source='nano11builder.ps1' }
    @{ Id='cap.wmplegacy';       Name='Media.WindowsMediaPlayer~';          Source='nano11builder.ps1'; Note='legacy WMP; the Media Player app stays' }
    @{ Id='cap.wallpapers';      Name='Microsoft.Wallpapers.Extended~';     Source='nano11builder.ps1' }
    @{ Id='cap.handwriting';     Name='Language.Handwriting~';              Source='nano11builder.ps1' }
    @{ Id='cap.speech';          Name='Language.Speech~';                   Source='nano11builder.ps1' }
    @{ Id='cap.printmgmt';       Name='Print.Management.Console~';          Source='peripheral/disable-printers.md' }
    @{ Id='cap.onesync';         Name='OneCoreUAP.OneSync~';                Source='privacy/disable-synchronization.md' }
    @{ Id='cap.vbscript';        Name='VBSCRIPT~';                          Source='hardening: deprecated script host, common malware vector' }
    @{ Id='cap.sense';           Name='Microsoft.Windows.Sense.Client~';    When=@{ Defender='Removed'; Gaming='Off' }; Source='security/windows-defender.md' }
)

Paths = @(
    @{ Id='file.onedrive';       Path='Windows\System32\OneDriveSetup.exe'; Source='tiny11maker.ps1' }
    # Edge browser only. EdgeWebView + System32\Microsoft-Edge-WebView (WebView2, used by the Xbox app and others)
    # and EdgeUpdate (keeps WebView2 patched) stay.
    @{ Id='file.edge';           Path='Program Files (x86)\Microsoft\Edge';     When=@{ Edge='Remove' }; Source='tiny11maker.ps1' }
    @{ Id='file.edgecore';       Path='Program Files (x86)\Microsoft\EdgeCore'; When=@{ Edge='Remove' }; Source='tiny11maker.ps1' }
    @{ Id='file.edgelnk';        Path='ProgramData\Microsoft\Windows\Start Menu\Programs\Microsoft Edge.lnk'; When=@{ Edge='Remove' }; Source='tiny11maker.ps1' }
)
}
