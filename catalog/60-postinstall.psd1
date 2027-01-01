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
# turns them on again; pi.reapply then runs this step again. Only done when Vain Start is there to take over the Win key.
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

    @{ Id='pi.runtimes'; When=@{ PostInstall='On' }; Source='Microsoft: aka.ms/vc14 permalinks + DirectX End-User Runtimes (June 2010), download id 8109'
       Note='Visual C++ v14 runtime (2015 and later, x64 + x86) and the DirectX June 2010 libraries (d3dx9, XInput 1.3, XAudio 2.7) that older games need. Downloaded from Microsoft, installed, installers deleted. The Visual C++ links always serve the newest version, so they cannot be pinned: every file must carry a valid Microsoft signature instead'
       Script=@'
$w = "$env:SystemRoot\Temp\g11-runtimes"   # no spaces, and only administrators can change files in it
function Get-G11MsInstaller([string]$Url, [string]$OutFile) {
    Invoke-WebRequest -Uri $Url -OutFile $OutFile -UseBasicParsing -TimeoutSec 900
    $sig = Get-AuthenticodeSignature -LiteralPath $OutFile
    if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch '^CN=Microsoft Corporation,') { throw "$(Split-Path $OutFile -Leaf): no valid Microsoft signature ($($sig.Status))" }
}
function Get-G11VcVersion([string]$Arch) {
    foreach ($k in "HKLM:\SOFTWARE\Microsoft\VisualStudio\14.0\VC\Runtimes\$Arch", "HKLM:\SOFTWARE\WOW6432Node\Microsoft\VisualStudio\14.0\VC\Runtimes\$Arch") {
        $r = Get-ItemProperty -LiteralPath $k -ErrorAction SilentlyContinue
        if ($r -and $r.Installed -eq 1) { return [version]("$($r.Version)".TrimStart('v')) }
    }
}
function Get-G11MissingDx {
    foreach ($d in 'System32', 'SysWOW64') { foreach ($f in 'd3dx9_43.dll', 'd3dx10_43.dll', 'd3dx11_43.dll', 'D3DCompiler_43.dll', 'xinput1_3.dll', 'XAudio2_7.dll') {
        if (-not (Test-Path -LiteralPath "$env:SystemRoot\$d\$f")) { "$d\$f" }
    } }
}
$vcMin = [version]'14.44'   # last Visual Studio 2022 runtime; anything older is updated
if (Test-Path -LiteralPath $w) { Remove-Item -LiteralPath $w -Recurse -Force }
New-Item -ItemType Directory -Force -Path $w | Out-Null
try {
    foreach ($arch in 'x64', 'x86') {
        $have = Get-G11VcVersion $arch
        if ($have -and $have -ge $vcMin) { "Visual C++ $arch $have already installed"; continue }
        Get-G11MsInstaller "https://aka.ms/vc14/vc_redist.$arch.exe" "$w\vc_redist.$arch.exe"
        $p = Start-Process -FilePath "$w\vc_redist.$arch.exe" -ArgumentList '/install /quiet /norestart' -Wait -PassThru
        if ($p.ExitCode -notin 0, 1638, 3010) { throw "vc_redist.$arch.exe failed (exit $($p.ExitCode))" }   # 1638: newer one there, 3010: done, wants a restart
        $have = Get-G11VcVersion $arch
        if (-not $have) { throw "Visual C++ $arch not found after setup (exit $($p.ExitCode))" }
        "Visual C++ $arch $have installed$(if ($p.ExitCode -eq 3010) { ' (restart to finish)' })"
    }
    if (Get-G11MissingDx) {
        Get-G11MsInstaller 'https://download.microsoft.com/download/8/4/a/84a35bf1-dafe-4ae8-82af-ad2ae20b6b14/directx_Jun2010_redist.exe' "$w\directx_Jun2010_redist.exe"
        New-Item -ItemType Directory -Force -Path "$w\dx" | Out-Null
        $p = Start-Process -FilePath "$w\directx_Jun2010_redist.exe" -ArgumentList "/Q /C /T:$w\dx" -Wait -PassThru
        if (-not (Test-Path -LiteralPath "$w\dx\DXSETUP.exe")) { throw "DirectX package did not unpack (exit $($p.ExitCode))" }
        $p = Start-Process -FilePath "$w\dx\DXSETUP.exe" -ArgumentList '/silent' -Wait -PassThru
        $missing = @(Get-G11MissingDx)
        if ($missing) { throw "DirectX setup (exit $($p.ExitCode)) left out: $($missing -join ', ')" }
        'DirectX June 2010 libraries installed'
    } else { 'DirectX June 2010 libraries already installed' }
} finally {
    Remove-Item -LiteralPath $w -Recurse -Force -ErrorAction SilentlyContinue
    if (Test-Path -LiteralPath $w) { "could not delete $w yet; the next run does" } else { 'installers deleted' }
}
'@ }

    @{ Id='pi.nvtelemetry'; When=@{ PostInstall='On' }; Source='BlitzStock (NVIDIA telemetry)'
       Note='NVIDIA driver telemetry off: two registry values, the NvTm* scheduled tasks and the old telemetry service. No driver file is touched. Without an NVIDIA driver it does nothing; pi.reapply runs it again after each driver install'
       Script=@'
$drv = 'HKLM:\SYSTEM\CurrentControlSet\Services\nvlddmkm'
if (-not (Test-Path -LiteralPath $drv)) { 'no NVIDIA driver installed, nothing to do'; return }
foreach ($v in @(@('HKLM:\SOFTWARE\NVIDIA Corporation\NvControlPanel2\Client', 'OptInOrOutPreference'), @("$drv\Global\Startup", 'SendTelemetryData'))) {
    if (-not (Test-Path -LiteralPath $v[0])) { New-Item -Path $v[0] -Force | Out-Null }
    Set-ItemProperty -LiteralPath $v[0] -Name $v[1] -Value 0 -Type DWord
    "$($v[1]) = 0"
}
Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object { $_.TaskName -match '^NvTm(Mon|Rep)' -and $_.State -ne 'Disabled' } |
    ForEach-Object { $_ | Disable-ScheduledTask | Out-Null; "disabled task $($_.TaskName)" }
if (Get-Service -Name NvTelemetryContainer -ErrorAction SilentlyContinue) {   # older drivers only
    Set-Service -Name NvTelemetryContainer -StartupType Disabled
    Stop-Service -Name NvTelemetryContainer -Force -ErrorAction SilentlyContinue
    'NvTelemetryContainer disabled'
}
'@ }

    @{ Id='pi.crossdevice'; When=@{ PostInstall='On' }; Source='https://learn.microsoft.com/en-us/windows/client-management/mdm/policy-csp-connectivity#disablecrossdeviceresume'
       Note='Cross Device Resume ("continue from your phone") off without the "Windows cannot find CrossDeviceResume.exe" error at sign-in: file name restored, systray.exe opens instead, policy on. An update can undo it; pi.reapply then runs this step again'
       Script=@'
# Windows starts CrossDeviceResume.exe at every sign-in, also with the DisableCrossDeviceResume policy on. If the file was
# renamed, or its Image File Execution Options "Debugger" points to a program that doesn't exist, every boot shows
# "Windows cannot find ...\CrossDeviceResume.exe". So the file keeps its name and the Debugger is systray.exe, which exits at once.
$exe = "$env:SystemRoot\SystemApps\MicrosoftWindows.Client.CBS_cw5n1h2txyewy\CrossDeviceResume.exe"
if (-not (Test-Path -LiteralPath $exe) -and (Test-Path -LiteralPath "$exe.disabled")) {
    # Owned by TrustedInstaller: Administrators take ownership of this one file to rename it.
    & takeown.exe /F "$exe.disabled" /A 2>&1 | Out-Null
    & icacls.exe "$exe.disabled" /grant '*S-1-5-32-544:F' /Q 2>&1 | Out-Null
    Rename-Item -LiteralPath "$exe.disabled" -NewName 'CrossDeviceResume.exe'
    'CrossDeviceResume.exe.disabled renamed back to CrossDeviceResume.exe'
}
$k = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\CrossDeviceResume.exe'
if (-not (Test-Path -LiteralPath $k)) { New-Item -Path $k -Force | Out-Null }
Set-ItemProperty -LiteralPath $k -Name 'Debugger' -Value "$env:SystemRoot\System32\systray.exe" -Type String
'CrossDeviceResume.exe opens systray.exe instead'
$k = 'HKLM:\SOFTWARE\Microsoft\PolicyManager\default\Connectivity\DisableCrossDeviceResume'
if (Test-Path -LiteralPath $k) { Set-ItemProperty -LiteralPath $k -Name 'value' -Value 1 -Type DWord; 'DisableCrossDeviceResume policy = 1' }
'@ }

    @{ Id='pi.reapply'; When=@{ PostInstall='On' }; Source='postinstall\reapply in this repo; idea from BlitzStock'
       Note='logon task that compares the Windows build and NVIDIA driver version with the last ones it saw and, when either changed, runs pi.vainstart, pi.nvtelemetry and pi.crossdevice again and disables the telemetry tasks setup had disabled'
       Script=@'
$dir = "$env:SystemRoot\Setup\Scripts"
Get-G11File -Url "$Base/PostInstall.ps1" -OutFile "$dir\Reapply-PostInstall.ps1"   # the steps it runs, same commit as this script
Get-G11File -Url "$Base/reapply/reapply-after-update.ps1" -OutFile "$dir\Reapply-AfterUpdate.ps1"
& "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "$dir\Reapply-AfterUpdate.ps1" -Register 2>&1
if (-not (Get-ScheduledTask -TaskName 'gamer11 re-apply after update' -ErrorAction SilentlyContinue)) { throw 're-apply task was not registered' }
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
       Note='RivaTuner Statistics Server from winget (Guru3D does not allow re-hosting) + your Global and per-game profiles, starts 30 seconds after logon'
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
$trigger.Delay = 'PT30S'   # the replacement shell has to be up first
$principal = New-ScheduledTaskPrincipal -UserId ([Security.Principal.WindowsIdentity]::GetCurrent().Name) -LogonType Interactive -RunLevel Highest
# Not named 'RTSS': RTSS manages a task of that name itself (StartWithWindows in Config, 0 here), without a delay.
Unregister-ScheduledTask -TaskName 'RTSS' -Confirm:$false -ErrorAction SilentlyContinue
Register-ScheduledTask -TaskName 'RTSS delayed start' -Action $action -Trigger $trigger -Principal $principal -Force | Out-Null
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

    @{ Id='pi.oc'; When=@{ PostInstall='On' }; Source='oc\ in this repo + irusanov/SMUDebugTool v1.45, irusanov/ZenTimings v143.791, rawhide-kobayashi/ryzen-smu-cli 0.1.3, y-cruncher v0.8.7.9547b, sp00n/CoreCycler v0.11.0.3, Orbmu2k/nvidiaProfileInspector v3.0.2.3, winget REALiX.HWiNFO'
       Note='oc scripts to C:\Tools\oc (view\ = read-only viewers) with the tools they use, plus ZenTimings, CoreCycler, nvidiaProfileInspector and HWiNFO with Start-menu shortcuts. Nothing is applied or started: CO, GPU cap and stress tests stay manual (stop the FACEIT driver before ZenStates tools)'
       Script=@'
$repo = $Base -replace '/postinstall$', ''
$oc = "$Tools\oc"
# Unpack a zip (or 7z, with Windows' bsdtar) into $Dest, replacing what was there. $Inner = folder inside the archive to take.
function Expand-G11([string]$Archive, [string]$Dest, [string]$Inner = '') {
    $x = "$env:TEMP\g11-expand"; if (Test-Path -LiteralPath $x) { Remove-Item -LiteralPath $x -Recurse -Force }
    New-Item -ItemType Directory -Force -Path $x | Out-Null
    if ($Archive -like '*.7z') {
        # bsdtar skips a few files with non-ASCII names (unused digit samples) and then exits non-zero: check the result instead
        Start-Process -FilePath "$env:SystemRoot\System32\tar.exe" -ArgumentList '-xf', "`"$Archive`"", '-C', "`"$x`"" -Wait -WindowStyle Hidden
    } else { Expand-Archive -LiteralPath $Archive -DestinationPath $x -Force }
    $src = if ($Inner) { Join-Path $x $Inner } else { $x }
    if (-not (Test-Path -LiteralPath $src)) { throw "$Inner not found in $Archive" }
    if (Test-Path -LiteralPath $Dest) { Remove-Item -LiteralPath $Dest -Recurse -Force }
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Dest) | Out-Null
    Move-Item -LiteralPath $src -Destination $Dest
    if (Test-Path -LiteralPath $x) { Remove-Item -LiteralPath $x -Recurse -Force }
}
# Scripts from this repo, same commit as this post-install
foreach ($f in 'README.md', 'bios-os-tweak-triage.md', 'cpu-co.ps1', 'co_search.py', 'ycruncher_hwinfo.py', 'co-at-startup.ps1', 'cpu-loadtest.ps1', 'gpu-undervolt.ps1',
               'view/ram-timings.ps1', 'view/gpu-clocks.ps1', 'view/hwinfo-sensors.ps1') {
    Get-G11File -Url "$repo/oc/$f" -OutFile (Join-Path $oc ($f -replace '/', '\'))
}
# ZenStates-Core.dll for cpu-co.ps1 / ram-timings.ps1 comes with SMUDebugTool (oc\SMUDebugTool\)
Get-G11File -Url 'https://github.com/irusanov/SMUDebugTool/releases/download/v1.45/SMUDebugTool_v1.45.zip' -OutFile "$env:TEMP\SMUDebugTool_v1.45.zip" -Sha256 '9022B1604D6239DC21D97839C6D14575C0FF9E7D081ECBFF73F5FBAFE08593E4'
Expand-G11 "$env:TEMP\SMUDebugTool_v1.45.zip" "$oc\SMUDebugTool"
# ryzen-smu-cli for co-at-startup.ps1 (oc\ryzen-smu-cli\)
Get-G11File -Url 'https://github.com/rawhide-kobayashi/ryzen-smu-cli/releases/download/0.1.3/ryzen-smu-cli-0.1.3.zip' -OutFile "$env:TEMP\ryzen-smu-cli-0.1.3.zip" -Sha256 '0131955F780566D43F464350C65DE7F929DD9CB57A583C401FE7545712E98FFB'
Expand-G11 "$env:TEMP\ryzen-smu-cli-0.1.3.zip" "$oc\ryzen-smu-cli"
# y-cruncher at the path co_search.py / ycruncher_hwinfo.py use by default
Get-G11File -Url 'https://www.numberworld.org/y-cruncher/y-cruncher%20v0.8.7.9547b.zip' -OutFile "$env:TEMP\y-cruncher-0.8.7.9547b.zip" -Sha256 '3BE696C1CC44907F2EA73AAC35DE4A5D45048255308F34ED4410A743163A4F87'
Expand-G11 "$env:TEMP\y-cruncher-0.8.7.9547b.zip" "$Tools\y-cruncher" 'y-cruncher v0.8.7.9547b'
Get-G11File -Url 'https://github.com/irusanov/ZenTimings/releases/download/v143.791/ZenTimings_v143.791.zip' -OutFile "$env:TEMP\ZenTimings_v143.791.zip" -Sha256 'E3BA2FF40D2BF66680D974158842A3682A8B22256E11433225EE72102E1B3968'
Expand-G11 "$env:TEMP\ZenTimings_v143.791.zip" "$Tools\ZenTimings"
# CoreCycler keeps its logs and configs in its own folder: only unpack when this version is not there yet
if (-not (Test-Path -LiteralPath "$Tools\CoreCycler\.g11-v0.11.0.3")) {
    Get-G11File -Url 'https://github.com/sp00n/CoreCycler/releases/download/v0.11.0.3/CoreCycler-v0.11.0.3.7z' -OutFile "$env:TEMP\CoreCycler-v0.11.0.3.7z" -Sha256 '721ED2948B51A2FC7C60289ECB7CBF62057B22D54C4BA5DC70AC5A107FCC1A63'
    Expand-G11 "$env:TEMP\CoreCycler-v0.11.0.3.7z" "$Tools\CoreCycler" 'CoreCycler-v0.11.0.3'
    if (-not (Test-Path -LiteralPath "$Tools\CoreCycler\script-corecycler.ps1")) { throw 'CoreCycler did not unpack (script-corecycler.ps1 missing)' }
    New-Item -ItemType File -Force -Path "$Tools\CoreCycler\.g11-v0.11.0.3" | Out-Null
} else { 'CoreCycler v0.11.0.3 already there' }
Get-G11File -Url 'https://github.com/Orbmu2k/nvidiaProfileInspector/releases/download/v3.0.2.3/nvidiaProfileInspector.zip' -OutFile "$env:TEMP\nvidiaProfileInspector-3.0.2.3.zip" -Sha256 'E2D12F0956377EFD0021BF5B1F63E5B05ECD6732A311274DB679DBE598AD4E61'
Expand-G11 "$env:TEMP\nvidiaProfileInspector-3.0.2.3.zip" "$Tools\nvidiaProfileInspector"
# HWiNFO: its site blocks scripted downloads of the portable zip, so the winget installer is used
$hw = "$env:ProgramFiles\HWiNFO64\HWiNFO64.exe"
if (-not (Test-Path -LiteralPath $hw)) {
    $wg = Get-G11Winget
    if (-not $wg) { throw 'winget is not available (HWiNFO not installed; the rest of this step is done)' }
    & $wg install --id REALiX.HWiNFO --exact --source winget --silent --accept-package-agreements --accept-source-agreements --disable-interactivity | Out-String
    if (-not (Test-Path -LiteralPath $hw)) { throw "HWiNFO64.exe not found after winget install (winget exit $LASTEXITCODE)" }
}
$ps = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
New-G11Shortcut -Path "$Programs\oc\ZenTimings.lnk" -Target "$Tools\ZenTimings\ZenTimings.exe" -RunAsAdmin
New-G11Shortcut -Path "$Programs\oc\SMUDebugTool.lnk" -Target "$oc\SMUDebugTool\SMUDebugTool.exe" -RunAsAdmin
New-G11Shortcut -Path "$Programs\oc\nvidiaProfileInspector.lnk" -Target "$Tools\nvidiaProfileInspector\nvidiaProfileInspector.exe" -RunAsAdmin
New-G11Shortcut -Path "$Programs\oc\HWiNFO64.lnk" -Target $hw -RunAsAdmin
New-G11Shortcut -Path "$Programs\oc\CoreCycler.lnk" -Target "$Tools\CoreCycler\Run CoreCycler.bat" -RunAsAdmin
New-G11Shortcut -Path "$Programs\oc\RAM timings (live).lnk" -Target $ps -Arguments "-NoProfile -NoExit -ExecutionPolicy Bypass -File `"$oc\view\ram-timings.ps1`"" -WorkDir $oc -RunAsAdmin
New-G11Shortcut -Path "$Programs\oc\GPU clocks (live).lnk" -Target $ps -Arguments "-NoProfile -NoExit -ExecutionPolicy Bypass -File `"$oc\view\gpu-clocks.ps1`"" -WorkDir $oc
New-G11Shortcut -Path "$Programs\oc\oc scripts (PowerShell here).lnk" -Target $ps -Arguments '-NoProfile -NoExit -ExecutionPolicy Bypass' -WorkDir $oc -RunAsAdmin
"oc scripts and tools in $oc and $Tools; Start menu folder 'oc'"
'@ }

    @{ Id='pi.cs2tools'; When=@{ PostInstall='On' }; Source='games\cs2 in this repo + GameTechDev/PresentMon v1.10.0 and v2.6.1, NuGet python 3.12.8'
       Note='CS2 benchmark scripts (C:\Tools\cs2\bench, with PresentMon 1.10 and a private Python) and SpikeWatch (C:\Tools\cs2\spikewatch, with PresentMon 2.6.1). Nothing is started'
       Script=@'
$repo = $Base -replace '/postinstall$', ''
$bench = "$Tools\cs2\bench"; $spike = "$Tools\cs2\spikewatch"
foreach ($f in 'README.md', 'affinity_sweep.py', 'logon-bench.ps1', 'timer-ab-bench.ps1', 'gpu-uv-bench.ps1') { Get-G11File -Url "$repo/games/cs2/bench/$f" -OutFile "$bench\$f" }
foreach ($f in 'README.md', 'cs2-spikewatch.ps1') { Get-G11File -Url "$repo/games/cs2/spikewatch/$f" -OutFile "$spike\$f" }
Get-G11File -Url 'https://github.com/GameTechDev/PresentMon/releases/download/v1.10.0/PresentMon-1.10.0-x64.exe' -OutFile "$bench\tools\PresentMon-1.10.0-x64.exe" -Sha256 'E57A2F8EE1DE1EF1A5516D875F1B115E881943CD729FE9C5A2F88B1DC79A8A3B'
Get-G11File -Url 'https://github.com/GameTechDev/PresentMon/releases/download/v2.6.1/PresentMon-2.6.1-x64.exe' -OutFile "$spike\PresentMon\PresentMon-2.6.1-x64.exe" -Sha256 '809C339627136CB618B1C702A330045614D90BED42A9A4C74F0D817D8142845A'
# The bench scripts look for tools\python-pkg\tools\python.exe (the NuGet "python" package: a full Python, no installer, not on PATH)
if (-not (Test-Path -LiteralPath "$bench\tools\python-pkg\tools\python.exe")) {
    Get-G11File -Url 'https://www.nuget.org/api/v2/package/python/3.12.8' -OutFile "$env:TEMP\python.3.12.8.zip" -Sha256 '406856BE971D957E0BEE7A5CEFE20A5EC78D70A495E9E33CD0E53D31FAEC049D'
    Expand-Archive -LiteralPath "$env:TEMP\python.3.12.8.zip" -DestinationPath "$bench\tools\python-pkg" -Force
    if (-not (Test-Path -LiteralPath "$bench\tools\python-pkg\tools\python.exe")) { throw 'python.exe missing after unpacking the NuGet package' }
}
$ps = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
$pwsh = "$env:ProgramFiles\PowerShell\7\pwsh.exe"; if (Test-Path -LiteralPath $pwsh) { $ps = $pwsh }   # SpikeWatch keeps up better on PowerShell 7
New-G11Shortcut -Path "$Programs\oc\CS2 SpikeWatch.lnk" -Target $ps -Arguments "-NoProfile -ExecutionPolicy Bypass -File `"$spike\cs2-spikewatch.ps1`"" -WorkDir $spike -RunAsAdmin
"CS2 bench in $bench, SpikeWatch in $spike"
'@ }

    @{ Id='pi.scewin'; When=@{ PostInstall='On' }; Source='ab3lkaizen/SCEHUB method (SCEWIN from MSI Center) + jrathlev/InnoUnpacker innounp-2 ui_2_2_14'
       Note='AMI SCEWIN to C:\Tools\SCEWIN with SCEHUB''s Export.bat, taken out of the official MSI Center download (about 570 MB; only when SCEWIN is not there yet). MSI changes that file with every release, so it cannot be pinned: SCEWIN_64.exe must carry a valid AMI signature instead. Import.bat is left out on purpose: import only the blocks for one setting, never a whole export'
       Script=@'
$dir = "$Tools\SCEWIN"
if (Test-Path -LiteralPath "$dir\SCEWIN_64.exe") { "SCEWIN already in $dir"; return }
$w = "$env:TEMP\g11-scewin"
if (Test-Path -LiteralPath $w) { Remove-Item -LiteralPath $w -Recurse -Force }
New-Item -ItemType Directory -Force -Path $w | Out-Null
try {
    # SCEHUB's own DL_SCEWIN.exe uses innoextract 1.9, which cannot read MSI's Inno Setup 6.7 installers; innounp-2 can.
    Get-G11File -Url 'https://github.com/jrathlev/InnoUnpacker-Windows-GUI/releases/download/ui_2_2_14/innounp-2.zip' -OutFile "$w\innounp-2.zip" -Sha256 '078DDB005AA17E669F0B5545980BFF92200F7401418174172DCA0D75F9E5D8F0'
    Expand-Archive -LiteralPath "$w\innounp-2.zip" -DestinationPath "$w\innounp" -Force
    $iu = "$w\innounp\innounp.exe"
    function Expand-G11Inno([string]$Exe, [string]$Out, [string[]]$Mask = @()) {
        $r = & $iu -x -b -q -y -o "-d$Out" $Exe @Mask 2>&1
        if ($LASTEXITCODE -ne 0) { throw "innounp failed on $(Split-Path $Exe -Leaf): $($r | Select-Object -Last 2)" }
    }
    Invoke-WebRequest -Uri 'https://download.msi.com/uti_exe/desktop/MSI-Center.zip' -OutFile "$w\MSI-Center.zip" -UseBasicParsing -TimeoutSec 1800
    Expand-Archive -LiteralPath "$w\MSI-Center.zip" -DestinationPath "$w\mc" -Force
    $setup = Get-ChildItem -LiteralPath "$w\mc" -Filter 'MSI Center_*.exe' | Sort-Object Name | Select-Object -Last 1
    if (-not $setup) { throw 'MSI Center installer not found in MSI-Center.zip' }
    Expand-G11Inno $setup.FullName "$w\x1" '*.appxbundle'
    $bundle = Get-ChildItem -LiteralPath "$w\x1" -Recurse -Filter '*.appxbundle' | Select-Object -First 1
    if (-not $bundle) { throw 'appxbundle not found in the MSI Center installer' }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $z = [IO.Compression.ZipFile]::OpenRead($bundle.FullName)
    try { $e = $z.Entries | Where-Object { $_.Name -match '_x64\.appx$' } | Select-Object -First 1
          if (-not $e) { throw 'x64 appx not found in the bundle' }
          [IO.Compression.ZipFileExtensions]::ExtractToFile($e, "$w\mc.appx", $true) } finally { $z.Dispose() }
    $z = [IO.Compression.ZipFile]::OpenRead("$w\mc.appx")
    try { $e = $z.Entries | Where-Object { $_.FullName -match 'Package/MSI(%20| )Center(%20| )SDK\.exe$' } | Select-Object -First 1
          if (-not $e) { throw 'MSI Center SDK.exe not found in the appx' }
          [IO.Compression.ZipFileExtensions]::ExtractToFile($e, "$w\sdk.exe", $true) } finally { $z.Dispose() }
    Expand-G11Inno "$w\sdk.exe" "$w\x2"
    $eng = Get-ChildItem -LiteralPath "$w\x2" -Recurse -Filter 'Engine Lib_*.exe' | Sort-Object Name | Select-Object -Last 1
    if (-not $eng) { throw 'Engine Lib installer not found in MSI Center SDK' }
    Expand-G11Inno $eng.FullName "$w\x3"
    $exe = Get-ChildItem -LiteralPath "$w\x3" -Recurse -Filter 'SCEWIN_64.exe' | Sort-Object FullName | Select-Object -Last 1
    if (-not $exe) { throw 'SCEWIN_64.exe not found in Engine Lib' }
    $sig = Get-AuthenticodeSignature -LiteralPath $exe.FullName
    if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'American Megatrends|AMI US HOLDINGS') { throw "SCEWIN_64.exe signature not valid/AMI ($($sig.Status), $($sig.SignerCertificate.Subject))" }
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    foreach ($f in 'SCEWIN_64.exe', 'amifldrv64.sys', 'amigendrv64.sys') { Copy-Item -LiteralPath (Join-Path $exe.DirectoryName $f) -Destination $dir -Force }
    Get-G11File -Url 'https://raw.githubusercontent.com/ab3lkaizen/SCEHUB/63452abfb854f2df3c2876a7a4a94b8dc11d9aeb/Export.bat' -OutFile "$dir\Export.bat" -Sha256 '0DE9EB29AEA2D9CAF617AEC23668A8A4E08B118BAC32CDE9092AD20573C6158B'
    "SCEWIN $(Split-Path $exe.DirectoryName -Leaf) from $($setup.Name) -> $dir (signed by $($sig.SignerCertificate.Subject -replace ',.*'))"
} finally { if (Test-Path -LiteralPath $w) { Remove-Item -LiteralPath $w -Recurse -Force -ErrorAction SilentlyContinue } }
New-G11Shortcut -Path "$Programs\oc\SCEWIN export (stop FACEIT first).lnk" -Target "$dir\Export.bat" -RunAsAdmin
'@ }

    @{ Id='pi.timesync'; When=@{ PostInstall='On' }; Source='postinstall\time-sync in this repo'
       Note='logon task (SYSTEM) that asks an NTP server for the time once, sets the clock and exits; works without the Windows Time service'
       Script=@'
$f = "$Tools\time-sync\time-sync.ps1"
Get-G11File -Url "$Base/time-sync/time-sync.ps1" -OutFile $f
& "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File $f -Register 2>&1
if (-not (Get-ScheduledTask -TaskName 'gamer11 time sync at logon' -ErrorAction SilentlyContinue)) { throw 'time sync task was not registered' }
& "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File $f 2>&1   # sync now as well
'@ }

    @{ Id='pi.everything'; When=@{ PostInstall='On' }; Source='voidtools Everything 1.4.1.1032 x64'
       Note='Everything search, installed for all users (settings in %APPDATA%\Everything, runs as administrator). Skipped when Everything is already installed'
       Script=@'
$dir = "$env:ProgramFiles\Everything"
if (Test-Path -LiteralPath "$dir\Everything.exe") { "Everything already installed ($((Get-Item -LiteralPath "$dir\Everything.exe").VersionInfo.FileVersion))"; return }
$setup = "$env:TEMP\Everything-1.4.1.1032.x64-Setup.exe"
Get-G11File -Url 'https://www.voidtools.com/Everything-1.4.1.1032.x64-Setup.exe' -OutFile $setup -Sha256 'C42EFAD041D4C0BB4D4AC97AE7CBE89F153EC1FE078772392E749C7F5D5282D3'
$p = Start-Process -FilePath $setup -ArgumentList '/S' -Wait -PassThru
if (-not (Test-Path -LiteralPath "$dir\Everything.exe")) { throw "Everything.exe not found after setup (exit $($p.ExitCode))" }
# Same choices as the build PC: settings and database in %APPDATA%\Everything, run as administrator (no service).
Get-Process Everything -ErrorAction SilentlyContinue | Stop-Process -Force
Set-Content -LiteralPath "$dir\Everything.ini" -Encoding ascii -Value @(
    '; Please make sure Everything is not running before modifying this file.', '[Everything]',
    '; settings stored in %APPDATA%\Everything\Everything.ini', 'app_data=1', 'run_as_admin=1')
'Everything installed'
'@ }

    @{ Id='pi.helium'; When=@{ PostInstall='On' }; Source='imputnet/helium-windows 0.23.1.1'
       Note='Helium browser, per-user install (%LOCALAPPDATA%\imput\Helium) with its desktop and Start-menu shortcuts. Skipped when Helium is already installed, so a running browser is never touched'
       Script=@'
$exe = "$env:LOCALAPPDATA\imput\Helium\Application\chrome.exe"
if ((Test-Path -LiteralPath $exe) -or (Test-Path -LiteralPath "$env:ProgramFiles\imput\Helium\Application\chrome.exe")) { 'Helium already installed'; return }
$setup = "$env:TEMP\helium_0.23.1.1_x64-installer.exe"
Get-G11File -Url 'https://github.com/imputnet/helium-windows/releases/download/0.23.1.1/helium_0.23.1.1_x64-installer.exe' -OutFile $setup -Sha256 'E681E3EBAD098F46E2BDAED4BAD57ECDFCB39EE3AFBBB7F85EBBA27CB3F98F2E'
# NSIS wrapper around Chromium's setup.exe: /S = current user, no browser launch
$p = Start-Process -FilePath $setup -ArgumentList '/S' -Wait -PassThru
if (-not (Test-Path -LiteralPath $exe)) { throw "Helium not found after setup (exit $($p.ExitCode))" }
Remove-Item -LiteralPath $setup -Force -ErrorAction SilentlyContinue
'Helium installed'
'@ }

    @{ Id='pi.browsers'; When=@{ PostInstall='On' }; Source='postinstall\browsers in this repo; Alex313031/Thorium-Win + gz83/thorium, imputnet/helium-windows, Update-SkyKakapo.ps1'
       Note='desktop shortcut "Install a browser": pick Thorium, Helium or SkyKakapo and it downloads and installs the newest version at that moment. Nothing is installed by this step. Newest versions cannot be pinned, so the script checks each download against the publisher''s SHA-256 (Helium also its signature)'
       Script=@'
Get-G11File -Url "$Base/browsers/Install-Browser.ps1" -OutFile "$Tools\Install-Browser.ps1"
Get-G11File -Url "$Base/skykakapo/Update-SkyKakapo.ps1" -OutFile "$Tools\Update-SkyKakapo.ps1"   # Install-Browser.ps1 uses it for SkyKakapo
# Not as administrator: all three install for the current user.
$lnk = "$([Environment]::GetFolderPath('Desktop'))\Install a browser.lnk"
New-G11Shortcut -Path $lnk -Target "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -Arguments "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$Tools\Install-Browser.ps1`"" -WorkDir $Tools
$s = (New-Object -ComObject WScript.Shell).CreateShortcut($lnk)
$s.IconLocation = "$env:SystemRoot\System32\shell32.dll,13"; $s.WindowStyle = 7; $s.Save()   # globe icon, console minimized
'@ }

    @{ Id='pi.reschange'; When=@{ PostInstall='On' }; Source='postinstall\reschange in this repo + ToastyX CRU 1.5.3'
       Note='resolution switching: D:\reschange (C:\Tools\reschange without a D: drive) with NV-SetRes presets 2560x1440 / 1280x960 @ 360 Hz, the fastest-monitor adapter-settings opener and CRU. Your CRU EDID exports (cru\1920x.exe, cru\960x.exe) are personal and not in the repo: they are kept on D:, and their shortcuts are made only when they are there'
       Script=@'
$dir = if (Test-Path -LiteralPath 'D:\') { 'D:\reschange' } else { "$Tools\reschange" }
foreach ($f in 'open-fastest-monitor-adapter.bat', 'nvclp-reschange/NV-SetRes.ps1', 'nvclp-reschange/SetRes.bat', 'nvclp-reschange/2560x1440.bat', 'nvclp-reschange/1280x960.bat', 'cru/1920.bat', 'cru/960.bat') {
    Get-G11File -Url "$Base/reschange/$f" -OutFile (Join-Path $dir ($f -replace '/', '\'))
}
# CRU itself (to make or change EDID exports) and restart64.exe, which the CRU .bat files use to restart the driver
$need = @('CRU.exe', 'restart64.exe') | Where-Object { -not (Test-Path -LiteralPath "$dir\cru\$_") }
if ($need) {
    $zip = "$env:TEMP\cru-1.5.3.zip"
    Get-G11File -Url 'https://www.monitortests.com/download/cru/cru-1.5.3.zip' -OutFile $zip -Sha256 '9201E9770B4D3D2512EE7F7F979127E4A73E8F6BF77865A8570D662BA72F88C8'
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $z = [IO.Compression.ZipFile]::OpenRead($zip)
    try { foreach ($n in $need) { $e = $z.Entries | Where-Object Name -eq $n | Select-Object -First 1
          if (-not $e) { throw "$n not in cru-1.5.3.zip" }
          [IO.Compression.ZipFileExtensions]::ExtractToFile($e, "$dir\cru\$n", $true); "CRU: $n" } } finally { $z.Dispose() }
}
New-G11Shortcut -Path "$dir\2560x1440 360Hz.lnk" -Target "$dir\nvclp-reschange\2560x1440.bat"
New-G11Shortcut -Path "$dir\1280x960 360Hz.lnk" -Target "$dir\nvclp-reschange\1280x960.bat"
New-G11Shortcut -Path "$dir\Display adapter settings (fastest monitor).lnk" -Target "$dir\open-fastest-monitor-adapter.bat"
New-G11Shortcut -Path "$([Environment]::GetFolderPath('Desktop'))\Display adapter settings.lnk" -Target "$dir\open-fastest-monitor-adapter.bat"
foreach ($r in '1920', '960') {
    if (Test-Path -LiteralPath "$dir\cru\${r}x.exe") { New-G11Shortcut -Path "$dir\CRU EDID $r (restarts driver).lnk" -Target "$dir\cru\$r.bat" }
    else { "cru\${r}x.exe not there: make the export with $dir\cru\CRU.exe (File > Export) to use cru\$r.bat" }
}
"resolution tools in $dir"
'@ }
)
}
