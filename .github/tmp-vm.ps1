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


# Startup folder + Run key write their start time; compared with the start of Explorer in the same session.
Guest {
    Set-Content C:\t.cmd "@echo off`r`npowershell -NoProfile -Command `"Add-Content C:\starts.txt ('%1 ' + (Get-CimInstance Win32_Process -Filter ('ProcessId=' + (Get-CimInstance Win32_Process -Filter ('ProcessId=' + `$PID)).ParentProcessId)).CreationDate.ToString('o'))`""
    $s = (New-Object -ComObject WScript.Shell).CreateShortcut('C:\Users\tester\AppData\Roaming\Microsoft\Windows\Start Menu\Programs\Startup\t.lnk'); $s.TargetPath = 'C:\t.cmd'; $s.Arguments = 'folder'; $s.WindowStyle = 7; $s.Save()
    Set-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' tst 'C:\t.cmd run'
}
function Measure-Startup([string]$label, [int]$n) {
    for ($k = 1; $k -le $n; $k++) {
        Guest { Remove-Item C:\starts.txt -EA SilentlyContinue }
        Restart-Guest
        for ($i = 0; $i -lt 36 -and @(Guest { Get-Content C:\starts.txt -EA SilentlyContinue }).Count -lt 2; $i++) { Start-Sleep 5 }
        $r = Guest { $e = (Get-CimInstance Win32_Process -Filter "Name='explorer.exe'" | Sort-Object CreationDate | Select-Object -First 1).CreationDate
            foreach ($l in Get-Content C:\starts.txt -EA SilentlyContinue) { $w, $t = $l -split ' ', 2; '{0}={1:N1}s' -f $w, ([datetime]::Parse($t, $null, 'RoundtripKind') - $e).TotalSeconds } }
        Say "$label #${k}: $($r -join '  ')"
    }
}
Restart-Guest; Start-Sleep 60   # first restart after setup is not typical
Measure-Startup 'default' 5
Guest { Set-Location C:\repo; & .\Apply-ToThisPC.ps1 -CatalogFile catalog\47-windows-settings.psd1 *>&1 } | ForEach-Object { "      $_" } | Out-Host
Measure-Startup 'new' 5
Guest { Remove-Item HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Serialize -Recurse }
Measure-Startup 'default again' 3
Show { Get-Service Spooler, PrintNotify, PrintDeviceConfigurationService -EA SilentlyContinue | ForEach-Object { "before: $($_.Name) $($_.Status) $($_.StartType)" } }
Guest { Set-Location C:\repo; & .\Apply-ToThisPC.ps1 -Only vp.svc.spooler,vp.svc.printnotify,vp.svc.printdevcfg *>&1 } | ForEach-Object { "      $_" } | Out-Host
Restart-Guest
Show { Get-Service Spooler, PrintNotify, PrintDeviceConfigurationService -EA SilentlyContinue | ForEach-Object { "after: $($_.Name) $($_.Status) $($_.StartType)" } }
Check 'printing services off after a restart' (Guest { -not (Get-Service Spooler, PrintNotify, PrintDeviceConfigurationService -EA SilentlyContinue | Where-Object { $_.StartType -ne 'Disabled' -or $_.Status -ne 'Stopped' }) })
Say "$script:bad failed"; exit $script:bad
