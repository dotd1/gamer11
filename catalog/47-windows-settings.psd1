# Everyday Windows settings, picked from BlitzStock. Comfort only: none of these changes the frame rate.
# UAC and SmartScreen stay on (BlitzStock turns them off): no FPS gain, and some Store / Xbox apps need UAC.
# .\Apply-ToThisPC.ps1 -CatalogFile catalog\47-windows-settings.psd1 applies this file to an installed PC.
@{
Registry = @(
    @{ Id='ws.fileext';       Hive='NTUSER';   Key='Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name='HideFileExt'; Type='DWord'; Data=0; Source='BlitzStock'; Note='file extensions shown' }

    # --- Keyboard shortcuts that pop up in games: Shift x5 (Sticky Keys), holding Num Lock (Toggle Keys), holding
    #     right Shift (Filter Keys). These are the Windows defaults (510 / 62 / 126) without the "shortcut on" bit (4),
    #     so the features themselves can still be turned on in Settings.
    @{ Id='ws.stickykeys';    Hive='NTUSER';   Key='Control Panel\Accessibility\StickyKeys'; Name='Flags'; Type='String'; Data='506'; Source='BlitzStock (which writes 2)' }
    @{ Id='ws.togglekeys';    Hive='NTUSER';   Key='Control Panel\Accessibility\ToggleKeys'; Name='Flags'; Type='String'; Data='58'; Source='BlitzStock (which writes 34)' }
    @{ Id='ws.filterkeys';    Hive='NTUSER';   Key='Control Panel\Accessibility\Keyboard Response'; Name='Flags'; Type='String'; Data='122'; Source='BlitzStock (which writes 2)' }

    @{ Id='ws.ducking';       Hive='NTUSER';   Key='Software\Microsoft\Multimedia\Audio'; Name='UserDuckingPreference'; Type='DWord'; Data=3; Source='BlitzStock'; Note='other sounds keep their volume during calls (3 = do nothing)' }
    @{ Id='ws.apparchiving';  Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\Appx'; Name='AllowAutomaticAppArchiving'; Type='DWord'; Data=0; Source='BlitzStock'; Note='Windows never archives apps you rarely open' }

    # --- Apps in the Startup folders and Run keys start right after sign-in (TimerSet, window-switcher, RTSS). By default
    #     Explorer first waits a fixed delay and then until the PC is idle.
    @{ Id='ws.startupdelay';  Hive='NTUSER';   Key='Software\Microsoft\Windows\CurrentVersion\Explorer\Serialize'; Name='StartupDelayInMSec'; Type='DWord'; Data=0; Source='BlitzStock 1.3.1 (which writes 1)' }
    @{ Id='ws.startupidle';   Hive='NTUSER';   Key='Software\Microsoft\Windows\CurrentVersion\Explorer\Serialize'; Name='WaitForIdleState'; Type='DWord'; Data=0; Source='BlitzStock 1.3.1' }
)

FirstLogon = @(
    # HKCU\Software\Classes is its own hive (UsrClass.dat), created at the first sign-in, so this can't go in the image.
    @{ Id='ws.classicmenu'; Source='BlitzStock'; Note='classic right-click menu (from the next sign-in). Undo: delete HKCU\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}'
       Script=@'
# An empty default value hides the Windows 11 menu's COM class, so Explorer falls back to the full menu.
[Microsoft.Win32.Registry]::SetValue('HKEY_CURRENT_USER\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32', '', '')
'@ }
)
}
