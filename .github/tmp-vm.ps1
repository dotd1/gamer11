# Temporary: a stock Windows 11 virtual machine on the runner, with the pull request applied inside it.
param([string]$Part)
$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
$script:bad = 0; $sw = [Diagnostics.Stopwatch]::StartNew()
function Say($m) { "[{0,5:N1} min] {1}" -f $sw.Elapsed.TotalMinutes, $m | Out-Host }
function Check($n, $c) { if ($c) { Say "  ok   $n" } else { $script:bad++; Say "  FAIL $n" } }
$repo = "$PWD"
if ($Part -eq 'merged') {
    $ErrorActionPreference = 'Continue'
    git config user.email t@example.com; git config user.name t
    git merge --no-edit origin/claude/project-thread-a5dzho 2>&1 | ForEach-Object { "$_" }
    Check 'merge has no conflicts' ($LASTEXITCODE -eq 0)
    $n = { (Get-Content postinstall\PostInstall.ps1 -Raw) -replace "`r`n", "`n" }
    $before = & $n; .\gamer11.ps1 -ExportPostInstall; Check 'merged PostInstall.ps1 is the same as a regenerated one' ($before -eq (& $n))
    powershell -NoProfile -File .\gamer11.ps1 -SelfTest | Select-Object -Last 4; Check 'self-test on the merge' ($LASTEXITCODE -eq 0)
    $ErrorActionPreference = 'Stop'
}
# Not on main yet: files of this repo come from the copy in C:\repo instead of GitHub.
$f = 'postinstall\PostInstall.ps1'; $t = [IO.File]::ReadAllText("$repo\$f")
$hook = '    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $OutFile) | Out-Null'
if (-not $t.Contains($hook)) { throw 'hook not found' }
$t = $t.Replace($hook, "$hook`r`n    if (`$Url -match '^https://raw\.githubusercontent\.com/dotd1/gamer11/[^/]+/(.+)$') { Copy-Item -LiteralPath (Join-Path 'C:\repo' (`$Matches[1] -replace '/', '\')) -Destination `$OutFile -Force; `"local copy of `$(`$Matches[1])`"; return }")
[IO.File]::WriteAllText("$repo\$f", $t, (New-Object Text.UTF8Encoding($true)))

Say 'downloading Windows 11 Enterprise evaluation'
curl.exe -sSL -o D:\w.iso 'https://aka.ms/Win11E-ISO-25H2-en-us'; if ($LASTEXITCODE) { throw 'iso' }
$iso = (Mount-DiskImage D:\w.iso -PassThru | Get-Volume).DriveLetter
$wim = Get-ChildItem "$($iso):\sources\install.*" | Select-Object -First 1
Say 'applying it to a virtual disk'
New-VHD D:\w.vhdx -SizeBytes 90GB -Dynamic | Out-Null
$d = Mount-VHD D:\w.vhdx -Passthru | Get-Disk; Initialize-Disk $d.Number -PartitionStyle GPT
$efi = New-Partition $d.Number -Size 260MB -GptType '{c12a7328-f81f-11d2-ba4b-00a0c93ec93b}' -DriveLetter S; $efi | Format-Volume -FileSystem FAT32 | Out-Null
New-Partition $d.Number -UseMaximumSize -DriveLetter W | Format-Volume -FileSystem NTFS | Out-Null
Expand-WindowsImage -ImagePath $wim.FullName -Index 1 -ApplyPath W:\ | Out-Null
$ErrorActionPreference = 'Continue'
& W:\Windows\System32\bcdboot.exe W:\Windows /s S: /f UEFI /v 2>&1 | Select-Object -Last 6 | Out-Host; Say "bcdboot exit $LASTEXITCODE"
Get-ChildItem S:\ -Recurse -Force -File | Where-Object Name -match '^(BCD|bootmgfw|bootx64)' | ForEach-Object { "$($_.FullName) $($_.Length)" } | Out-Host
bcdedit.exe /store S:\EFI\Microsoft\Boot\BCD /enum all 2>&1 | Out-Host
Get-ChildItem W:\Windows\System32\winload.efi | Out-Host
$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force W:\Windows\Panther, W:\demo, W:\repo, W:\Windows\Setup\Scripts | Out-Null
Set-Content W:\demo\notes.txt 'x'; Set-Content W:\demo\run.bat 'x'
& robocopy.exe $repo W:\repo /E /XD .git /NFL /NDL /NJH /NJS /NP | Out-Null
$pw = 'Test-only-1!'
@"
<?xml version="1.0" encoding="utf-8"?>
<unattend xmlns="urn:schemas-microsoft-com:unattend" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State">
 <settings pass="oobeSystem">
  <component name="Microsoft-Windows-International-Core" processorArchitecture="amd64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS"><InputLocale>en-US</InputLocale><SystemLocale>en-US</SystemLocale><UILanguage>en-US</UILanguage><UserLocale>en-US</UserLocale></component>
  <component name="Microsoft-Windows-Shell-Setup" processorArchitecture="amd64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS">
   <OOBE><HideEULAPage>true</HideEULAPage><HideOnlineAccountScreens>true</HideOnlineAccountScreens><HideWirelessSetupInOOBE>true</HideWirelessSetupInOOBE><HideLocalAccountScreen>true</HideLocalAccountScreen><ProtectYourPC>3</ProtectYourPC></OOBE>
   <UserAccounts><LocalAccounts><LocalAccount wcm:action="add"><Name>tester</Name><Group>Administrators</Group><Password><Value>$pw</Value><PlainText>true</PlainText></Password></LocalAccount></LocalAccounts></UserAccounts>
   <AutoLogon><Enabled>true</Enabled><Username>tester</Username><LogonCount>99</LogonCount><Password><Value>$pw</Value><PlainText>true</PlainText></Password></AutoLogon>
  </component>
 </settings>
</unattend>
"@ | Set-Content W:\Windows\Panther\unattend.xml -Encoding UTF8
Dismount-VHD D:\w.vhdx; Dismount-DiskImage D:\w.iso | Out-Null; Remove-Item D:\w.iso

New-VMSwitch g11 -SwitchType Internal | Out-Null
New-NetIPAddress -IPAddress 10.77.0.1 -PrefixLength 24 -InterfaceAlias 'vEthernet (g11)' | Out-Null
try { New-NetNat g11 -InternalIPInterfaceAddressPrefix 10.77.0.0/24 | Out-Null } catch { Get-NetNat | Remove-NetNat -Confirm:$false; New-NetNat g11 -InternalIPInterfaceAddressPrefix 10.77.0.0/24 | Out-Null }
New-VM w -Generation 2 -MemoryStartupBytes 8GB -VHDPath D:\w.vhdx -SwitchName g11 | Out-Null
Set-VM w -ProcessorCount 4 -StaticMemory -AutomaticCheckpointsEnabled $false -CheckpointType Disabled
Set-VMFirmware w -FirstBootDevice (Get-VMHardDiskDrive w)

$cred = New-Object pscredential 'tester', (ConvertTo-SecureString $pw -AsPlainText -Force)
function Guest([scriptblock]$b, [object[]]$a) { Invoke-Command -VMName w -Credential $cred -ScriptBlock $b -ArgumentList $a }
function Wait-Desktop([datetime]$after = [datetime]::MinValue, [int]$min = 25) {
    $end = (Get-Date).AddMinutes($min)
    while ((Get-Date) -lt $end) {
        try { $b = Guest { if (Get-Process explorer -EA SilentlyContinue) { (Get-CimInstance Win32_OperatingSystem).LastBootUpTime.ToUniversalTime() } }; if ($b -and $b -gt $after) { Start-Sleep 20; Say "desktop is up (boot $b)"; return } } catch { }
        Start-Sleep 5
    }
    Shot 'stuck'; throw 'guest desktop did not come up'
}
function Shot([string]$name) {
    try {
        Add-Type -AssemblyName System.Drawing
        $ns = 'root\virtualization\v2'; $cs = Get-WmiObject -Namespace $ns -Class Msvm_ComputerSystem -Filter "ElementName='w'"
        $head = $cs.GetRelated('Msvm_VideoHead') | Select-Object -First 1
        $x = [int]$head.CurrentHorizontalResolution; $y = [int]$head.CurrentVerticalResolution; if (-not $x) { $x = 1024; $y = 768 }
        $raw = (Get-WmiObject -Namespace $ns -Class Msvm_VirtualSystemManagementService).GetVirtualSystemThumbnailImage($cs, $x, $y).ImageData
        $bmp = New-Object Drawing.Bitmap $x, $y, ([Drawing.Imaging.PixelFormat]::Format16bppRgb565)
        $l = $bmp.LockBits((New-Object Drawing.Rectangle 0, 0, $x, $y), 'WriteOnly', $bmp.PixelFormat)
        [Runtime.InteropServices.Marshal]::Copy([byte[]]$raw, 0, $l.Scan0, [Math]::Min($raw.Count, $l.Stride * $y)); $bmp.UnlockBits($l)
        $ms = New-Object IO.MemoryStream; $bmp.Save($ms, [Drawing.Imaging.ImageFormat]::Jpeg)
        "SHOT $name $([Convert]::ToBase64String($ms.ToArray()))" | Out-Host
    } catch { Say "no screenshot ${name}: $_" }
}
function Restart-Guest { $b = Guest { (Get-CimInstance Win32_OperatingSystem).LastBootUpTime.ToUniversalTime() }; Guest { shutdown.exe /r /t 1 | Out-Null }; Wait-Desktop $b.AddSeconds(5) 60 }
function OnDesktop([string]$exeArgs, [switch]$Admin, [string]$User = 'tester') {   # start on the guest's own desktop
    Guest { param($a, $adm, $u)
        $p = if ($u -eq 'SYSTEM') { New-ScheduledTaskPrincipal -UserId SYSTEM -RunLevel Highest } else { New-ScheduledTaskPrincipal -UserId $u -LogonType Interactive -RunLevel $(if ($adm) { 'Highest' } else { 'Limited' }) }
        Register-ScheduledTask t-test -Force -Principal $p -Action (New-ScheduledTaskAction -Execute powershell.exe -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden $a") -Settings (New-ScheduledTaskSettingsSet -ExecutionTimeLimit (New-TimeSpan -Hours 3) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries) | Out-Null
        Start-ScheduledTask t-test } @($exeArgs, [bool]$Admin, $User)
}
function Ui([string]$w, [int]$wait) { OnDesktop "-File C:\repo\.github\tmp-ui.ps1 $w"; Start-Sleep $wait }
function Show([scriptblock]$b) { Guest $b | ForEach-Object { "      $_" } | Out-Host }

$up = $false
foreach ($try in @('boot files from the runner')) {
    if ($try -ne 'as is') { Set-VMFirmware w -EnableSecureBoot Off }
    if ($try -like 'boot files*') {
        $m = Mount-VHD D:\w.vhdx -Passthru | Get-Disk; $ps = Get-Partition -DiskNumber $m.Number
        $ps | Format-Table PartitionNumber, DriveLetter, Type, Size | Out-Host
        $ps | Where-Object { $_.Size -gt 80GB } | Set-Partition -NewDriveLetter W -EA SilentlyContinue; $ps | Where-Object { $_.Size -eq 260MB } | Set-Partition -NewDriveLetter S -EA SilentlyContinue
        bcdboot.exe W:\Windows /s S: /f UEFI | Out-Host; Dismount-VHD D:\w.vhdx
    }
    Start-VM w; Say "started: $try"
    for ($i = 0; $i -lt 40 -and -not $up; $i++) { Start-Sleep 5; $up = "$((Get-VM w).Heartbeat)" -like 'Ok*' }
    if ($up) { break }; Shot ('boot-' + ($try -replace ' ', '-'))
}
if (-not $up) { throw 'does not boot' }; Say 'Windows is starting'
Wait-Desktop
Guest {
    Set-ExecutionPolicy Bypass -Scope LocalMachine -Force -EA SilentlyContinue
    powercfg /change monitor-timeout-ac 0; powercfg /change standby-timeout-ac 0
    New-NetIPAddress -IPAddress 10.77.0.2 -PrefixLength 24 -DefaultGateway 10.77.0.1 -InterfaceAlias (Get-NetAdapter | Select-Object -First 1).Name | Out-Null
    Set-DnsClientServerAddress -InterfaceAlias (Get-NetAdapter | Select-Object -First 1).Name -ServerAddresses 1.1.1.1, 8.8.8.8
}
Start-Sleep 5
Show { $w = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'; "$((Get-CimInstance Win32_OperatingSystem).Caption) $($w.CurrentBuild).$($w.UBR), internet: $((Test-NetConnection github.com -Port 443 -WarningAction SilentlyContinue).TcpTestSucceeded)" }
$logs = { foreach ($n in 'PostInstall.log', 'Reapply.log', 'Reapply.state') { $p = "C:\Windows\Setup\Scripts\$n"; if (Test-Path $p) { "--- $n"; Get-Content $p | ForEach-Object { "$_" } } } }

if ($Part -eq 'settings') {
    Start-Sleep 100; Ui sticky 15; Shot 'before-sticky'; Ui esc 3; Ui menu 14; Shot 'before-menu'; Ui esc 3
    Guest { Register-ScheduledTask NvTmRep_Test -Action (New-ScheduledTaskAction -Execute cmd.exe) | Out-Null }
    Say 'the two commands from the thread'
    Guest { Set-Location C:\repo; $ErrorActionPreference = 'Continue'
        & .\Apply-ToThisPC.ps1 -CatalogFile catalog\47-windows-settings.psd1 *>&1
        & .\Apply-ToThisPC.ps1 -CatalogFile catalog\60-postinstall.psd1 -Only pi.settings,pi.runtimes,pi.nvtelemetry,pi.reapply *>&1 } | ForEach-Object { "      $_" } | Out-Host
    Check 'DirectX + Visual C++ really installed' (Guest { (Test-Path C:\Windows\SysWOW64\d3dx9_43.dll) -and (Test-Path C:\Windows\System32\XAudio2_7.dll) -and (Test-Path C:\Windows\System32\vcruntime140_1.dll) -and (Test-Path C:\Windows\SysWOW64\vcruntime140.dll) -and -not (Test-Path C:\Windows\Temp\g11-runtimes) })
    Restart-Guest; Start-Sleep 45
    Ui sticky 15; Shot 'after-sticky'; Ui esc 3; Ui menu 14; Shot 'after-menu'; Ui esc 3
    Show $logs
    Check 're-apply ran by itself at logon and finished' (Guest { Test-Path C:\Windows\Setup\Scripts\Reapply.state })
    Check 'Start menu kept, there is no Vain Start here' (Guest { Test-Path C:\Windows\SystemApps\Microsoft.Windows.StartMenuExperienceHost_cw5n1h2txyewy\StartMenuExperienceHost.exe })
    Say 'an NVIDIA driver appears (stand-in registry keys)'
    Guest { New-Item 'HKLM:\SYSTEM\CurrentControlSet\Services\nvlddmkm' -Force | Out-Null; $k = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}\0099'; New-Item $k -Force | Out-Null; Set-ItemProperty $k ProviderName NVIDIA; Set-ItemProperty $k DriverVersion '32.0.15.9999' }
    Restart-Guest; Start-Sleep 50; Show { Get-Content C:\Windows\Setup\Scripts\Reapply.log, C:\Windows\Setup\Scripts\Reapply.state }
    Check 'NVIDIA telemetry off at the next logon' (Guest { (Get-ScheduledTask NvTmRep_Test).State -eq 'Disabled' -and (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\nvlddmkm\Global\Startup').SendTelemetryData -eq 0 })
} else {
    Say 'whole post-install, elevated on the desktop'
    Guest { Set-Content C:\Windows\Setup\Scripts\Specialize.ps1 "Disable-ScheduledTask -TaskPath '\Microsoft\Windows\Application Experience\' -TaskName 'MareBackup' | Out-Null" }
    OnDesktop '-File C:\repo\postinstall\PostInstall.ps1' -Admin
    $end = (Get-Date).AddMinutes(40); while ((Get-Date) -lt $end -and -not (Guest { Test-Path C:\Windows\Setup\Scripts\PostInstall.status })) { Start-Sleep 15 }
    Show $logs; $st = Guest { Get-Content C:\Windows\Setup\Scripts\PostInstall.status -EA SilentlyContinue }; Check "post-install, all but Gaming Services: $st" ($st -in 'ok', 'failed: pi.gamingservices')
    Show { Get-ChildItem C:\Users\tester\Desktop | ForEach-Object Name }; Shot 'after-postinstall'
    Restart-Guest; Start-Sleep 60; Show { Get-Content C:\Windows\Setup\Scripts\Reapply.log, C:\Windows\Setup\Scripts\Reapply.state -EA SilentlyContinue }; Ui start 6; Shot 'after-restart-win-key'
    $sm = { 'Start', 'Search' | ForEach-Object { $e = @{ Start = 'Microsoft.Windows.StartMenuExperienceHost_cw5n1h2txyewy\StartMenuExperienceHost.exe'; Search = 'MicrosoftWindows.Client.CBS_cw5n1h2txyewy\SearchHost.exe' }[$_]; "$_ on=$(Test-Path "C:\Windows\SystemApps\$e") off-copy=$(Test-Path "C:\Windows\SystemApps\$e.g11off")" }; $w = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'; "build $($w.CurrentBuild).$($w.UBR)"; "MareBackup $((Get-ScheduledTask MareBackup).State)" }
    Show $sm
    Say 'installing real Windows updates'
    Guest { Set-Content C:\wu.ps1 @'
$ErrorActionPreference = 'Stop'
try {
    $s = New-Object -ComObject Microsoft.Update.Session; $r = $s.CreateUpdateSearcher().Search("IsInstalled=0 and Type='Software' and IsHidden=0")
    $c = New-Object -ComObject Microsoft.Update.UpdateColl; foreach ($u in $r.Updates) { "found $($u.Title)" | Add-Content C:\wu.log; if ($u.Title -match 'Cumulative|Security Update|^20\d\d-\d\d' -and $u.Title -notmatch '\.NET') { $u.AcceptEula(); [void]$c.Add($u) } }
    if ($c.Count) { $d = $s.CreateUpdateDownloader(); $d.Updates = $c; "download $($d.Download().ResultCode)" | Add-Content C:\wu.log
        $i = $s.CreateUpdateInstaller(); $i.Updates = $c; $x = $i.Install(); "install $($x.ResultCode) reboot $($x.RebootRequired)" | Add-Content C:\wu.log }
} catch { "error $_" | Add-Content C:\wu.log }
'finished' | Add-Content C:\wu.log
'@ }
    OnDesktop '-File C:\wu.ps1' -User SYSTEM
    $end = (Get-Date).AddMinutes(55); while ((Get-Date) -lt $end -and -not (Guest { (Get-Content C:\wu.log -EA SilentlyContinue) -contains 'finished' })) { Start-Sleep 20 }
    Show { Get-Content C:\wu.log }
    $b0 = Guest { (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').UBR }
    Restart-Guest; Say 'first look after the update'; Show $sm; Start-Sleep 90
    $b1 = Guest { (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').UBR }
    Check "the update changed the build ($b0 -> $b1)" ($b1 -ne $b0)
    Show $sm; Show { Get-Content C:\Windows\Setup\Scripts\Reapply.log, C:\Windows\Setup\Scripts\Reapply.state -EA SilentlyContinue }
    Check 'Start menu and Search off after the real update' (Guest { -not (Test-Path C:\Windows\SystemApps\Microsoft.Windows.StartMenuExperienceHost_cw5n1h2txyewy\StartMenuExperienceHost.exe) -and -not (Test-Path C:\Windows\SystemApps\MicrosoftWindows.Client.CBS_cw5n1h2txyewy\SearchHost.exe) })
    Ui start 6; Shot 'after-update-win-key'
    Say 'Gaming Services again, now that Windows has settled'
    OnDesktop '-Command "& C:\repo\postinstall\PostInstall.ps1 -Only pi.gamingservices"' -Admin; Start-Sleep 150
    Show { winget --version; (Get-Content C:\Windows\Setup\Scripts\PostInstall.log -Tail 12) -replace '[^ -~]', '' | Where-Object { $_.Trim().Length -gt 2 } }
}
Say "$script:bad failed"; exit $script:bad
