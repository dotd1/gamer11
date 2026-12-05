# Post-install (PostInstall=On): personal tools and their settings. Nothing here is on the ISO.
# At first logon, the bootstrap baked into the ISO (PostInstall-Bootstrap.ps1) looks up the newest commit of the
# repo, downloads postinstall/PostInstall.ps1 from it and runs it with -Ref <that commit>. If GitHub can't be
# reached, it runs the PostInstall.ps1 copy that was baked into the ISO instead.
# The post-install script downloads:
#   - third-party binaries from their own upstream release, pinned to a version and checked against a SHA-256
#     (gamer11 never re-hosts other people's software)
#   - configs from this repo's postinstall\ folder, at the same commit as the script ($Ref)
# After changing this file: .\gamer11.ps1 -ExportPostInstall, then commit and push. -SelfTest fails while the
# committed postinstall/PostInstall.ps1 is out of date.
# Every step can be run again. The Start-menu shortcut "gamer11 post-install" runs the bootstrap, so it always
# gets the newest version. Log: C:\Windows\Setup\Scripts\PostInstall.log
@{
PostInstall = @(
    @{ Id='pi.settings'; When=@{ PostInstall='On' }; Note='settings, re-run shortcut, wait for internet'; Source='gamer11'
       Script=@'
$script:Base     = "https://raw.githubusercontent.com/dotd1/gamer11/$Ref/postinstall"
$script:TimerRes = 5065   # 100 ns units (0.5065 ms). Best value from timer_latency_sweep.ps1 on the build PC; re-measure on new hardware.
$script:Tools    = 'C:\Tools'
$script:Startup  = [Environment]::GetFolderPath('Startup')
$script:Programs = [Environment]::GetFolderPath('Programs')
New-Item -ItemType Directory -Force -Path $Tools | Out-Null
New-G11Shortcut -Path "$Programs\gamer11 post-install.lnk" -Target "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -Arguments '-NoProfile -ExecutionPolicy Bypass -File C:\Windows\Setup\Scripts\PostInstall-Bootstrap.ps1 -Manual' -RunAsAdmin
if (-not (Wait-G11Online)) { throw 'no internet: the download steps below will fail. Run "gamer11 post-install" from Start once online.' }
'@ }

    @{ Id='pi.vainid'; When=@{ PostInstall='On' }; Source='Vain-Playbook v2.0.0 01-setup.yml + 11-system.yml'
       Note='marks this PC as a Vain machine the way the Vain Playbook does: OEM info, EditionSubVersion + RegisteredOrganization VAIN, and the Vain power plan under its fixed GUID. The playbook itself is not run'
       Script=@'
# The playbook's machine markers: the "OEM Information" block of 11-system.yml (OEMInformation, EditionSubVersion,
# RegisteredOrganization) and its power plan imported under a fixed GUID (01-setup.yml; the first groups spell
# "Vain" in binary). Unlike the playbook, other power plans are kept.
$oem = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\OEMInformation'
if (-not (Test-Path -LiteralPath $oem)) { New-Item -Path $oem -Force | Out-Null }
Set-ItemProperty -LiteralPath $oem -Name 'Model' -Value 'VAIN'
Set-ItemProperty -LiteralPath $oem -Name 'Manufacturer' -Value 'Flashhez'
Set-ItemProperty -LiteralPath $oem -Name 'SupportURL' -Value 'https://vain.zone'
# Vain Tools refuses to start ("designed for vain only") without these two (11-system.yml, "OEM Information").
$nt = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
Set-ItemProperty -LiteralPath $nt -Name 'EditionSubVersion' -Value 'VAIN'
Set-ItemProperty -LiteralPath $nt -Name 'RegisteredOrganization' -Value 'VAIN'
'OEM information, EditionSubVersion and RegisteredOrganization set to VAIN'
$vainGuid = '01010110-0110-0001-0110-100101101110'
if (-not (powercfg /list | Select-String -SimpleMatch $vainGuid)) {
    $pow = "$env:TEMP\vain.pow"
    Get-G11File -Url 'https://raw.githubusercontent.com/flashhez/Vain-Playbook/df70492bafc522c6adbfa1f077ec2e26d43cb038/Executables/vain.pow' -OutFile $pow -Sha256 '7DD65EE0FE9CBA3895AE3E0CC5EDCAA07CC6455D5E5330B3B2FD8215B261A593'
    $p = Start-Process -FilePath powercfg.exe -ArgumentList "/import `"$pow`" $vainGuid" -Wait -PassThru -WindowStyle Hidden
    if ($p.ExitCode -ne 0) { throw "powercfg /import vain.pow failed (exit $($p.ExitCode))" }
    'Vain power plan imported'
}
# vain.pow sets Interrupt Steering "Target Load" to 0. Its own mode (4, Lock Interrupt Routing) never reads it, but
# switching from Vain to any plan with another steering mode runs nt!PpmParkSteerInterrupts with that 0 as the
# divisor: bugcheck 0x7E c0000094 (seen on 26300). A non-zero value changes nothing while Vain is active.
# Set while the plan is not yet active, so no steering callback fires on the edit.
foreach ($verb in '/setacvalueindex','/setdcvalueindex') {
    powercfg $verb $vainGuid 48672f38-7a9a-4bb2-8bf8-3d85be19de4e 73cde64d-d720-4bb2-a860-c755afe77ef2 100
    if ($LASTEXITCODE -ne 0) { throw "powercfg $verb (Vain Target Load) failed" }
}
'Vain plan: interrupt steering Target Load 0 -> 100 (prevents a bugcheck when switching away from it)'
# Like the playbook, make it the active plan (replaces "gamer11 Performance" from setup).
powercfg /setactive $vainGuid
if ($LASTEXITCODE -ne 0) { throw "powercfg /setactive $vainGuid failed" }
'Vain power plan active'
'@ }

    @{ Id='pi.vain'; When=@{ PostInstall='On' }; Source='Vain-Playbook 12-finalize.yml'
       Note='Vain Tools via the official VainUpdater (flashhez/VainTools, pinned commit) + your Vain Governor rules (profile vainv3)'
       Script=@'
Get-G11File -Url "$Base/vain/VainGovernor.reg" -OutFile "$env:TEMP\VainGovernor.reg"
# Start-Process, not '& reg.exe ... 2>&1': reg.exe prints its success message on stderr, which Windows PowerShell
# 5.1 turns into a terminating error under $ErrorActionPreference = 'Stop'.
$r = Start-Process -FilePath reg.exe -ArgumentList "import `"$env:TEMP\VainGovernor.reg`"" -Wait -PassThru -WindowStyle Hidden
if ($r.ExitCode -ne 0) { throw "reg import of VainGovernor.reg failed (exit $($r.ExitCode))" }
'Vain Governor rules imported'
$exe = "$env:TEMP\VainUpdater.exe"
Get-G11File -Url 'https://raw.githubusercontent.com/flashhez/VainTools/9f63f864e092b46ad802d89e65f1481af483a069/VainUpdater.exe' -OutFile $exe -Sha256 '14A9A61F0AB9E1A438D1B17488FF96772ED591D4993E383F1751FD8EA28982D5'
$p = Start-Process -FilePath $exe -ArgumentList '/silent' -PassThru
if (-not $p.WaitForExit(900000)) { $p.Kill(); throw 'VainUpdater did not finish within 15 minutes' }
"VainUpdater exit code $($p.ExitCode)"
$vt = "$env:ProgramFiles\vain\Vain Tools.exe"
if (-not (Test-Path -LiteralPath $vt)) { throw "Vain Tools.exe not found after install ($vt)" }
New-G11Shortcut -Path "$Startup\Vain Tools.lnk" -Target $vt
'@ }

    @{ Id='pi.vainstart'; When=@{ PostInstall='On' }; Source='Vain-Playbook 04-debloat.yml (removestartmenu) + 06-performance.yml (SearchHost)'
       Note='Windows Start menu and Search off, Vain Start replaces them (undo: README "Start menu and Search")'
       Script=@'
# The playbook removes the Start menu package. Here only the two programs are renamed (*.exe.g11off), so the package
# stays registered and it can be undone by renaming them back. (An Image File Execution Options "Debugger" does not
# work: Windows starts both through app activation, which ignores it.) A cumulative update that replaces the files
# turns them on again; run this step again after one. Only done when Vain Start is there to take over the Win key.
$vs = "$env:ProgramFiles\vain\Vain Start.exe"
if (-not (Test-Path -LiteralPath $vs)) { throw "Vain Start not found ($vs): leaving the Windows Start menu on. Run pi.vain first." }
$vk = 'HKCU:\Software\VainTools'
if (-not (Test-Path -LiteralPath $vk)) { New-Item -Path $vk -Force | Out-Null }
Set-ItemProperty -LiteralPath $vk -Name 'Start Enabled' -Value 1 -Type DWord
# Windows Search indexer: nothing uses the index once SearchHost is gone.
Set-Service -Name WSearch -StartupType Disabled
Stop-Service -Name WSearch -Force -ErrorAction SilentlyContinue
$sk = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search'
if (-not (Test-Path -LiteralPath $sk)) { New-Item -Path $sk -Force | Out-Null }
Set-ItemProperty -LiteralPath $sk -Name 'SearchboxTaskbarMode' -Value 0 -Type DWord
'Windows Search service disabled, taskbar search box hidden'
# Earlier versions of this step set the IFEO Debugger; it did nothing, so take it away again.
$ifeo = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options'
foreach ($exe in 'StartMenuExperienceHost.exe', 'SearchHost.exe') { Remove-Item -LiteralPath "$ifeo\$exe" -Force -ErrorAction SilentlyContinue }
foreach ($exe in "$env:SystemRoot\SystemApps\Microsoft.Windows.StartMenuExperienceHost_cw5n1h2txyewy\StartMenuExperienceHost.exe",
                 "$env:SystemRoot\SystemApps\MicrosoftWindows.Client.CBS_cw5n1h2txyewy\SearchHost.exe") {
    $name = Split-Path $exe -Leaf
    if (-not (Test-Path -LiteralPath $exe)) {
        if (Test-Path -LiteralPath "$exe.g11off") { "$name already off" } else { "$name not found, skipped" }
        continue
    }
    if (Test-Path -LiteralPath "$exe.g11off") { Remove-Item -LiteralPath "$exe.g11off" -Force }   # an update put a new copy back
    # Owned by TrustedInstaller: Administrators take ownership of this one file to rename it.
    & takeown.exe /F $exe /A 2>&1 | Out-Null
    & icacls.exe $exe /grant '*S-1-5-32-544:F' /Q 2>&1 | Out-Null
    # Windows starts them again within moments, so stop and rename in a short retry loop.
    $done = $false
    for ($i = 0; $i -lt 20 -and -not $done; $i++) {
        Get-Process ([IO.Path]::GetFileNameWithoutExtension($name)) -ErrorAction SilentlyContinue | Stop-Process -Force
        try { Rename-Item -LiteralPath $exe -NewName "$name.g11off" -ErrorAction Stop; $done = $true } catch { Start-Sleep -Milliseconds 250 }
    }
    if (-not $done) { throw "could not rename $exe (still in use)" }
    "$name renamed to $name.g11off"
}
'@ }

    @{ Id='pi.gamingservices'; When=@{ PostInstall='On' }; Source='plan section 3'
       Note='Gaming Services + Xbox app from the Store (Gaming=On builds only). The first-logon attempt is skipped when offline; this one retries until both are installed'
       Script=@'
# This script is shared by every ISO, so check what this PC was built with (written into the image by gamer11).
$build = Get-Content -LiteralPath 'C:\Windows\Setup\Scripts\gamer11-build.json' -Raw -ErrorAction SilentlyContinue | ConvertFrom-Json
if ($build -and $build.Profile.Gaming -ne 'On') { 'Gaming=Off build: skipping the Xbox app'; return }
$want = [ordered]@{ '9MWPM2CQNLHN' = 'Microsoft.GamingServices'; '9MV0B5HZVK9Z' = 'Microsoft.GamingApp' }
$missing = @($want.Keys | Where-Object { -not (Get-AppxPackage -Name $want[$_] -ErrorAction SilentlyContinue) })
if (-not $missing) { 'Gaming Services and Xbox app already installed'; return }
$wg = Get-G11Winget
if (-not $wg) { throw 'winget is not available' }
foreach ($id in $missing) {
    & $wg install --id $id --source msstore --silent --accept-package-agreements --accept-source-agreements --disable-interactivity | Out-String
}
$still = @($want.Keys | Where-Object { -not (Get-AppxPackage -Name $want[$_] -ErrorAction SilentlyContinue) } | ForEach-Object { $want[$_] })
if ($still) { throw "not installed yet: $($still -join ', ') (the Microsoft Store may need a sign-in or a moment after the first boot)" }
'@ }

    @{ Id='pi.timerset'; When=@{ PostInstall='On' }; Source='OtaK/timertool-rs v0.4.0'
       Note='TimerSet at logon with your measured timer resolution'
       Script=@'
$dir = "$env:LOCALAPPDATA\Programs\TimerTool"
Get-G11File -Url 'https://github.com/OtaK/timertool-rs/releases/download/v0.4.0/timerset_windows_v0.4.0.exe' -OutFile "$dir\TimerSet.exe" -Sha256 'B8076E2F1979F44D29B90C27F9E87D3AD004F21ED0DE90D8E1C1117C7241C6CC'
New-G11Shortcut -Path "$Startup\TimerSet.lnk" -Target "$dir\TimerSet.exe" -Arguments "-t $TimerRes"
'@ }

    @{ Id='pi.timerres'; When=@{ PostInstall='On' }; Source='timer res for kirby'
       Note='timer resolution sweep script + your results to C:\Tools\timer-res (never run automatically)'
       Script=@'
foreach ($f in 'README.md', 'timer_latency_sweep.ps1', 'timer_latency_results.csv') { Get-G11File -Url "$Base/timer-res/$f" -OutFile "$Tools\timer-res\$f" }
'@ }

    @{ Id='pi.windowswitcher'; When=@{ PostInstall='On' }; Source='sigoden/window-switcher v1.19.0'
       Note='window-switcher (Alt+Tab per app, Ctrl+` per window) with your window-switcher.ini, starts at logon'
       Script=@'
$dir = "$env:LOCALAPPDATA\Programs\window-switcher"; $zip = "$env:TEMP\window-switcher.zip"
Get-G11File -Url 'https://github.com/sigoden/window-switcher/releases/download/v1.19.0/window-switcher-v1.19.0-windows-64.zip' -OutFile $zip -Sha256 'E9C122B14AC0F81C557C9866E9913439CDA245E4410901E0CFE04C85A0119CE7'
# On a re-run it is already running and its exe is locked: stop it, update, start it again.
$running = @(Get-Process window-switcher -ErrorAction SilentlyContinue)
$running | Stop-Process -Force
if ($running) { Start-Sleep -Seconds 1 }
Expand-Archive -LiteralPath $zip -DestinationPath $dir -Force
Get-G11File -Url "$Base/window-switcher/window-switcher.ini" -OutFile "$dir\window-switcher.ini"
New-G11Shortcut -Path "$Startup\window-switcher.lnk" -Target "$dir\window-switcher.exe"
if ($running) { Start-Process -FilePath "$dir\window-switcher.exe" -WorkingDirectory $dir; 'window-switcher restarted' }
'@ }

    @{ Id='pi.rtss'; When=@{ PostInstall='On' }; Source='winget Guru3D.RTSS'
       Note='RivaTuner Statistics Server from winget (Guru3D does not allow re-hosting) + your Global and per-game profiles, starts at logon'
       Script=@'
$wg = Get-G11Winget
if (-not $wg) { throw 'winget is not available' }
$rt = "${env:ProgramFiles(x86)}\RivaTuner Statistics Server"
if (-not (Test-Path -LiteralPath "$rt\RTSS.exe")) {
    # --source winget: without it winget also asks the msstore source, and when that errors it refuses to pick one.
    & $wg install --id Guru3D.RTSS --exact --source winget --silent --accept-package-agreements --accept-source-agreements --disable-interactivity | Out-String
    if (-not (Test-Path -LiteralPath "$rt\RTSS.exe")) { throw "RTSS.exe not found after winget install (winget exit $LASTEXITCODE)" }
}
Get-Process RTSS -ErrorAction SilentlyContinue | Stop-Process -Force   # RTSS rewrites its profiles on exit
foreach ($f in 'Config', 'Global', 'CS2.exe.cfg', 'Deadlock.exe.cfg', 'FPSAimTrainer-Win64-Shipping.exe.cfg', 'FPSAimTrainer.exe.cfg') {
    Get-G11File -Url "$Base/rtss/Profiles/$f" -OutFile "$rt\Profiles\$f"
}
$action = New-ScheduledTaskAction -Execute "$rt\RTSS.exe" -Argument '/s'
$trigger = New-ScheduledTaskTrigger -AtLogOn -User ([Security.Principal.WindowsIdentity]::GetCurrent().Name)
$principal = New-ScheduledTaskPrincipal -UserId ([Security.Principal.WindowsIdentity]::GetCurrent().Name) -LogonType Interactive -RunLevel Highest
Register-ScheduledTask -TaskName 'RTSS' -Action $action -Trigger $trigger -Principal $principal -Force | Out-Null
'@ }

    @{ Id='pi.resmatch'; When=@{ PostInstall='On' }; Source='dotd1/resmatch v0.1.0'
       Note='resmatch (keeps a fullscreen game''s display mode until it exits), starts at logon'
       Script=@'
$dir = "$env:LOCALAPPDATA\Programs\resmatch"
Get-G11File -Url 'https://github.com/dotd1/resmatch/releases/download/v0.1.0/resmatch.exe' -OutFile "$dir\resmatch.exe" -Sha256 '0D0E9EF466C2EE9F81AF479C18507F5D209DE643A1BE7C4AC36B5FC97276A14F'
Start-Process -FilePath "$dir\resmatch.exe" -ArgumentList '--install' -Wait
if (-not (Get-Process resmatch -ErrorAction SilentlyContinue)) { Start-Process -FilePath "$dir\resmatch.exe" }
'@ }

    @{ Id='pi.skykakapo'; When=@{ PostInstall='On' }; Source='Update-SkyKakapo.ps1 + dotd1/firefox-profile'
       Note='SkyKakapo browser (latest stable, hash-checked by the updater) + desktop shortcut, update check at logon; uses your profile on D: and puts the fx-autoconfig loader back so your customizations keep working'
       Script=@'
# Your profile lives on D: (bookmarks, extensions, userChrome customizations), so it survives a reinstall of C:.
# Extensions collection: https://addons.mozilla.org/en-US/firefox/collections/20210016/base/
$skyProfile = 'D:\profiles\SkyKakapo\k6lc21ui.default-release-1'
$skyDir = "$env:LOCALAPPDATA\SkyKakapo\current"
$pp = @()
if (Test-Path -LiteralPath "$skyProfile\prefs.js") { $pp = @('-ProfilePath', $skyProfile) }
else { "profile not found on D: ($skyProfile): SkyKakapo will start with a new profile" }
Get-G11File -Url "$Base/skykakapo/Update-SkyKakapo.ps1" -OutFile "$Tools\Update-SkyKakapo.ps1"
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$Tools\Update-SkyKakapo.ps1" -Unattended -NoPrerelease @pp 2>&1
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$Tools\Update-SkyKakapo.ps1" -InstallAutostart @pp 2>&1
if (-not (Test-Path -LiteralPath "$skyDir\skykakapo.exe")) { throw "SkyKakapo is not installed ($skyDir\skykakapo.exe missing). Run C:\Tools\Update-SkyKakapo.ps1 by hand; it also runs at every logon." }
$lnk = "$([Environment]::GetFolderPath('Desktop'))\SkyKakapo.lnk"
if (-not (Test-Path -LiteralPath $lnk)) { New-G11Shortcut -Path $lnk -Target "$skyDir\skykakapo.exe" }   # the updater normally makes it
# Customizations (dotd1/firefox-profile). fx-autoconfig's loader (config.js) must sit in the browser folder.
$ref = 'e25ecf6f4e9eaad2ccf47453638e9ad2e7e83f9c'
$zip = "$env:TEMP\firefox-profile.zip"
Get-G11File -Url "https://github.com/dotd1/firefox-profile/archive/$ref.zip" -OutFile $zip
$dest = "$Tools\skykakapo-customizations"
if (Test-Path -LiteralPath $dest) { Remove-Item -LiteralPath $dest -Recurse -Force }
Expand-Archive -LiteralPath $zip -DestinationPath "$env:TEMP\firefox-profile" -Force
Move-Item -LiteralPath "$env:TEMP\firefox-profile\firefox-profile-$ref" -Destination $dest
Remove-Item -LiteralPath "$env:TEMP\firefox-profile" -Recurse -Force
if ($pp) {
    # The profile on D: already has the customizations: only the browser-folder loader is missing.
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$dest\install.ps1" -BrowserOnly -BrowserPath $skyDir 2>&1
    if (-not (Test-Path -LiteralPath "$skyDir\config.js")) { throw "fx-autoconfig loader was not installed into $skyDir" }
} else {
    # A new profile exists only after SkyKakapo has been started once, so the full install is a desktop shortcut.
    New-G11Shortcut -Path "$([Environment]::GetFolderPath('Desktop'))\Apply SkyKakapo customizations.lnk" -Target "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -Arguments "-NoProfile -NoExit -ExecutionPolicy Bypass -File `"$dest\install.ps1`"" -WorkDir $dest
}
'@ }

    @{ Id='pi.lghub'; When=@{ PostInstall='On' }; Source='gitlab.com/9dotd1/lghubdisable'
       Note='LGHUB Toggle menu script to C:\Tools + Start-menu shortcut (run as admin); never run automatically'
       Script=@'
Get-G11File -Url 'https://gitlab.com/9dotd1/lghubdisable/-/raw/f463552b85cd7157d0bb720ac2b7d0844890104a/LGHUB-Toggle.ps1' -OutFile "$Tools\LGHUB-Toggle.ps1" -Sha256 '84FE808F84CFA076A0F261F799DECC34DCBE6784CC8AA7613804725E41B76A0D'
New-G11Shortcut -Path "$Programs\LGHUB Toggle.lnk" -Target "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -Arguments "-NoProfile -ExecutionPolicy Bypass -File `"$Tools\LGHUB-Toggle.ps1`"" -WorkDir $Tools -RunAsAdmin
'@ }

    @{ Id='pi.fluentcleaner'; When=@{ PostInstall='On' }; Source='builtbybel/FluentCleaner Classic 26.12.04'
       Note='FluentCleaner Classic to C:\Tools\FluentCleaner with your cleaner selection and exclusions, and a daily 3:00 task that updates the Winapp2 database and then cleans'
       Script=@'
$dir = "$Tools\FluentCleaner"; $zip = "$env:TEMP\FluentCleaner-Classic.zip"
Get-G11File -Url 'https://github.com/builtbybel/FluentCleaner/releases/download/26.12.04/FluentCleaner-Classic-net48.zip' -OutFile $zip -Sha256 '8EF539FA12EB1670B9AA554B6E2659A2CEF43ED4A7BE59DA69D79F45FB0599DA'
Expand-Archive -LiteralPath $zip -DestinationPath "$env:TEMP\FluentCleaner-Classic" -Force
New-Item -ItemType Directory -Force -Path $dir | Out-Null
# Copy over an existing install, but keep its Winapp2.ini: the daily task keeps that one newer than the zip's.
Get-ChildItem -LiteralPath "$env:TEMP\FluentCleaner-Classic\FluentCleaner-Classic-net48" | Where-Object { -not ($_.Name -eq 'Winapp2.ini' -and (Test-Path -LiteralPath "$dir\Winapp2.ini")) } | Copy-Item -Destination $dir -Recurse -Force
Remove-Item -LiteralPath "$env:TEMP\FluentCleaner-Classic" -Recurse -Force
Get-G11File -Url "$Base/fluentcleaner/Update-And-Clean.ps1" -OutFile "$dir\Update-And-Clean.ps1"
# Cleaner selection (Claude Code Sessions, saved passwords, logins, cookies and browser sessions unticked) and
# exclusions (shader caches, browser Service Workers, Claude's temp folder). Never overwrites settings you changed.
$settings = "$env:APPDATA\FluentCleaner\settings.json"
if (Test-Path -LiteralPath $settings) { "kept your existing $settings" }
else { Get-G11File -Url "$Base/fluentcleaner/settings.json" -OutFile $settings }
# Same name as the app's own Scheduler, so Classic's Scheduler page shows and edits it. Runs as admin, so Windows'
# own cleanup handlers (old updates and so on) are included; a run missed while the PC was off starts at logon.
$user = [Security.Principal.WindowsIdentity]::GetCurrent().Name
$action = New-ScheduledTaskAction -Execute "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$dir\Update-And-Clean.ps1`"" -WorkingDirectory $dir
$trigger = New-ScheduledTaskTrigger -Daily -At 3:00am
$principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Highest
$set = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Hours 1) -MultipleInstances IgnoreNew
Register-ScheduledTask -TaskName 'FluentCleaner AutoClean' -Action $action -Trigger $trigger -Principal $principal -Settings $set -Force | Out-Null
New-G11Shortcut -Path "$Programs\FluentCleaner.lnk" -Target "$dir\FluentCleaner.Classic.exe" -RunAsAdmin
'FluentCleaner installed, daily clean at 3:00 scheduled'
'@ }
)
}
